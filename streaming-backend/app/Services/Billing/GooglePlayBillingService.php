<?php

namespace App\Services\Billing;

use Carbon\Carbon;
use Firebase\JWT\JWT;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;

class GooglePlayBillingService
{
    private const TOKEN_URL = 'https://oauth2.googleapis.com/token';

    private const SCOPE = 'https://www.googleapis.com/auth/androidpublisher';

    private const ACTIVE_STATES = [
        'SUBSCRIPTION_STATE_ACTIVE',
        'SUBSCRIPTION_STATE_IN_GRACE_PERIOD',
        'SUBSCRIPTION_STATE_CANCELED', // access until expiryTime
    ];

    private const REVOKED_STATES = [
        'SUBSCRIPTION_STATE_EXPIRED',
        'SUBSCRIPTION_STATE_ON_HOLD',
        'SUBSCRIPTION_STATE_PAUSED',
    ];

    public function isConfigured(): bool
    {
        return $this->credentials() !== null;
    }

    /**
     * Verify a subscription with Google Play and acknowledge it server-side.
     *
     * Acknowledgment via the Developer API prevents the 3-day auto-refund window.
     * The Flutter client must NOT be relied on for acknowledgment.
     */
    public function verifyAndAcknowledgeSubscription(
        string $packageName,
        string $productId,
        string $purchaseToken,
    ): ?VerifiedSubscription {
        $url = $this->subscriptionV1Url($packageName, $productId, $purchaseToken);
        $purchase = $this->getJson($url);
        if ($purchase === null) {
            return null;
        }

        $verified = $this->parseSubscriptionV1($purchase, $productId);
        if ($verified === null) {
            return null;
        }

        $ackState = (int) ($purchase['acknowledgementState'] ?? 0);
        if ($ackState === 1) {
            return new VerifiedSubscription(
                productId: $verified->productId,
                orderId: $verified->orderId,
                expiresAt: $verified->expiresAt,
                autoRenewing: $verified->autoRenewing,
                acknowledged: true,
            );
        }

        if (!$this->acknowledgeSubscription($packageName, $productId, $purchaseToken)) {
            Log::error('Google Play subscription acknowledgment failed', [
                'product_id' => $productId,
            ]);

            return null;
        }

        return new VerifiedSubscription(
            productId: $verified->productId,
            orderId: $verified->orderId,
            expiresAt: $verified->expiresAt,
            autoRenewing: $verified->autoRenewing,
            acknowledged: true,
        );
    }

    /**
     * Acknowledge a subscription purchase via Google Play Developer API.
     *
     * @see https://developers.google.com/android-publisher/api-ref/rest/v3/purchases.subscriptions/acknowledge
     */
    public function acknowledgeSubscription(
        string $packageName,
        string $productId,
        string $purchaseToken,
    ): bool {
        $url = sprintf(
            '%s:acknowledge',
            $this->subscriptionV1Url($packageName, $productId, $purchaseToken),
        );

        $accessToken = $this->accessToken();
        if ($accessToken === null) {
            return false;
        }

        try {
            $response = Http::withToken($accessToken)
                ->acceptJson()
                ->timeout(15)
                ->post($url, new \stdClass());
        } catch (\Throwable $e) {
            Log::warning('Google Play acknowledge request failed', [
                'product_id' => $productId,
                'message' => $e->getMessage(),
            ]);

            return false;
        }

        if ($response->successful()) {
            return true;
        }

        // Already acknowledged — treat as success.
        $body = $response->json();
        $message = is_array($body) ? (string) ($body['error']['message'] ?? '') : '';
        if ($response->status() === 400 && str_contains(strtolower($message), 'already')) {
            return true;
        }

        Log::warning('Google Play acknowledge rejected', [
            'product_id' => $productId,
            'status' => $response->status(),
            'body' => $body ?? $response->body(),
        ]);

        return false;
    }

    /**
     * Fetch the latest subscription state (v2 API — used for RTDN renewals).
     */
    public function fetchSubscriptionV2(
        string $packageName,
        string $purchaseToken,
    ): ?VerifiedSubscription {
        $url = sprintf(
            'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/%s/purchases/subscriptionsv2/tokens/%s',
            rawurlencode($packageName),
            rawurlencode($purchaseToken),
        );

        $purchase = $this->getJson($url);
        if ($purchase === null) {
            return null;
        }

        return $this->parseSubscriptionV2($purchase);
    }

    private function subscriptionV1Url(
        string $packageName,
        string $productId,
        string $purchaseToken,
    ): string {
        return sprintf(
            'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/%s/purchases/subscriptions/%s/tokens/%s',
            rawurlencode($packageName),
            rawurlencode($productId),
            rawurlencode($purchaseToken),
        );
    }

    private function parseSubscriptionV1(array $purchase, string $productId): ?VerifiedSubscription
    {
        $paymentState = (int) ($purchase['paymentState'] ?? -1);
        if (!in_array($paymentState, [1, 2], true)) {
            return null;
        }

        $expiryMs = (int) ($purchase['expiryTimeMillis'] ?? 0);
        if ($expiryMs <= 0) {
            return null;
        }

        $expiresAt = Carbon::createFromTimestampMs($expiryMs);
        if ($expiresAt->isPast()) {
            return null;
        }

        $acknowledged = (int) ($purchase['acknowledgementState'] ?? 0) === 1;

        return new VerifiedSubscription(
            productId: $productId,
            orderId: (string) ($purchase['orderId'] ?? ''),
            expiresAt: $expiresAt,
            autoRenewing: (bool) ($purchase['autoRenewing'] ?? false),
            acknowledged: $acknowledged,
            subscriptionState: 'active',
        );
    }

