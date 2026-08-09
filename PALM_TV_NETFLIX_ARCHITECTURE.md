# Palm TV — Netflix-Inspired Architecture (Zero-Cost Edition)

> **Purpose:** Translate how Netflix delivers seamless playback worldwide into a **practical blueprint for Palm TV** — Flutter client (`streaming_app`) + Laravel/Filament backend (`streaming-backend`) — **without buying AWS S3, paid CDNs, Kafka clusters, or managed NoSQL**.
>
> **Constraint:** $0 incremental backend spend. Everything below uses what you already have (cPanel, MySQL, local disk, Docker Redis, Firebase free tier, AdMob) or free/self-hosted substitutes.

---

## 1. Reality check: Netflix vs Palm TV

| Netflix | Palm TV (today) | Zero-cost target |
|--------|-----------------|------------------|
| Global Open Connect CDN (OCA) | External HLS/MP4 URLs + cPanel `/storage` | Multi-mirror streams + client failover + free CDN edges |
| AWS + Zuul + ELB | Single Laravel host (`admin.spynigerianews.com`) | Laravel route groups as “API domains” + nginx |
| EVCache / Cassandra / Kafka / Spark | MySQL + DB cache + Sanctum | MySQL + Redis (Docker/cPanel) + queues + simple rules |
| Hystrix circuit breakers | Basic Dio errors | Client + server graceful fallbacks |
| Titus / Mesos | cPanel + optional Docker | Docker Compose locally; keep cPanel for prod |

**Guiding principle:** Netflix separates *control plane* (APIs, auth, billing, discovery) from *data plane* (video bytes). Palm TV must do the same on a budget: **Laravel never streams heavy video if it can avoid it; the player fetches media from the cheapest available URL.**

---

## 2. High-level system overview

```
┌─────────────────────────────────────────────────────────────┐
│  CLIENT (Flutter — Palm TV)                                 │
│  Home · Clips · Search · Downloads · Profile · Player       │
│  media_kit · Dio · Riverpod · Secure Storage · FCM · AdMob  │
└───────────────────────────┬─────────────────────────────────┘
                            │ HTTPS JSON (Sanctum)
                            ▼
┌─────────────────────────────────────────────────────────────┐
│  CONTROL PLANE (Laravel + Filament on cPanel)               │
│  Auth · Catalog · Search · Favorites · Watch history        │
│  Premium gating · Subscriptions · Payments · FCM jobs       │
│  Admin CRUD (videos, streams, banners, categories)          │
└───────────────────────────┬─────────────────────────────────┘
                            │ returns playable URLs only
                            ▼
┌─────────────────────────────────────────────────────────────┐
│  DATA PLANE (video bytes — NOT Laravel PHP)                 │
│  Priority-ordered mirrors:                                  │
│    1) Free CDN / object host (Cloudflare R2 free, Bunny     │
│       free tier, Archive.org, Mux free, self-hosted nginx)  │
│    2) HLS .m3u8 on cheap/static host                        │
│    3) Progressive MP4 fallback                              │
│    4) Local device file:// (Downloads)                      │
└─────────────────────────────────────────────────────────────┘
```

### Mapping Netflix’s three layers

| Netflix | Palm TV equivalent |
|---------|-------------------|
| **Client devices** | Flutter app (`streaming_app`) |
| **Backend (AWS)** | Laravel API + Filament admin on cPanel |
| **Open Connect (OCA)** | `streams` table mirrors + client-side failover + optional free CDN in front of origin |

---

## 3. Traffic routing & “API gateway”

### What Netflix does
- **ELB** balances traffic across zones.
- **Zuul 2** is the front door: routing, filters, auth, monitoring.

### What Palm TV should do ($0)

You already have a single origin. Treat **nginx (cPanel) + Laravel** as a lightweight gateway:

