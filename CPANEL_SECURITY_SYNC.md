# Palm TV — Security Hardening Sync → cPanel (`admin.spynigerianews.com`)

> **Ads left untouched** (`public/api/ads-config.php` unchanged).  
> **Local folder:** `streaming-backend/`  
> **Production:** `https://admin.spynigerianews.com`

This deploys the critical + recommended security fixes (no ads migration).

---

## What changed (upload these)

| Path | Why |
|------|-----|
| `app/Models/User.php` | `is_admin` + Filament `canAccessPanel` |
| `app/Filament/Resources/UserResource.php` | Admin toggle; optional password on edit |
| `app/Http/Controllers/API/AuthController.php` | Password confirm; captcha-gated register; local-only OTP/mail debug |
| `app/Services/RegistrationCaptcha.php` | **New** — one-time math captcha for signup |
| `routes/api.php` | `GET /api/v1/auth/captcha` |
| `app/Http/Controllers/API/MediaApiController.php` | Strict `video_id` validation |
| `config/sanctum.php` | Token expiry **60 days** |
| `config/session.php` | Explicit `SESSION_SECURE_COOKIE` default |
| `config/cors.php` | **New** — locked origins (no `*`) |
| `database/migrations/2026_07_25_120000_add_is_admin_to_users_table.php` | **New** |
| `.env.example` | Prod security env keys documented |
| `.gitignore` | Secret file patterns |

**Flutter** (ship in next app build — not required for this backend zip):

- `api_client.dart` — clear session + go to login on **401**
- login/register validation aligned with server
- secure storage Android/iOS options
- Android R8 minify + optional `key.properties` release signing

**Do not upload:** `.env`, `storage/`, `vendor/`, `public/api/ads-config.php` (ads left alone), media, zip junk.

---

## Exact cPanel steps

### Step 1 — Backup (mandatory)

1. In **cPanel → File Manager**, open the Laravel root for `admin.spynigerianews.com` (folder that contains `artisan`, `app/`, `.env`).
2. Compress that folder → download zip.
3. **phpMyAdmin** → export the DB named in prod `.env` (`DB_DATABASE`).

### Step 2 — Find Laravel root vs `public/`

Typical layout:

```text
/home/USER/admin.spynigerianews.com/     ← upload code HERE (has artisan)
  app/
  config/
  routes/
  database/
  .env
  public/                                ← domain document root
```

Upload into the **parent** of `public/`, not only into `public/`.

### Step 3 — Upload / replace files

Upload these paths (same relative layout as local `streaming-backend/`):

```text
app/Models/User.php
app/Filament/Resources/UserResource.php
app/Http/Controllers/API/AuthController.php
app/Http/Controllers/API/MediaApiController.php
app/Services/RegistrationCaptcha.php
config/sanctum.php
config/session.php
config/cors.php
config/palm.php
routes/api.php
database/migrations/2026_07_25_120000_add_is_admin_to_users_table.php
```

### Step 4 — Edit production `.env` (do not replace the file)

Open existing prod `.env` in File Manager and set/add:

```env
APP_ENV=production
APP_DEBUG=false
MAIL_DEBUG=false

SESSION_SECURE_COOKIE=true
SESSION_HTTP_ONLY=true
SESSION_SAME_SITE=lax

CORS_ALLOWED_ORIGINS=https://admin.spynigerianews.com

# REQUIRED for Filament login until is_admin=1 is set on your user
# Use the EXACT email stored in the users table
ADMIN_EMAILS=admin@spynigeranews.com
```

Save. Do **not** change `APP_KEY`, DB_*, or mail passwords unless you intend to.

**If `/admin` logs in then kicks you back to login:** you are authenticated but `canAccessPanel` denied you. Fix with `ADMIN_EMAILS` (above) **or** phpMyAdmin:

