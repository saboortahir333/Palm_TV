# Clips Feed Precompute — cPanel Deploy (database cache + queue)

**Account:** `braneake@business80` (shared hosting, no Redis/Supervisor)  
**API:** `https://admin.spynigerianews.com`

---

## 1. Production `.env` changes

```env
CACHE_STORE=database
CACHE_DRIVER=database
QUEUE_CONNECTION=database
```

Optional tuning:

```env
CLIPS_FEED_TTL_SECONDS=10800
CLIPS_FEED_BATCH_SIZE=20
```

Then:

```bash
cd ~/path/to/laravel-root
php artisan config:clear
php artisan cache:clear
```

---

## 2. Ensure cache + jobs tables exist

Migrations are already in the repo (`0001_01_01_000001_create_cache_table`, `0001_01_01_000002_create_jobs_table`).

```bash
php artisan migrate --force
```

If tables were never created manually:

```bash
php artisan cache:table
php artisan queue:table
php artisan migrate --force
```

---

## 3. Cron jobs (cPanel → Cron Jobs)

**Existing** (keep as-is, every 5 min):

```bash
*/5 * * * * cd /home/braneake/path/to/laravel-root && php artisan schedule:run >> /dev/null 2>&1
```

**Add** queue worker burst (every 5 min, drains queued precompute jobs):

```bash
*/5 * * * * cd /home/braneake/path/to/laravel-root && php artisan queue:work --stop-when-empty --max-time=250 --tries=1 >> storage/logs/queue-worker.log 2>&1
```

Replace `/home/braneake/path/to/laravel-root` with the folder containing `artisan`.

---

## 4. Upload changed files

```
config/cache.php
config/queue.php
config/clips.php
app/Services/Gateway/ClipsFeedService.php
app/Services/Gateway/MovieCatalogService.php
app/Jobs/PrecomputeClipsFeedJob.php
app/Console/Commands/PrecomputeClipsFeeds.php
app/Console/Commands/BenchmarkClipsFeed.php
routes/console.php
scripts/benchmark-clips-feed-http.sh
```

---

## 5. Warm cache + verify

```bash
php artisan palm:precompute-clips-feeds --sync          # guest feed inline
php artisan queue:work --stop-when-empty --max-time=250 --tries=1
php artisan palm:benchmark-clips-feed
```

---

## 6. Measure before/after HTTP latency (cPanel Terminal)

**Before** (cold cache — clear guest key first):

```bash
php artisan tinker --execute="Illuminate\Support\Facades\Cache::forget('palm:clips:feed:guest');"
bash scripts/benchmark-clips-feed-http.sh
```

**After** (warm cache):

```bash
php artisan palm:precompute-clips-feeds --sync
bash scripts/benchmark-clips-feed-http.sh
```

Or single curl with timing:

```bash
curl -sS -o /dev/null -w "time_total=%{time_total}s http=%{http_code}\n" \
  "https://admin.spynigerianews.com/api/v1/media/clips?per_page=20"
```

Check `meta.source` in JSON — `precomputed` when cache hit.

**Resource limits:** watch for `Allowed memory size exhausted` or `Maximum execution time` in `storage/logs/laravel.log` and `queue-worker.log`. Note `php -i | grep -E 'memory_limit|max_execution_time'`.

---

## Batching strategy

| What | How often | Load |
|------|-----------|------|
| Guest feed | Every scheduler tick (5 min) | 1 queued job |
| Active users | 20 per tick, round-robin | Up to 21 jobs / 5 min |
| TTL | 3 hours | Stale feeds expire naturally |
| Cache miss | Live query + queue warm job | No user-facing failure |

With 100 active users, each user feed refreshes about every 25 minutes.

---

## Rollback

```env
QUEUE_CONNECTION=sync
CACHE_STORE=file
```

```bash
php artisan config:clear
```

Feed endpoint still works via live query path.
