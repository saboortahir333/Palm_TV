<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Models\Payment;
use App\Models\Subscription;
use App\Models\User;
use App\Services\Billing\GooglePlayBillingService;
use Carbon\Carbon;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Str;

class IapController extends Controller
{
    /** Google Play RTDN subscriptionNotification.notificationType values. */
    private const RTDN_RENEWED = 2;

    private const RTDN_CANCELED = 3;

    private const RTDN_PURCHASED = 4;

    private const RTDN_ON_HOLD = 5;

    private const RTDN_IN_GRACE = 6;

    private const RTDN_RESTARTED = 7;

    private const RTDN_REVOKED = 12;

    private const RTDN_EXPIRED = 13;

    public function __construct(
        private readonly GooglePlayBillingService $googlePlay,
    ) {}

    public function plans(): JsonResponse
    {
        $plans = Subscription::query()
            ->where('is_active', true)
            ->whereNotNull('play_product_id')
            ->orderBy('sort_order')
            ->get()
            ->map(fn (Subscription $plan) => $plan->toApiArray())
            ->values();

        return response()->json([
            'success' => true,
            'data' => [
                'plans' => $plans,
                'package_name' => config('iap.package_name'),
                'rtdn_webhook_url' => config('iap.rtdn_webhook_url'),
            ],
        ]);
    }

    public function status(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $user->loadMissing('subscription');

        return response()->json([
            'success' => true,
            'data' => $user->entitlementPayload(),
        ]);
    }

    /**
     * Verify + acknowledge (server-side) + grant entitlement.
     */
    public function verify(Request $request): JsonResponse
    {
        $data = $request->validate([
            'platform' => 'required|in:android',
            'product_id' => 'required|string|max:191',
            'purchase_token' => 'required|string|max:512',
            'package_name' => 'nullable|string|max:191',
            'order_id' => 'nullable|string|max:191',
        ]);

        /** @var User $user */
        $user = $request->user();

        $packageName = $data['package_name'] ?? config('iap.package_name');
        $productId = $data['product_id'];
        $token = $data['purchase_token'];

        $plan = Subscription::query()
            ->where('is_active', true)
            ->where('play_product_id', $productId)
            ->first();

        if (!$plan) {
            return response()->json([
                'success' => false,
                'verified' => false,
                'message' => 'Unknown subscription product.',
            ], 422);
        }

        $tokenOwner = User::query()
            ->where('google_purchase_token', $token)
            ->first();

        if ($tokenOwner !== null && $tokenOwner->id !== $user->id) {
            return response()->json([
                'success' => false,
                'verified' => false,
                'message' => 'This purchase is already linked to another Palm TV account.',
            ], 422);
        }

        if (!$this->googlePlay->isConfigured()) {
            return response()->json([
                'success' => false,
                'verified' => false,
                'message' => 'Google Play verification is not configured. '
                    .'Upload google-service-account.json and set GOOGLE_SERVICE_ACCOUNT_PATH in .env.',
            ], 503);
        }

        $verified = $this->googlePlay->verifyAndAcknowledgeSubscription(
            packageName: $packageName,
            productId: $productId,
            purchaseToken: $token,
        );

        if ($verified === null || !$verified->acknowledged || !$verified->grantsAccess()) {
            return response()->json([
                'success' => false,
                'verified' => false,
                'message' => 'Purchase could not be verified or acknowledged with Google Play.',
            ], 422);
        }

        return $this->grantEntitlement(
            user: $user,
            plan: $plan,
            token: $token,
            orderId: $verified->orderId !== ''
                ? $verified->orderId
                : ($data['order_id'] ?? ('play-'.Str::uuid())),
            packageName: $packageName,
            expiresAt: $verified->expiresAt,
            status: $verified->statusLabel(),
        );
    }

    public function restore(Request $request): JsonResponse
    {
        return $this->verify($request);
    }