    private function parseSubscriptionV2(array $purchase): ?VerifiedSubscription
    {
        $state = (string) ($purchase['subscriptionState'] ?? '');
        $lineItems = $purchase['lineItems'] ?? [];
        if (!is_array($lineItems) || $lineItems === []) {
            return null;
        }

        $bestItem = null;
        $bestExpiry = null;

        foreach ($lineItems as $item) {
            if (!is_array($item)) {
                continue;
            }
            $expiryRaw = $item['expiryTime'] ?? null;
            if (!is_string($expiryRaw) || $expiryRaw === '') {
                continue;
            }
            $expiry = Carbon::parse($expiryRaw);
            if ($bestExpiry === null || $expiry->gt($bestExpiry)) {
                $bestExpiry = $expiry;
                $bestItem = $item;
            }
        }

        if ($bestItem === null || $bestExpiry === null) {
            return null;
        }

        $productId = (string) ($bestItem['productId'] ?? '');
        if ($productId === '') {
            return null;
        }

        if ($bestExpiry->isPast()) {
            return null;
        }

        if (in_array($state, self::REVOKED_STATES, true)) {
            return null;
        }

        if (!in_array($state, self::ACTIVE_STATES, true)) {
            return null;
        }

        $subscriptionState = match ($state) {
            'SUBSCRIPTION_STATE_IN_GRACE_PERIOD' => 'grace_period',
            'SUBSCRIPTION_STATE_CANCELED' => 'canceled',
            default => 'active',
        };

        $ackState = (string) ($purchase['acknowledgementState'] ?? '');
        $acknowledged = $ackState === 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED';

        return new VerifiedSubscription(
            productId: $productId,
            orderId: (string) ($purchase['latestOrderId'] ?? ''),
            expiresAt: $bestExpiry,
            autoRenewing: (bool) ($bestItem['autoRenewingPlan']['autoRenewEnabled'] ?? false),
            acknowledged: $acknowledged,
            subscriptionState: $subscriptionState,
        );
    }

    /**
     * @return array<string, mixed>|null
     */
    private function getJson(string $url): ?array
    {
        $accessToken = $this->accessToken();
        if ($accessToken === null) {
            return null;
        }

        try {
            $response = Http::withToken($accessToken)
                ->acceptJson()
                ->timeout(15)
                ->get($url);
        } catch (\Throwable $e) {
            Log::warning('Google Play API request failed', [
                'url' => $url,
                'message' => $e->getMessage(),
            ]);

            return null;
        }

        if (!$response->successful()) {
            Log::warning('Google Play API rejected request', [
                'url' => $url,
                'status' => $response->status(),
                'body' => $response->json() ?? $response->body(),
            ]);

            return null;
        }

        $json = $response->json();

        return is_array($json) ? $json : null;
    }

    private function accessToken(): ?string
    {
        $credentials = $this->credentials();
        if ($credentials === null) {
            return null;
        }

        $cacheKey = 'google_play_access_token:'.sha1($credentials['client_email']);

        return Cache::remember($cacheKey, now()->addMinutes(50), function () use ($credentials) {
            $jwt = $this->buildJwt($credentials);
            if ($jwt === null) {
                return null;
            }

            try {
                $response = Http::asForm()
                    ->acceptJson()
                    ->timeout(15)
                    ->post(self::TOKEN_URL, [
                        'grant_type' => 'urn:ietf:params:oauth:grant-type:jwt-bearer',
                        'assertion' => $jwt,
                    ]);
            } catch (\Throwable $e) {
                Log::error('Google Play OAuth token request failed', [
                    'message' => $e->getMessage(),
                ]);

                return null;
            }

            if (!$response->successful()) {
                Log::error('Google Play OAuth token rejected', [
                    'status' => $response->status(),
                    'body' => $response->json() ?? $response->body(),
                ]);

                return null;
            }

            $token = $response->json('access_token');

            return is_string($token) && $token !== '' ? $token : null;
        });
    }

    private function buildJwt(array $credentials): ?string
    {
        $email = $credentials['client_email'] ?? null;
        $privateKey = $credentials['private_key'] ?? null;

        if (!is_string($email) || $email === '' || !is_string($privateKey) || $privateKey === '') {
            return null;
        }

        $now = time();

        try {
            return JWT::encode(
                [
                    'iss' => $email,
                    'scope' => self::SCOPE,
                    'aud' => self::TOKEN_URL,
                    'iat' => $now,
                    'exp' => $now + 3600,
                ],
                $privateKey,
                'RS256',
            );
        } catch (\Throwable $e) {
            Log::error('Google Play service-account JWT signing failed', [
                'message' => $e->getMessage(),
            ]);

            return null;
        }
    }

    /**
     * @return array<string, mixed>|null
     */
    private function credentials(): ?array
    {
        $path = config('iap.service_account_path');
        if (!is_string($path) || $path === '' || !is_file($path)) {
            return null;
        }

        $raw = file_get_contents($path);
        if ($raw === false) {
            return null;
        }

        $decoded = json_decode($raw, true);

        return is_array($decoded) ? $decoded : null;
    }
}