| Netflix concept | Palm TV implementation |
|-----------------|------------------------|
| API Gateway | `routes/api.php` versioned under `/api/v1/*` |
| Dynamic routing | Route groups: Auth, Media (Discovery), Play (detail + streams), User data |
| Filtering | Sanctum middleware, rate limiting (`ThrottleRequests`), premium sanitize in `MediaApiController` |
| Security | HTTPS only, Sanctum bearer tokens, CORS locked to app, no public write without auth |
| Load balancing | Not needed at MVP scale; if traffic grows, Cloudflare free proxy in front of cPanel (DNS + cache HTML/API carefully) |

### Recommended API domains (logical, not separate services)

```
Signup / Auth API     →  /api/v1/register|login|logout|password/*
Discovery API         →  /api/v1/media/home, /search, /categories/{slug}, /banners
Play API              →  /api/v1/media/video/{id}  (+ streams[], playable_url)
User data API         →  /api/v1/favorites, /watch-history, /user
```

Keep them in **one Laravel app** — Netflix microservices are for their scale, not yours. Modular folders/controllers are enough.

---

## 4. Core application APIs

### 4.1 Signup / Auth API (Netflix “non-member” flows)

**Today:** Sanctum register/login, OTP password reset, FCM token update.

**Zero-cost hardening:**
- Rate-limit auth endpoints aggressively (cPanel PHP + Laravel throttle).
- Keep billing/subscriptions in **MySQL** (ACID) — matches Netflix using MySQL for billing.
- Premium gating already nulls URLs for non-premium users — keep that on the **Play** path, never trust the client alone.

### 4.2 Discovery API (search + recommendations)

**Today:**
- Home: featured + categories
- Search: `title LIKE %q%`
- No real recommendation engine
- UI strings exist (“Recommended for You”, “Continue Watching”) but are under-wired

**Netflix:** Discovery + Spark ML personalization.

**Palm TV $0 substitute (ship this, not Spark):**

| Feature | Implementation |
|---------|----------------|
| **Continue Watching** | Already have `watch_histories` — expose as home row sorted by `updated_at`, resume position |
| **Because you watched X** | Same-category / same-tags videos excluding already watched |
| **Trending / Top 10** | `ORDER BY play_count DESC` or watch-history aggregation over last 7/30 days (MySQL query + cache) |
| **Search** | Upgrade from `%LIKE%` to full-text (`FULLTEXT` index on `title`, `description`) — free on MySQL |
| **Fallback list** | Hardcoded or DB “editorial” row when personalization query fails (Hystrix idea) |

No Kafka/Spark required until you have millions of events.

### 4.3 Play API (the most important Netflix parallel)

**Netflix Play API** orchestrates licensing + microservice calls when the user hits Play.

**Palm TV Play contract** (`GET /api/v1/media/video/{id}`) should return:

```json
{
  "id": 12,
  "title": "...",
  "is_premium": false,
  "playable_url": "https://...",
  "streams": [
    { "url": "https://cdn-a/.../master.m3u8", "resolution": "auto", "priority": 1 },
    { "url": "https://cdn-b/.../720.mp4", "resolution": "720p", "priority": 2 },
    { "url": "https://origin/.../720.mp4", "resolution": "720p", "priority": 3 }
  ],
  "download_url": "https://.../720.mp4",
  "resume_position_seconds": 142
}
```

**Client Play orchestration (Flutter / media_kit):**
1. Prefer offline `file://` if download completed.
2. Else try streams in **priority order**.
3. On buffer stall / error → failover to next mirror (this is your “OCA redundancy”).
4. Post watch-history heartbeats (throttled) so Continue Watching works.
5. Never ask Laravel to proxy video bytes.

You already store priority streams; **complete the loop with automatic failover** in `video_player_screen.dart`.

---

## 5. Data storage & caching

### Netflix map → Palm TV ($0)