    /**
     * Google Play RTDN — Pub/Sub push webhook.
     *
     * Pub/Sub MUST receive HTTP 200 or it will retry. Never return 4xx/5xx here.
     * Production endpoint: https://admin.spynigerianews.com/api/v1/iap/rtdn
     */
    public function rtdn(Request $request): JsonResponse
    {
        $payload = $this->parsePubSubPayload($request);
        if ($payload === null) {
            return $this->rtdnAck();
        }

        if (isset($payload['testNotification'])) {
            Log::info('IAP RTDN: Play Console test notification OK');

            return $this->rtdnAck();
        }

        $sub = $payload['subscriptionNotification'] ?? null;
        if (!is_array($sub)) {
            return $this->rtdnAck();
        }

        $purchaseToken = (string) ($sub['purchaseToken'] ?? '');
        $productId = (string) ($sub['subscriptionId'] ?? '');
        $notificationType = (int) ($sub['notificationType'] ?? 0);
        $packageName = (string) ($payload['packageName'] ?? config('iap.package_name'));

        if ($purchaseToken === '' || $productId === '') {
            Log::warning('IAP RTDN: missing purchaseToken or subscriptionId');

            return $this->rtdnAck();
        }

        Log::info('IAP RTDN subscription event', [
            'notification_type' => $notificationType,
            'product_id' => $productId,
            'message_id' => $request->input('message.messageId'),
        ]);

        if (!$this->googlePlay->isConfigured()) {
            Log::error('IAP RTDN: Google Play credentials missing on server');

            return $this->rtdnAck();
        }

        $user = User::query()
            ->where('google_purchase_token', $purchaseToken)
            ->first();

        if ($user === null) {
            // First purchase may hit /verify before RTDN; or user not linked yet.
            Log::info('IAP RTDN: no user for token yet (may arrive before first verify)', [
                'product_id' => $productId,
                'notification_type' => $notificationType,
            ]);

            return $this->rtdnAck();
        }

        $verified = $this->googlePlay->fetchSubscriptionV2($packageName, $purchaseToken);

        if ($verified === null || !$verified->grantsAccess()) {
            $status = $verified?->statusLabel()
                ?? $this->statusFromNotificationType($notificationType);
            $this->revokeEntitlement($user, $purchaseToken, $status);

            return $this->rtdnAck();
        }

        $plan = Subscription::query()
            ->where('is_active', true)
            ->where('play_product_id', $verified->productId)
            ->first();

        if ($plan === null) {
            Log::warning('IAP RTDN: unknown product after Google sync', [
                'product_id' => $verified->productId,
            ]);

            return $this->rtdnAck();
        }

        $this->applyEntitlement(
            user: $user,
            plan: $plan,
            token: $purchaseToken,
            orderId: $verified->orderId !== '' ? $verified->orderId : ('rtdn-'.Str::uuid()),
            expiresAt: $verified->expiresAt,
            status: $verified->statusLabel(),
        );

        return $this->rtdnAck();
    }

    /**
     * @return array<string, mixed>|null
     */
    private function parsePubSubPayload(Request $request): ?array
    {
        $message = $request->input('message');
        if (!is_array($message)) {
            Log::warning('IAP RTDN: missing message envelope');

            return null;
        }

        $dataRaw = $message['data'] ?? null;
        if (!is_string($dataRaw) || $dataRaw === '') {
            Log::warning('IAP RTDN: empty message.data');

            return null;
        }

        $decoded = base64_decode($dataRaw, true);
        if ($decoded === false) {
            Log::warning('IAP RTDN: invalid base64 in message.data');

            return null;
        }

        $payload = json_decode($decoded, true);
        if (!is_array($payload)) {
            Log::warning('IAP RTDN: message.data is not valid JSON');

            return null;
        }

        return $payload;
    }

    private function rtdnAck(): JsonResponse
    {
        return response()->json(['ok' => true], 200);
    }

    private function statusFromNotificationType(int $type): string
    {
        return match ($type) {
            self::RTDN_CANCELED => 'canceled',
            self::RTDN_ON_HOLD => 'on_hold',
            self::RTDN_IN_GRACE => 'grace_period',
            self::RTDN_REVOKED => 'revoked',
            self::RTDN_EXPIRED => 'expired',
            default => 'expired',
        };
    }

    private function grantEntitlement(
        User $user,
        Subscription $plan,
        string $token,
        string $orderId,
        string $packageName,
        Carbon $expiresAt,
        string $status = 'active',
    ): JsonResponse {
        $this->applyEntitlement($user, $plan, $token, $orderId, $expiresAt, $status);

        $user->load('subscription');

        return response()->json([
            'success' => true,
            'verified' => true,
            'acknowledged' => true,
            'data' => array_merge(
                $user->entitlementPayload(),
                [
                    'package_name' => $packageName,
                    'product_id' => $plan->play_product_id,
                ]
            ),
        ]);
    }

    private function applyEntitlement(
        User $user,
        Subscription $plan,
        string $token,
        string $orderId,
        Carbon $expiresAt,
        string $status = 'active',
    ): void {
        $user->update([
            'subscription_id' => $plan->id,
            'subscription_tier' => $plan->tier_key,
            'subscription_expires_at' => $expiresAt,
            'google_purchase_token' => $token,
            'play_product_id' => $plan->play_product_id,
            'play_order_id' => $orderId,
            'play_acknowledged_at' => now(),
            'subscription_status' => $status,
        ]);

        Payment::updateOrCreate(
            ['transaction_id' => $orderId],
            [
                'user_id' => $user->id,
                'gateway' => 'google_play',
                'amount' => $plan->price,
                'status' => 'completed',
                'purchase_token' => $token,
                'play_product_id' => $plan->play_product_id,
                'play_order_id' => $orderId,
                'platform' => 'android',
            ]
        );
    }

    private function revokeEntitlement(User $user, string $token, string $status = 'expired'): void
    {
        $user->update([
            'subscription_id' => null,
            'subscription_tier' => null,
            'subscription_expires_at' => now()->subMinute(),
            'google_purchase_token' => $token,
            'subscription_status' => $status,
        ]);

        Log::info('IAP RTDN: entitlement revoked', [
            'user_id' => $user->id,
            'status' => $status,
        ]);
    }
}
