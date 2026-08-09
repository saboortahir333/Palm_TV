# Palm TV — Scale Optimizations Deployed + cPanel Steps

> Code changes are in this repo (Flutter + Laravel). **CDN / Cloudflare is deferred** as requested.  
> Last updated: August 2, 2026

---

## What was implemented (no CDN)

### Backend (`streaming-backend`)

| Change | Why |
|--------|-----|
| Slim discovery payloads (home / category / search / related) — **no streams/episodes joins** | Huge JSON + DB cost cut |
| Category API pagination (`?page=&per_page=`) | Unbounded lists |
| `CatalogCache::forgetVideo` no longer flushes entire home on every play | Stops cache thrash |
| Admin video updates still call `forgetVideoAndCatalog` | Correct invalidation |
| `/v1/events` → `ProcessPlaybackEventsJob::dispatchAfterResponse` | Fast request path; no worker required |
| Watch-history prune moved to `palm:prune-watch-history` (scheduled) | No DELETE on every GET/POST |
| Migration: discovery indexes + unique favorites + watch_history index | Query + integrity |
| Login revokes old `mobile-app` tokens | Token pile-up |
| `fcm_token` hidden from API user JSON | Privacy |
| Throttles on favorites / watch-history / downloads / FCM writes | Abuse protection |
| `.env.example` Redis guidance | Ready when Redis is available |

### Flutter (`streaming_app`)

| Change | Why |
|--------|-----|
| `HorizontalScrollList` → horizontal `ListView.separated` | Virtualized home rows |
| `memCacheWidth` / `memCacheHeight` on cards, banners, search, details | Lower RAM / jank |
| Home + banners loaded in parallel | Faster home |
| Dio retries on timeout / 5xx | Flaky networks |
| Video details hydrates full streams/episodes via `getVideoDetails` | Works with slim discovery |
| HLS offline enqueue in windows of 48 | Avoid thousands of tasks at once |

**Still deferred:** Cloudflare / CDN for video bytes.

---

## Exact cPanel steps (`admin.spynigerianews.com`)

Do these on the **production** Laravel root (same folder that serves `https://admin.spynigerianews.com`).

### 1. Upload / sync code

Upload or git-pull at least:

```
app/Services/CatalogCache.php
app/Http/Controllers/API/MediaApiController.php
app/Http/Controllers/API/AuthController.php
app/Models/User.php
app/Models/Video.php
app/Jobs/ProcessPlaybackEventsJob.php
app/Console/Commands/PruneWatchHistory.php
database/migrations/2026_08_02_000001_scale_indexes_and_favorites_unique.php
routes/api.php
routes/console.php
```

(Or sync the whole `streaming-backend` app except `.env` / `storage` / `vendor` if you prefer.)

### 2. SSH or Terminal (cPanel → Terminal / SSH Access)

```bash
cd ~/path/to/admin.spynigerianews.com   # your real Laravel root

php artisan migrate --force
php artisan config:clear
php artisan cache:clear
php artisan route:clear
php artisan view:clear
```

If migrate fails on an index that already exists, re-run after fixing — the migration checks `indexExists` for MySQL/SQLite.

### 3. Cron (cPanel → Cron Jobs)

Ensure Laravel scheduler runs every minute:

```bash
* * * * * cd /home/USER/path/to/laravel && php artisan schedule:run >> /dev/null 2>&1
```

This runs:

- `palm:recompute-trending` (hourly)
- `palm:prune-watch-history` (daily 03:15)
- existing notify / backup commands

### 4. Optional but recommended — Redis (if your host offers it)

In production `.env`:

```env
CACHE_STORE=redis
QUEUE_CONNECTION=redis
SESSION_DRIVER=redis
REDIS_HOST=127.0.0.1
REDIS_PASSWORD=your_redis_password_if_any
REDIS_PORT=6379
```

Then:

```bash
php artisan config:clear
php artisan cache:clear
```

If Redis is **not** available, leave:

```env
CACHE_STORE=database
QUEUE_CONNECTION=database
```

Events still work via `dispatchAfterResponse` (no Redis required).

### 5. Optional queue worker (only if using Redis/database queues for other jobs like FCM)

cPanel → Setup Node.js / Supervisor is rare; common pattern is cron:

```bash
* * * * * cd /home/USER/path/to/laravel && php artisan queue:work --stop-when-empty --max-time=50 >> /dev/null 2>&1
```

FCM `SendNewContentNotification` uses `ShouldQueue` — without a worker, new-content pushes wait in the `jobs` table. Keep this cron if you use queued FCM.

### 6. Smoke-test API

In a browser or Postman:

1. `GET https://admin.spynigerianews.com/api/v1/media/home`  
   - Response should succeed; video objects should have **empty** `streams` / `episodes` arrays but still have `video_url` / thumbnails.
2. `GET https://admin.spynigerianews.com/api/v1/media/video/{id}`  
   - Full streams/episodes for play.
3. Open Palm TV app → Home → open a title → Play (details hydrate).

### 7. Ship the app

```powershell
cd D:\client-project-Flutter\client-project\streaming_app
# ensure version: 1.0.1+2 (or higher) in pubspec.yaml
flutter clean
flutter pub get
flutter build appbundle --release
```

Upload `build\app\outputs\bundle\release\app-release.aab` to Play Console closed testing.

---

## Files checklist for closed testing

- [ ] Backend migrated + caches cleared on cPanel  
- [ ] Cron scheduler active  
- [ ] Home API returns slim cards; details API returns full play data  
- [ ] App rebuilt with new Flutter optimizations + bumped versionCode  
- [ ] CDN still deferred (OK for now)

---

## If something breaks

| Symptom | Fix |
|---------|-----|
| Home empty after deploy | `php artisan cache:clear` (old fat cache blob incompatible) |
| Play has no URL | Confirm `videos.video_url` populated; details hydrate on open |
| Favorites unique migrate fails | Dedupe favorites manually then re-run migrate |
| Queue table filling | Start queue:work cron or set `QUEUE_CONNECTION=sync` temporarily for FCM |