| Netflix | Role | Palm TV substitute |
|---------|------|--------------------|
| **EVCache (Memcached)** | Hot keys: profiles, history, ratings | **Redis** (already in `docker-compose.yml`) or Laravel `CACHE_STORE=database` on cPanel |
| **SSD cache** | Local hot data | Flutter: `cached_network_image`, SharedPreferences, download files on device |
| **MySQL** | Billing / ACID | **Keep MySQL** for users, subscriptions, payments, catalog |
| **Cassandra** | Huge viewing history / events | **MySQL `watch_histories`** + optional archive table; prune old rows |
| **LiveVH / CompressedVH** | Hot vs cold history | Hot: last N positions in Redis/cache; cold: MySQL rows older than 30 days |

### What to cache (high ROI, free)

| Key | TTL | Why |
|-----|-----|-----|
| `home:feed` | 2–5 min | Biggest API; almost identical for guests |
| `video:{id}:meta` | 5–15 min | Detail + streams |
| `trending:7d` | 15–60 min | Expensive aggregation |
| `ads:config` | Already cached client-side | Keep |
| User favorites / history | Short TTL or invalidate on write | Personalized |

**Do not buy S3** for this. Catalog thumbnails and small assets can stay on cPanel `storage/app/public`. Large video files should live on **free/cheap object hosts or external URLs**, referenced by `streams.url` — Laravel only stores metadata.

### Media storage strategy without AWS S3

| Option | Cost | Use |
|--------|------|-----|
| **cPanel disk** | Already paid hosting | Thumbnails, small clips, admin uploads only |
| **External URL in admin** | Free | Paste Mux / Archive.org / any HTTPS MP4/HLS |
| **Cloudflare R2** | Free tier (generous egress rules vs S3) | Optional later; still $0 if within free quota |
| **Bunny.net / similar** | Free trial / tiny tier | Optional; not required for architecture |
| **Self-host nginx static** | Free on same VPS/cPanel | Serve `/media/*` with long cache headers |
| **HLS packaging** | Free (ffmpeg offline) | Pre-transcode once on a PC; upload `.m3u8` + segments |

**Rule:** Admin uploads video → store **URL string** in DB; prefer not to push multi-GB files through Laravel.

---

## 6. Stream processing & analytics (scaled down)

### Netflix
- **Kafka** — event bus  
- **Chukwa** — log collection → Hadoop/S3  
- **Spark** — recommendations / ML  

### Palm TV $0 pipeline

```
Flutter events  →  POST /api/v1/events (batched)
                 →  Laravel DB queue (already QUEUE_CONNECTION=database)
                 →  jobs write to `playback_events` table (MySQL)
                 →  nightly artisan command aggregates → trending / top10
```

| Netflix piece | Palm TV substitute |
|---------------|-------------------|
| Kafka | Laravel queues (database driver) or Redis queue if Redis is free on host |
| Chukwa / S3 logs | Laravel log files + optional `playback_events` table |
| Spark ML | SQL aggregations + rule-based “recommended” rows |
| Real-time personalization | “Continue watching” + category affinity (count watches per category) |

**Events worth logging (tiny payloads):**
- `play_start`, `play_progress` (every 30s), `play_complete`, `play_error`, `search_query`, `download_complete`

Skip Hadoop. A weekly `php artisan palm:recompute-trending` is enough.

---

## 7. Resilience, deployment & monitoring

### Netflix
- **Hystrix** — circuit breakers / fallbacks  
- **Titus** — containers  
- **Elasticsearch** — logs / support / monitoring  

### Palm TV $0 resilience matrix

| Failure | Netflix-style behavior | Palm TV action |
|---------|------------------------|----------------|
| Recommendation service down | Show Top 10 | Serve cached `trending` or editorial “Featured” |
| Primary stream CDN fails | Other OCA | Next `streams[]` priority URL in player |
| API slow / timeout | Degraded UI | Dio timeouts + Riverpod cached last home feed |
| Auth token expired | Re-auth | Interceptor → login; keep offline downloads usable |
| Search fails | Empty with message | Fallback: recent / popular titles from cache |

