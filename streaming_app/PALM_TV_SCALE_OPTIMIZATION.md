# Palm TV — Scale & Performance Optimization Plan

> Deep analysis of the Flutter client (`streaming_app`) and Laravel backend (`streaming-backend`) for Netflix-like growth (millions of users).  
> Last updated: August 2, 2026

**Implementation status:** Core non-CDN items are implemented in code. See `CPANEL_SCALE_DEPLOY.md` for production upload/migrate/cron steps. Cloudflare CDN remains deferred.

---

## Verdict

Palm TV is a **solid mid-scale product** (auth, player, downloads, catalog cache, FCM topics). It is **not Netflix-ready yet**.

The blockers are:

- Heavy discovery API payloads
- Eager Flutter UI trees (no virtualization on home rows)
- Database used as cache + queue by default
- Media served from origin / local storage (no CDN)

**Not** the absence of RabbitMQ, Kafka, or microservices.

---

## Redis vs RabbitMQ (and related tech)

| Technology | Use for Palm TV? | Why |
|------------|------------------|-----|
| **Redis** | **Yes — do this first** | App already uses `Cache::` + queued FCM jobs, but production defaults are `CACHE_STORE=database` and `QUEUE_CONNECTION=database`. Under load that fights the API database. |
| **RabbitMQ** | **No (not yet)** | Only ~1 real queued job (FCM) + a few crons. Redis queues (Horizon later) are enough. |
| **CDN** (Cloudflare / R2 / S3 + CloudFront) | **Yes — mandatory for millions** | Video and thumbnails from Laravel `storage/` will melt the origin server. |
| **Meilisearch / Scout** | **Later** | MySQL FULLTEXT + limits is fine until the catalog is huge. |
| **Read replicas** | **Later** | After Redis + slim payloads. |
| **Kafka** | **Not needed now** | Playback events can stay in MySQL if ingested **async** and retained/rolled. |

### Production `.env` targets (backend)

```env
CACHE_STORE=redis
QUEUE_CONNECTION=redis
SESSION_DRIVER=redis   # admin panel; API uses Sanctum tokens
FILESYSTEM_DISK=s3     # or equivalent object storage + CDN
```

Redis is already configured via `REDIS_*` in many setups — it just is not selected as the cache/queue driver.

---

## What’s already good

### Flutter (`streaming_app`)

| Area | Notes |
|------|--------|
| State | Riverpod |
| Auth storage | Secure token cache (`storage_service.dart`) |
| Search | 300ms debounce |
| Player | media_kit dispose / quality pinning (`hls_quality_resolver.dart`) |
| Clips | Only the current page mounts a live `Player` |
| Downloads | Mature engine (WorkManager, pause/resume, HLS pack) |
| Home loading | Shimmer skeleton |

### Laravel (`streaming-backend`)

| Area | Notes |
|------|--------|
| Catalog | `CatalogCache` + `Cache::remember` for home / banners / video / search |
| Search | MySQL FULLTEXT on videos |
| Auth | Laravel Sanctum mobile tokens |
| FCM | Topic fanout for new content (`new_content`, `live_events`) |
| Indexes | Playback events and watch-history uniqueness (partial) |

---

## Critical (ship-blockers for “millions”)

### Backend

1. **Switch to Redis** for `CACHE_STORE` and `QUEUE_CONNECTION` in production.
2. **Slim home / category JSON** — stop embedding full `streams` and all `episodes` in discovery responses; return posters + ids (+ short metadata) only.
3. **CDN for video and images** — stop serving VOD / heavy assets from cPanel / `public/storage` origin.
4. **Async playback events** — `POST /v1/events` is sync inserts + per-id lookups + `play_count` updates; at scale this melts the primary DB.
5. **Stop flushing the entire catalog cache on every `play_start`** — bust only the affected video key (or debounce trending updates).

### Frontend

1. **Paginate** home categories and search (no full library in one response).
2. Replace home horizontal `Row` + `List.generate` with **`ListView.builder`** (virtualize cards).
3. Add **`memCacheWidth` / `memCacheHeight`** on every `CachedNetworkImage` (devicePixelRatio × display size).
4. **Disk-cache home feed** (stale-while-revalidate) so browse works on cold start / flaky network.
5. **HLS offline downloads** — enqueue segments in windows (e.g. 32–64 at a time), not thousands of tasks at once.

---

## High priority (next wave)

