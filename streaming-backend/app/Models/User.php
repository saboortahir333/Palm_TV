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

#[Fillable(['name', 'email', 'password', 'is_admin', 'subscription_id', 'subscription_expires_at', 'fcm_token'])]
#[Hidden(['password', 'remember_token', 'fcm_token'])]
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
}