### Deployment
- **Prod:** keep cPanel + Laravel (Filament `/admin`).
- **Local:** Docker Compose (nginx, PHP-FPM, MySQL, Redis) — already present.
- **No Titus.** Use git deploy / cPanel pull; optional GitHub Actions free tier for tests only.

### Monitoring without Elastic
| Need | Free tool |
|------|-----------|
| Uptime | UptimeRobot free / Cloudflare |
| App crashes | Firebase Crashlytics free tier |
| API errors | Laravel log + Filament simple “failed jobs” |
| Slow queries | MySQL slow query log on cPanel |
| Push | FCM (already wired) |

---

## 8. Frontend (Flutter) — seamless UX checklist

These are the client-side equivalents of Netflix’s “feels instant everywhere” work.

### Playback
- [x] `media_kit` with large buffers / cache props  
- [ ] **Mirror failover** on error / prolonged stall  
- [ ] Adaptive choice: prefer HLS when available; MP4 fallback  
- [ ] Resume from `watch_histories` position  
- [ ] Offline `file://` path when download complete  

### Perceived performance
- [ ] Cache last successful home JSON locally (SharedPreferences / file) for cold start  
- [ ] Prefetch next clip URL while current clip plays (Clips tab)  
- [ ] Skeleton loaders matching final layout (already design-system friendly)  
- [ ] Image CDN-like behavior via `cached_network_image` + sensible cache width  

### Downloads (your offline “edge”)
Netflix downloads are a personal CDN on the device. You already have:
- Per-user download dirs  
- Dio progressive MP4 (+ optional parallel ranges)  
- Pause / resume / cancel  

**Zero-cost improvements:**
- Always resolve `download_url` to a **progressive MP4** (never raw multi-variant HLS for offline).
- Cap concurrent downloads; surface storage warnings.
- Keep metadata in SharedPreferences (or migrate to a tiny local DB later if needed).

### Discovery UI wiring
- Wire **Continue Watching** home row to existing watch-history API.
- Wire **Recommended / Top 10** to cheap backend aggregates.
- Keep Search snappy with debounce + cancel in-flight Dio requests.

---

## 9. Backend (Laravel) — control-plane checklist

| Area | Status | Next $0 step |
|------|--------|--------------|
| Sanctum auth | Done | Throttle + lockout |
| Home / categories / search | Done | Cache home; FULLTEXT search |
| Streams + priority | Schema done | Ensure admin always sets ≥2 mirrors when possible |
| Premium URL sanitization | Done | Keep server-side only |
| Favorites / watch history | Done | Power Continue Watching |
| Subscriptions / payments | Models exist | Keep on MySQL |
| FCM new content | Done | Topic hygiene |
| S3 disk in config | Unused (good) | Leave empty; do not enable until free R2-like option |
| Redis | In Docker | Enable for cache/queue when available on host |
| Live channels | Admin only | Expose API only when product needs it |

---

## 10. Side-by-side architecture map (cheat sheet)

| Netflix component | Palm TV analog | Cost |
|-------------------|----------------|------|
| Client apps | Flutter Palm TV | $0 |
| AWS business backend | Laravel + Filament on cPanel | Existing hosting |
| ELB | Cloudflare free proxy (optional) / single nginx | $0 |
| Zuul API Gateway | `routes/api.php` + middleware | $0 |
| Signup API | AuthController + Sanctum | $0 |
| Discovery API | Media home/search/categories + SQL recs | $0 |
| Play API | `media/video/{id}` + streams orchestration | $0 |
| Open Connect CDN | Multi-URL `streams` + player failover + free CDN/static host | $0 |
| EVCache | Redis / DB cache | $0 |
| MySQL (billing) | MySQL subscriptions/payments | Existing |
| Cassandra | MySQL watch_histories (+ prune) | $0 |
| Kafka | Laravel database/Redis queues | $0 |
| Chukwa / S3 logs | Laravel logs + events table | $0 |
| Spark | Artisan SQL aggregations | $0 |
| Hystrix | Fallbacks in API + Flutter | $0 |
| Titus | Docker Compose (dev) / cPanel (prod) | $0 |
| Elasticsearch | Firebase Crashlytics + Laravel logs + uptime ping | $0 |

