<?php

namespace App\Models;

// use Illuminate\Contracts\Auth\MustVerifyEmail;
use Database\Factories\UserFactory;
use Filament\Models\Contracts\FilamentUser;
use Filament\Panel;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Attributes\Hidden;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;
use Laravel\Sanctum\HasApiTokens;

#[Fillable([
    'name',
    'email',
    'password',
    'is_admin',
    'subscription_id',
    'subscription_tier',
    'subscription_expires_at',
    'google_purchase_token',
    'play_product_id',
    'play_order_id',
    'play_acknowledged_at',
    'subscription_status',
    'fcm_token',
])]
#[Hidden(['password', 'remember_token', 'fcm_token', 'google_purchase_token'])]
class User extends Authenticatable implements FilamentUser
{
    /** @use HasFactory<UserFactory> */
    use HasApiTokens, HasFactory, Notifiable;

    protected function casts(): array
    {
        return [
            'email_verified_at' => 'datetime',
            'password' => 'hashed',
            'subscription_expires_at' => 'datetime',
            'play_acknowledged_at' => 'datetime',
            'is_admin' => 'boolean',
        ];
    }

    /**
     * Only admins can open Filament.
     * Bootstrap: set is_admin=1 in DB, and/or ADMIN_EMAILS in .env (via config/palm.php).
     */
    public function canAccessPanel(Panel $panel): bool
    {
        if ($panel->getId() !== 'admin') {
            return false;
        }

        if ((bool) ($this->attributes['is_admin'] ?? false) || (bool) $this->is_admin) {
            return true;
        }

        $allowed = config('palm.admin_emails', []);

        return is_array($allowed)
            && $allowed !== []
            && in_array(strtolower((string) $this->email), $allowed, true);
    }

    public function subscription()
    {
        return $this->belongsTo(Subscription::class);
    }

    public function isPremium(): bool
    {
        if (!$this->subscription_id || !$this->subscription_expires_at) {
            return false;
        }

        return $this->subscription_expires_at->isFuture();
    }

    /**
     * Max HLS height (px) allowed for this account's active plan.
     */
    public function playbackMaxHeight(): int
    {
        return self::qualityLabelToHeight(
            (string) ($this->entitlementPayload()['max_quality'] ?? '480p')
        );
    }

    public static function qualityLabelToHeight(string $label): int
    {
        $normalized = strtolower(trim($label));

        return match (true) {
            str_starts_with($normalized, '1080') => 1080,
            str_starts_with($normalized, '720') => 720,
            str_starts_with($normalized, '480') => 480,
            default => 480,
        };
    }

    public function entitlementPayload(): array
    {
        $plan = $this->relationLoaded('subscription')
            ? $this->subscription
            : $this->subscription()->first();

        $active = $this->isPremium();
        $tier = $active ? ($this->subscription_tier ?? $plan?->tier_key) : null;

        return [
            'is_premium' => $active,
            'subscription_tier' => $tier,
            'subscription_plan' => $active ? ($plan?->name) : null,
            'subscription_expires_at' => $active
                ? $this->subscription_expires_at?->toIso8601String()
                : null,
            'ad_free' => $active && (bool) ($plan?->ad_free ?? ($tier === 'premium')),
            'max_quality' => $active
                ? ($plan?->max_quality ?? match ($tier) {
                    'premium', 'standard' => '1080p',
                    'basic' => '720p',
                    default => '480p',
                })
                : '480p',
            'downloads_enabled' => $active && (bool) ($plan?->downloads_enabled ?? ($tier === 'premium')),
            'concurrent_screens' => $active
                ? (int) ($plan?->concurrent_screens ?? 1)
                : 1,
        ];
    }

    public function toApiArray(): array
    {
        return array_merge(
            [
                'id' => $this->id,
                'name' => $this->name,
                'email' => $this->email,
                'email_verified_at' => $this->email_verified_at?->toIso8601String(),
            ],
            $this->entitlementPayload(),
        );
    }
}