| Area | Action |
|------|--------|
| Images | CDN + resized thumbnails; replace Search `Image.network` with `CachedNetworkImage` |
| API | Pagination on categories; throttle authenticated writes (favorites, watch-history) |
| DB | Indexes on `(is_active, is_featured)`, trending columns; unique constraint on favorites `(user_id, video_id)` |
| Watch history | Scheduled prune job — not `DELETE` on every GET/POST |
| Auth | Cap / revoke old Sanctum tokens on login; hide `fcm_token` from `/v1/user` JSON |
| Player UI | Avoid `setState` on every position tick; prefer Riverpod `select` for finer rebuilds |
| FCM | Batch / multicast expiry notifications (not one HTTP call per user) |
| Media security | Short-lived signed play URLs for premium content |
| Networking | Parallelize home + banners (`Future.wait`); Dio retries for transient 5xx / timeouts |
| Home feed provider | TTL / SWR cache; avoid sequential API calls |

---

## Medium priority

- Glassmorphic bottom nav + continuous glow animations (GPU cost)
- Splash: avoid loading the full intro MP4 into RAM every cold start
- Cap banner carousel length
- Global image cache size limits (`flutter_cache_manager`)
- Retention / partitioning for `playback_events`
- Cache Filament dashboard counts
- Fix watch-history upsert to respect `episode_id` after unique key widened
- Genre chips that rebuild home without actually filtering data

---

## Do not do yet

- RabbitMQ / Kafka “because Netflix has them”
- Meilisearch before Redis + CDN + pagination
- Splitting into microservices while still on one shared DB + local files
- Over-engineering refresh-token flows before fixing payload size and Redis

Netflix-like scale is mostly:

**CDN edge for video** + **Redis for hot catalog** + **skinny control-plane APIs** + **async analytics** + **lazy / virtualized UI**.

The architecture shape is right; **defaults and payload size** are the problem.

---

## Recommended implementation order

| Phase | Work | Outcome |
|-------|------|---------|
| **1** | Redis (cache + queue) on production | API DB stops serving as cache/queue |
| **2** | Slim discovery DTOs + pagination (API + Flutter) | Smaller JSON, less client memory |
| **3** | CDN for streams / thumbnails | Origin survives traffic spikes |
| **4** | Image decode sizes + `ListView.builder` on home | Smooth scrolling on mid-range phones |
| **5** | Async events + stop home-cache thrash on play | Stable catalog latency |
| **6** | Signed URLs, token hygiene, FCM batching | Security + notification scale |
| **7** | Search engine / read replicas / heavier queues | Only if metrics still demand it |

---

## Key file map

### Flutter

| Concern | Path |
|---------|------|
| API client | `lib/core/services/api_client.dart` |
| Media API | `lib/core/services/media_service.dart` |
| Home UI | `lib/features/home/presentation/home_screen.dart` |
| Horizontal lists | `lib/features/shared/widgets/horizontal_scroll_list.dart` (or equivalent) |
| Video cards / images | `lib/features/shared/widgets/video_card.dart`, `banner_carousel.dart` |
| Player | `lib/features/player/presentation/video_player_screen.dart` |
| Downloads | `lib/core/services/download_service.dart` |
| Search | `lib/features/search/` |

### Backend

| Concern | Path |
|---------|------|
| Routes / throttles | `streaming-backend/routes/api.php` |
| Media API | `streaming-backend/app/Http/Controllers/MediaApiController.php` |
| Catalog cache | `streaming-backend/app/Services/CatalogCache.php` |
| FCM job | `streaming-backend/app/Jobs/SendNewContentNotification.php` |
| Cache / queue config | `config/cache.php`, `config/queue.php`, `.env` |
| Auth | `app/Http/Controllers/AuthController.php` |

---

## Success metrics (after phases 1–5)

- Home feed TTFB (cached): low and stable under concurrent load
- Home JSON size: order-of-magnitude smaller than today’s full streams/episodes payload
- Flutter home scroll: 60fps on mid-range devices with hundreds of titles in catalog
- Origin CPU/bandwidth: mostly API + auth; media hits CDN
- Playback event writes: queued, not blocking the request path
- No full catalog cache flush on individual play events

---

## Summary

| Do first | Skip for now |
|----------|----------------|
| Redis cache + Redis queues | RabbitMQ |
| Slim APIs + pagination | Microservices |
| CDN for media | Meilisearch (until catalog is large) |
| Virtualized lists + image decode sizes | Premature Kafka |

When ready to implement, start with **Phase 1–2** (Redis + slim payloads + Flutter list virtualization) — highest ROI without overbuilding.