---

## 11. Phased roadmap (implementation order)

### Phase A — Seamless Play (highest user impact)
1. Player mirror failover across `streams` by priority.  
2. Resume playback from watch history.  
3. Ensure every published title has a progressive `download_url` for offline.  
4. Stop serving video through PHP; URLs only.

### Phase B — Discovery that feels personal
1. Home row: Continue Watching.  
2. Home row: Top 10 / Trending (MySQL aggregate + cache).  
3. “More like this” = same category.  
4. FULLTEXT search.

### Phase C — Control-plane speed
1. Cache `home` and `video/{id}` responses.  
2. Enable Redis where free (Docker now; cPanel Redis if offered).  
3. Queue non-critical work (FCM, aggregates).

### Phase D — Observability & resilience
1. Playback error events → API.  
2. Circuit-style fallbacks for home personalization.  
3. Crashlytics + uptime monitor.

### Explicitly out of scope until you have budget/users
- AWS S3 / CloudFront  
- Real Kafka / Cassandra / Spark  
- Multi-region active-active  
- Building a private Open Connect appliance network  

---

## 12. Non-negotiable design rules (Palm TV)

1. **APIs return URLs; they do not stream video bytes.**  
2. **Every title should have ≥2 playable sources when possible** (primary + fallback).  
3. **Offline is a first-class edge** — downloads reduce origin load for free.  
4. **MySQL for money and identity; cache for catalogs; device for media copies.**  
5. **When personalization fails, show editorial/featured — never a blank home.**  
6. **No paid object storage until free tiers and cPanel disk are exhausted.**  
7. **Prefer ffmpeg pre-packaged HLS + static hosting over runtime transcoding on cPanel.**  

---

## 13. Current stack reference (source of truth)

| Layer | Stack |
|-------|--------|
| Mobile | Flutter, Riverpod, Dio, media_kit, secure storage, SharedPreferences, AdMob, FCM |
| Backend | Laravel 13, Filament, Sanctum, Spatie Permission, Kreait Firebase |
| Host | cPanel — `https://admin.spynigerianews.com` |
| Local | Docker Compose (nginx, PHP-FPM, MySQL, Redis), SQLite optional |
| Media | HLS `.m3u8` + progressive MP4 via `video_url` / `streams` |
| Docs nearby | `streaming_app/flutter_handoff_brief.md`, `streaming-backend/BACKEND_REVIEW_FINDINGS.md` |

---

## 14. Summary

Netflix’s seamless experience comes from **separating control plane from video delivery**, **redundant edges**, **aggressive caching**, **event-driven personalization**, and **graceful degradation**. Palm TV can copy that *architecture*, not their *invoice*:

- Laravel + Filament = control plane  
- Priority stream mirrors + Flutter failover + device downloads = poor-man’s Open Connect  
- MySQL + Redis/DB cache + queues + SQL “recommendations” = poor-man’s Cassandra/Kafka/Spark  
- Fallbacks everywhere = poor-man’s Hystrix  

Ship Phase A and B first — users feel smoothness long before you need a single paid cloud bucket.

---

## 15. Implementation status (backend)

Control-plane Phase B–D items are implemented in `streaming-backend`:

| Feature | Status |
|---------|--------|
| Cached home / banners / video / search | Done (`CatalogCache`) |
| Home: `trending`, `continue_watching`, `recommended` | Done |
| FULLTEXT search + LIKE fallback | Done |
| `POST /api/v1/events` playback event bus | Done |
| `GET /api/v1/media/video/{id}/related` | Done |
| `play_count` / `trending_score` + `palm:recompute-trending` | Done |
| Auth tighter throttles | Done |
| Cache bust on Video/Banner/Category edits | Done |

**Prod deploy steps:** see [`CPANEL_PROD_SYNC.md`](./CPANEL_PROD_SYNC.md).