```sql
-- 1) Add column if missing
ALTER TABLE users
  ADD COLUMN is_admin TINYINT(1) NOT NULL DEFAULT 0 AFTER email;

-- 2) Promote your admin (use the email that exists in DB)
UPDATE users SET is_admin = 1 WHERE email = 'admin@spynigeranews.com';

-- Confirm the user exists / password row is there
SELECT id, email, is_admin FROM users WHERE email LIKE '%admin%';
```

Then clear caches (Step 5). Also upload `config/palm.php` (ADMIN_EMAILS must go through config, not `env()` in the model, or `config:cache` breaks allowlist).


### Step 5 — Run migration

#### Option A — SSH / cPanel Terminal (preferred)

```bash
cd ~/path/to/laravel-root   # folder with artisan
php artisan migrate --force
php artisan config:clear
php artisan cache:clear
php artisan route:clear
php artisan view:clear
php artisan config:cache
```

#### Option B — No SSH: one-time runner

1. Create `public/run_security_migrate_once.php`:

```php
<?php
require __DIR__ . '/../vendor/autoload.php';
$app = require __DIR__ . '/../bootstrap/app.php';
$kernel = $app->make(Illuminate\Contracts\Console\Kernel::class);
$kernel->call('migrate', ['--force' => true]);
echo nl2br(e($kernel->output()));
$kernel->call('config:clear');
$kernel->call('cache:clear');
$kernel->call('route:clear');
$kernel->call('view:clear');
unlink(__FILE__);
```

2. Visit: `https://admin.spynigerianews.com/run_security_migrate_once.php`
3. Confirm the file self-deleted; if not, **delete it immediately**.

#### Option C — phpMyAdmin only (if artisan impossible)

```sql
ALTER TABLE users
  ADD COLUMN is_admin TINYINT(1) NOT NULL DEFAULT 0 AFTER email;

INSERT INTO migrations (migration, batch)
SELECT '2026_07_25_120000_add_is_admin_to_users_table', IFNULL(MAX(batch),0)+1 FROM migrations;
```

Skip `ADD COLUMN` if it already exists.

### Step 6 — Grant yourself admin (critical)

After migrate, either:

**A.** You already set `ADMIN_EMAILS=your@email.com` in `.env` → log into `/admin` with that user.

**B.** Or in phpMyAdmin:

```sql
UPDATE users SET is_admin = 1 WHERE email = 'your-admin@email.com';
```

Then clear config cache again if you use `config:cache`:

```bash
php artisan config:clear
php artisan config:cache
```

### Step 7 — Verify

| Check | Expected |
|-------|----------|
| `https://admin.spynigerianews.com/admin` | Your admin email can log in; random mobile user cannot |
| `https://admin.spynigerianews.com/api/v1/media/home` | `success: true` |
| Login / register from app | Still works |
| Register without `password_confirmation` | Validation error |
| Temp migrate PHP file | Gone |

### Step 8 — Post-deploy checklist

- [ ] `APP_DEBUG=false`
- [ ] `MAIL_DEBUG=false` / unset
- [ ] `SESSION_SECURE_COOKIE=true`
- [ ] `ADMIN_EMAILS` set **or** `is_admin=1` for your account
- [ ] Migration applied (`is_admin` column exists)
- [ ] `config:cache` refreshed after `.env` edits
- [ ] `/admin` works for you; blocked for normal users
- [ ] No `run_security_migrate_once.php` left in `public/`
- [ ] Ads still work (unchanged endpoint)

---

## Rollback

1. Restore Laravel folder zip from Step 1.  
2. Restore DB dump.  
3. `php artisan config:clear && php artisan cache:clear`

---

## Flutter release (separate from cPanel)

When you ship the next APK:

```bash
cd streaming_app
flutter build appbundle --release --obfuscate --split-debug-info=build/debug-info
```

Optional store signing: create `android/key.properties` + keystore (see Android docs). Without it, release still uses debug signing but R8 minify is on.

---

## Note on existing mobile tokens

Sanctum expiry is now **60 days**. Tokens older than that will get **401**; the updated Flutter client clears storage and shows login. Old app builds without the 401 handler may look “broken” until users re-login or you ship the Flutter update.
