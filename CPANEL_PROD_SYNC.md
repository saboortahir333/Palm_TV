# Palm TV — Sync Local Backend → cPanel Production

> **Production:** `https://admin.spynigerianews.com`  
> **Local folder:** `streaming-backend/`  
> **Goal:** Deploy the Netflix-style control-plane optimizations without buying new cloud services.

---

## What you are deploying

| Change | Path |
|--------|------|
| Optimized Media API (cache, trending, continue watching, search, events) | `app/Http/Controllers/API/MediaApiController.php` |
| Routes (events, related, tighter auth throttle) | `routes/api.php` |
| Catalog cache helper | `app/Services/CatalogCache.php` |
| Playback events model | `app/Models/PlaybackEvent.php` |
| Video cache bust + play_count casts | `app/Models/Video.php` |
| Banner/category cache bust | `app/Providers/AppServiceProvider.php` |
| Trending recompute command | `app/Console/Commands/RecomputeTrending.php` |
| Scheduler entry | `routes/console.php` |
| Migration | `database/migrations/2026_07_19_200000_optimize_discovery_and_playback.php` |

**Do not overwrite on prod:** `.env`, `storage/`, `vendor/` (unless you run composer on server), uploaded media under `storage/app/public`.

---

## Before you start (local)

1. Confirm changes work locally:

```powershell
cd d:\client-project-Flutter\client-project\streaming-backend
php artisan migrate
php artisan palm:recompute-trending
php artisan route:list --path=api/v1
```

2. Optional smoke tests (local URL):

```text
GET  /api/v1/media/home
GET  /api/v1/media/video/1
GET  /api/v1/search?q=test
GET  /api/v1/media/video/1/related
POST /api/v1/events   (Bearer token)  body: {"event_type":"play_start","video_id":1}
```

3. Zip only what you need (exclude junk):

```powershell
cd d:\client-project-Flutter\client-project
Compress-Archive -Path streaming-backend\app, streaming-backend\routes, streaming-backend\database\migrations\2026_07_19_200000_optimize_discovery_and_playback.php -DestinationPath palm-backend-update.zip -Force
```

Or use **FileZilla / cPanel File Manager** to upload individual folders (safer).

---

## Exact cPanel sync steps

### Step 1 — Backup production (mandatory)

In **cPanel → File Manager**, open the Laravel root for Palm TV (often something like):

```text
public_html/   OR   admin.spynigerianews.com/   OR   domains/admin.spynigerianews.com/public_html/
```

Find the folder that contains `artisan`, `app/`, `routes/`, `.env`.

1. Select that folder → **Compress** → download a full zip backup.  
2. In **phpMyAdmin**, export the MySQL database used by `.env` (`DB_DATABASE`).

Keep both backups until you verify the app still works.

### Step 2 — Identify document root vs Laravel root

Typical cPanel Laravel layout:

```text
/home/USER/admin.spynigerianews.com/          ← Laravel root (artisan lives here)
  app/
  bootstrap/
  config/
  database/
  routes/
  storage/
  vendor/
  .env
  public/                                     ← often mapped as domain docroot
    index.php
    storage → ../storage/app/public
```

If the domain points at `public/`, upload code into the **parent** (Laravel root), not only into `public/`.

### Step 3 — Upload changed files (overwrite carefully)

Upload / replace these paths on the server (same relative paths as local):

```text
app/Http/Controllers/API/MediaApiController.php
app/Services/CatalogCache.php                 ← new folder/file
app/Models/PlaybackEvent.php                  ← new
app/Models/Video.php
app/Providers/AppServiceProvider.php
app/Console/Commands/RecomputeTrending.php    ← new
routes/api.php
routes/console.php
database/migrations/2026_07_19_200000_optimize_discovery_and_playback.php
```

**Do not upload:**

- `.env`
- `storage/logs/*`
- `storage/app/*` (media)
- `vendor/` (unless you will run Composer — see Step 5)
- `node_modules/`

### Step 4 — Run migration on production MySQL

Use **cPanel → Terminal** (SSH) if available, else **Cron once**, else a temporary artisan runner.

#### Option A — SSH / Terminal (preferred)

```bash
cd ~/path/to/laravel-root   # folder that contains artisan
php artisan migrate --force
php artisan palm:recompute-trending
php artisan cache:clear
php artisan config:clear
php artisan route:clear
php artisan view:clear
```

#### Option B — No SSH: one-time PHP runner

1. Create `public/run_migrate_once.php` (temporary):

```php
<?php
require __DIR__ . '/../vendor/autoload.php';
$app = require __DIR__ . '/../bootstrap/app.php';
$kernel = $app->make(Illuminate\Contracts\Console\Kernel::class);
$kernel->call('migrate', ['--force' => true]);
echo $kernel->output();
$kernel->call('palm:recompute-trending');
echo $kernel->output();
$kernel->call('cache:clear');
unlink(__FILE__); // self-delete
```

2. Visit: `https://admin.spynigerianews.com/run_migrate_once.php`  
3. Confirm it deleted itself. If not, **delete it manually immediately**.

#### Option C — phpMyAdmin (SQL only, if artisan impossible)

