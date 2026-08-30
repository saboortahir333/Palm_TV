<?php

namespace App\Models;

use App\Services\CatalogCache;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

class LiveChannel extends Model
{
    use HasFactory;

    /** Direct HLS playback through the in-app media_kit player. */
    public const SOURCE_HLS = 'hls';

    /**
     * Playback through the official YouTube embedded player. Extracting the
     * underlying stream URL is prohibited by the YouTube API Terms of Service.
     */
    public const SOURCE_YOUTUBE = 'youtube';

    public const SOURCE_TYPES = [
        self::SOURCE_HLS => 'HLS (.m3u8)',
        self::SOURCE_YOUTUBE => 'YouTube Live (official embed)',
    ];

    public const HEALTH_HEALTHY = 'healthy';
    public const HEALTH_DEGRADED = 'degraded';
    public const HEALTH_OFFLINE = 'offline';

    /**
     * The attributes that aren't mass-assignable.
     *
     * @var array<string>|bool
     */
    protected $guarded = [];

    /**
     * Get the attributes that should be cast.
     *
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'starts_at' => 'datetime',
            'last_checked_at' => 'datetime',
            'is_active' => 'boolean',
            'is_featured' => 'boolean',
            'is_premium' => 'boolean',
            'deactivated_by_health' => 'boolean',
            'fail_count' => 'integer',
        ];
    }

    /**
     * The "booted" method of the model.
     */
    protected static function booted(): void
    {
        static::created(function (LiveChannel $channel) {
            if ($channel->is_active) {
                \App\Jobs\SendNewContentNotification::dispatch(
                    'New Live Channel!',
                    "{$channel->name} is now available.",
                    $channel->logo_path ? asset('storage/' . $channel->logo_path) : null
                );
            }
        });

        $bust = function (LiveChannel $channel) {
            CatalogCache::flushLive();
            CatalogCache::forgetLiveChannel($channel->slug);

            // A renamed slug must also drop the entry cached under the old one.
            $previousSlug = $channel->getOriginal('slug');
            if ($previousSlug && $previousSlug !== $channel->slug) {
                CatalogCache::forgetLiveChannel($previousSlug);
            }
        };

        static::saved($bust);
        static::deleted($bust);
    }

    public function scopeActive(Builder $query): Builder
    {
        return $query->where('is_active', true);
    }

    /**
     * Play Store–safe catalog: direct HLS only. YouTube Live embeds are
     * excluded from public listings and playback.
     */
    public function scopeHlsOnly(Builder $query): Builder
    {
        return $query->where(function (Builder $q) {
            $q->where('source_type', self::SOURCE_HLS)
                ->orWhereNull('source_type');
        });
    }

    public function scopeFeatured(Builder $query): Builder
    {
        return $query->where('is_featured', true);
    }

    /** HLS backup mirrors only — ordered for failover after the primary URL. */
    public function mirrors(): HasMany
    {
        return $this->hasMany(LiveChannelStream::class)
            ->where('is_active', true)
            ->orderBy('priority');
    }

    public function allMirrors(): HasMany
    {
        return $this->hasMany(LiveChannelStream::class)->orderBy('priority');
    }

    public function epgPrograms(): HasMany
    {
        return $this->hasMany(EpgProgram::class)->orderBy('start_at');
    }

    /**
     * Program covering "now", if a manual EPG row exists.
     */
    public function currentProgram(?\DateTimeInterface $at = null): ?EpgProgram
    {
        return $this->epgPrograms()->current($at)->orderByDesc('start_at')->first();
    }

    /**
     * Ordered backup URLs excluding the primary stream_url.
     *
     * @return array<int, string>
     */
    public function fallbackUrls(): array
    {
        if ($this->isYoutube()) {
            return [];
        }

        $primary = (string) ($this->stream_url ?? '');

        return $this->mirrors()
            ->get()
            ->pluck('url')
            ->filter(fn ($url) => filled($url) && $url !== $primary)
            ->values()
            ->all();
    }

    public function isYoutube(): bool
    {
        return $this->source_type === self::SOURCE_YOUTUBE;
    }

    /**
     * Palm TV entitlement applies only to HLS we own or are licensed to
     * distribute. YouTube playback stays under YouTube's own access model and
     * must never sit behind a Palm TV subscription, whatever the flag says.
     */
    public function isPremiumGated(): bool
    {
        return (bool) $this->is_premium && !$this->isYoutube();
    }

    /**
     * Absolute logo URL. Stored values may already be absolute (remote logos)
     * or a relative path inside the public disk.
     */
    public function logoUrl(): ?string
    {
        $path = $this->logo_path;

        if (blank($path)) {
            return null;
        }

        if (str_starts_with($path, 'http://') || str_starts_with($path, 'https://')) {
            return $path;
        }

        return asset('storage/' . ltrim($path, '/'));
    }

    /**
     * Catalog row for listings. Never carries playback credentials.
     *
     * @return array<string, mixed>
     */
    public function toListingArray(): array
    {
        $current = $this->relationLoaded('epgPrograms')
            ? $this->epgPrograms
                ->first(fn (EpgProgram $p) => $p->start_at <= now() && $p->end_at > now())
            : $this->currentProgram();

        return [
            'id' => $this->id,
            'name' => $this->name,
            'slug' => $this->slug,
            'category' => $this->category,
            'logo_path' => $this->logoUrl(),
            'description' => $this->description,
            'source_type' => $this->source_type ?? self::SOURCE_HLS,
            'is_active' => (bool) $this->is_active,
            'is_featured' => (bool) $this->is_featured,
            'is_premium' => $this->isPremiumGated(),
            'last_status' => $this->last_status ?? self::HEALTH_HEALTHY,
            'starts_at' => optional($this->starts_at)?->toIso8601String(),
            'current_program' => $current?->toApiArray(),
        ];
    }

    /**
     * Playback control-plane payload. The client picks its player from
     * `source_type`; premium channels are redacted server-side because the
     * app is never the security boundary.
     *
     * @return array<string, mixed>
     */
    public function toPlaybackArray(?object $user = null): array
    {
        $payload = $this->toListingArray();
        $entitled = !$this->isPremiumGated() || ($user && method_exists($user, 'isPremium') && $user->isPremium());

        $payload['requires_subscription'] = !$entitled;
        $payload['stream_url'] = null;
        $payload['youtube_video_id'] = null;
        $payload['youtube_channel_id'] = null;
        $payload['fallback_urls'] = [];

        if (!$entitled) {
            return $payload;
        }

        if ($this->isYoutube()) {
            $payload['youtube_video_id'] = $this->youtube_video_id;
            $payload['youtube_channel_id'] = $this->youtube_channel_id;

            return $payload;
        }

        $payload['stream_url'] = $this->stream_url;
        $payload['fallback_urls'] = $this->fallbackUrls();

        return $payload;
    }
}
