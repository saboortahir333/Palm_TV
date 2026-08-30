<?php

namespace App\Services\Billing;

use Carbon\Carbon;

readonly class VerifiedSubscription
{
    public function __construct(
        public string $productId,
        public string $orderId,
        public Carbon $expiresAt,
        public bool $autoRenewing,
        public bool $acknowledged = false,
        public string $subscriptionState = 'active',
    ) {}

    /** Whether the user should retain premium access right now. */
    public function grantsAccess(): bool
    {
        if ($this->expiresAt->isPast()) {
            return false;
        }

        return in_array($this->subscriptionState, [
            'active',
            'grace_period',
            'canceled', // canceled but still within paid period
        ], true);
    }

    public function statusLabel(): string
    {
        return match ($this->subscriptionState) {
            'grace_period' => 'grace_period',
            'canceled' => 'canceled',
            'on_hold' => 'on_hold',
            'paused' => 'paused',
            'expired', 'revoked' => 'expired',
            default => 'active',
        };
    }
}