Only if you cannot run artisan. Run against the app DB:

```sql
ALTER TABLE videos
  ADD COLUMN play_count BIGINT UNSIGNED NOT NULL DEFAULT 0 AFTER is_active,
  ADD COLUMN trending_score INT UNSIGNED NOT NULL DEFAULT 0 AFTER play_count;

-- Deduplicate watch history then add unique key
DELETE wh1 FROM watch_histories wh1
INNER JOIN watch_histories wh2
  ON wh1.user_id = wh2.user_id AND wh1.video_id = wh2.video_id AND wh1.id < wh2.id;

ALTER TABLE watch_histories
  ADD UNIQUE INDEX watch_histories_user_id_video_id_unique (user_id, video_id);

CREATE TABLE IF NOT EXISTS playback_events (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT UNSIGNED NULL,
  video_id BIGINT UNSIGNED NULL,
  event_type VARCHAR(64) NOT NULL,
  position_seconds INT UNSIGNED NULL,
  error_code VARCHAR(64) NULL,
  meta JSON NULL,
  created_at TIMESTAMP NULL,
  updated_at TIMESTAMP NULL,
  INDEX playback_events_event_type_created_at_index (event_type, created_at),
  INDEX playback_events_video_id_created_at_index (video_id, created_at),
  CONSTRAINT playback_events_user_id_foreign FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE SET NULL,
  CONSTRAINT playback_events_video_id_foreign FOREIGN KEY (video_id) REFERENCES videos(id) ON DELETE SET NULL
);

ALTER TABLE videos ADD FULLTEXT INDEX videos_title_description_fulltext (title, description);

INSERT INTO migrations (migration, batch)
SELECT '2026_07_19_200000_optimize_discovery_and_playback', IFNULL(MAX(batch),0)+1 FROM migrations;
```

If a column/index already exists, skip that statement.

### Step 5 — Composer (only if vendor is missing classes)

These changes use only existing Laravel packages — **no new Composer packages**. Skip Composer unless the server errors on missing classes.

If needed:

```bash
composer install --no-dev --optimize-autoloader
```

### Step 6 — Wire the scheduler (cPanel Cron)

Netflix-style trending needs the hourly job.

**cPanel → Cron Jobs → Add:**

```bash
* * * * * cd /home/USER/path/to/laravel-root && php artisan schedule:run >> /dev/null 2>&1
```

Replace `/home/USER/path/to/laravel-root` with the real path that contains `artisan`.

This already runs your existing subscription/live/backup schedules plus `palm:recompute-trending` hourly.

### Step 7 — Verify production API

In a browser or Postman:

| Check | URL |
|-------|-----|
| Home (now includes trending / continue_watching / recommended) | `https://admin.spynigerianews.com/api/v1/media/home` |
| Video detail (+ `resume_position_seconds` when logged in) | `https://admin.spynigerianews.com/api/v1/media/video/1` |
| Related | `https://admin.spynigerianews.com/api/v1/media/video/1/related` |
| Search | `https://admin.spynigerianews.com/api/v1/search?q=a` |
| Health | `https://admin.spynigerianews.com/up` |

Expected home JSON keys (backward compatible):

```json
{
  "success": true,
  "data": {
    "featured_videos": [],
    "categories": [],
    "trending": [],
    "continue_watching": [],
    "recommended": []
  }
}
```

Existing Flutter app keeps working — it still reads `featured_videos` + `categories`. New keys are ready for the next app update.

### Step 8 — Storage link (if thumbnails 404)

```bash
php artisan storage:link
```

### Step 9 — Optional Redis (still $0 if cPanel offers it)

If Redis is available on hosting, in prod `.env`:

```env
CACHE_STORE=redis
QUEUE_CONNECTION=redis
REDIS_HOST=127.0.0.1
REDIS_PASSWORD=null
REDIS_PORT=6379
```

Otherwise keep:

```env
CACHE_STORE=database
QUEUE_CONNECTION=database
```

Then:

```bash
php artisan cache:clear
php artisan config:cache
```

---

## Rollback (if something breaks)

1. Restore the zip backup of the Laravel folder from Step 1.  
2. Restore the MySQL dump in phpMyAdmin.  
3. Clear caches again:

```bash
php artisan cache:clear
php artisan config:clear
```

---

## Post-deploy checklist

- [ ] `/api/v1/media/home` returns `success: true`  
- [ ] Filament admin `/admin` still loads  
- [ ] Login/register still works  
- [ ] Video play URLs still absolute HTTPS  
- [ ] Cron `schedule:run` is active  
- [ ] Temporary `run_migrate_once.php` deleted  
- [ ] Flutter app still opens home / search / player  

---

## Sync habit going forward

| Do | Don't |
|----|-------|
| Upload only changed PHP/migration files | Upload entire project including `.env` |
| Always backup DB + code first | Run migrate without backup |
| Run `migrate --force` then `cache:clear` | Leave old opcode/config cache |
| Keep media on disk / external URLs | Proxy big videos through PHP |

Local → Prod is always: **backup → upload code → migrate → clear cache → verify API**.
