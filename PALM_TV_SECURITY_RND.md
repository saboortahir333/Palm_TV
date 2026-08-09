# Palm TV — Security R&D Report

> **Scope:** Flutter client (`streaming_app`) + Laravel/Filament backend (`streaming-backend`)  
> **Auth model:** Laravel Sanctum personal access tokens (Bearer) for mobile; Filament session cookies for admin  
> **Related docs:** `PALM_TV_NETFLIX_ARCHITECTURE.md`, `CPANEL_PROD_SYNC.md`  
> **Date:** July 2026

This document maps industry security practices for Flutter + PHP/Laravel apps onto **what Palm TV already does**, **what is missing**, and **what to fix first**. It is not generic advice — every claim is tied to this codebase.

---

## 1. Executive summary

Palm TV already has a solid MVP security foundation:

- HTTPS API base URL to production
- Sanctum bearer tokens stored in `FlutterSecureStorage`
- Layered rate limiting on auth and public APIs
- Hashed passwords + hashed OTP for password reset
- Server-side premium URL redaction (client is not trusted alone)
- Eloquent / parameterized queries on the main Laravel API

Production readiness is undermined by a few **critical** gaps:

1. Hardcoded database credentials in a public PHP script (`public/api/ads-config.php`)
2. Open CORS (`Access-Control-Allow-Origin: *`)
3. Non-expiring Sanctum tokens (`expiration => null`)
4. Android release builds signed with the debug keystore; no Dart/R8 obfuscation
5. RBAC packages installed but not wired (Spatie Permission / Filament Shield unused)

**Bottom line:** Treat auth storage + Sanctum + throttles + OTP as keepable foundations. Prioritize credential rotation, retiring the standalone ads script, token expiry, CORS lockdown, and release hardening before store launch.

---

## 2. Threat model (Palm TV)

| Asset | Threat | Impact |
|-------|--------|--------|
| User accounts / tokens | Stolen device, reverse-engineered APK, leaked token | Account takeover, favorites/history abuse |
| Premium stream URLs | Token stolen or URL scraped without auth | Content piracy / unpaid access |
| Admin panel (`/admin`) | Weak admin password, shared `users` table | Full catalog / user / ads control |
| MySQL on cPanel | Credentials in source or zip backups | Full data breach |
| FCM / Firebase | Service account JSON exposed | Push spam / account misuse |
| AdMob config | Tampered ads endpoint | Ad fraud / wrong units |

**Trust boundaries**

```
┌──────────────────────┐     HTTPS + Bearer      ┌─────────────────────────┐
│  Flutter (untrusted) │ ──────────────────────► │  Laravel API (trusted)  │
│  Can be reverse-eng. │                         │  Must enforce all rules │
└──────────────────────┘                         └───────────┬─────────────┘
                                                             │
                                                             ▼
                                                   MySQL · storage · FCM
```

Rule of thumb for Palm TV: **never trust the client** for premium gating, role checks, or input safety. The Flutter app improves UX; Laravel is the security boundary.

---

## 3. Authentication & authorization

### 3.1 What the topic asks for

| Practice | Intent |
|----------|--------|
| OAuth2 or JWT | Strong, standard token auth |
| Secure session management | Revocable sessions, expiry |
| Role-based access control (RBAC) | Separate admin vs subscriber vs free user |

### 3.2 What Palm TV uses today

| Layer | Mechanism | Evidence |
|-------|-----------|----------|
| Mobile API | **Laravel Sanctum** opaque personal access tokens (not JWT, not OAuth) | `AuthController` → `createToken('mobile-app')` |
| Token transport | `Authorization: Bearer <token>` via Dio interceptor | `api_client.dart` |
| Token storage | `FlutterSecureStorage` (Keystore / Keychain) | `storage_service.dart` |
| Logout | Deletes **current** access token | `AuthController::logout` |
| Password reset | OTP flow; on success deletes **all** user tokens | `AuthController::resetPassword` |
| Admin | Filament session login at `/admin` | `AdminPanelProvider` |
| Premium | Response sanitization (`video_url` / streams nulled for non-premium) | `MediaApiController` |
| Subscription middleware | `CheckSubscription` exists but is **not** applied on routes | `routes/api.php` |

Sanctum is appropriate for a first-party mobile app. You do **not** need OAuth2 or JWT unless you add third-party login (Google/Apple) or multi-service token sharing. Opaque Sanctum tokens hashed in DB are revocable and fit this stack.

### 3.3 Gaps & recommendations

| Priority | Gap | Action |
|----------|-----|--------|
| **P0** | Tokens never expire (`config/sanctum.php` → `'expiration' => null`) | Set expiry (e.g. 30–90 days); force re-login; optionally prune stale tokens |
| **P0** | No Flutter 401 handler | On `401`, clear secure storage and navigate to login (except auth screens) |
| **P1** | Spatie Permission + Filament Shield installed but unused; `User` has no `HasRoles` | Wire roles: `admin`, `user`; gate Filament with `canAccessPanel`; keep mobile users out of `/admin` |
| **P1** | No token abilities/scopes | Use Sanctum abilities if you add device limits or limited tokens |
| **P2** | Optional OAuth (Google/Apple) | Add later via Socialite + Sanctum; keep current email/password as baseline |

**Recommended auth flow (target)**

```
Register/Login → Sanctum token (TTL set) → FlutterSecureStorage
     │
     ├─ Authenticated APIs: favorites, history, FCM, events
     ├─ Public APIs: home, search, banners (optional Bearer unlocks premium URLs)
     └─ 401 / expiry → clear storage → Login
```

---

## 4. Secure token & sensitive data storage (Flutter)

### 4.1 Current state

| Data | Storage | Assessment |
|------|---------|------------|
| Auth token, name, email, user id | `FlutterSecureStorage` via `StorageService` | **Good** — not SharedPreferences |
| Ads config JSON | `SharedPreferences` | OK (non-secret ad unit IDs) |
| Download metadata | `SharedPreferences` keyed per user | OK for paths/metadata |
| Offline video files | Device filesystem | Not encrypted at rest |
| Passwords | Never stored on device | Correct |

Primary files:

- `streaming_app/lib/core/services/storage_service.dart`
- `streaming_app/lib/core/services/ads_service.dart`
- `streaming_app/lib/core/services/download_service.dart`

### 4.2 Recommendations

1. Keep auth secrets **only** in `FlutterSecureStorage`.
2. Configure platform options explicitly (Android `encryptedSharedPreferences`, iOS Keychain accessibility) instead of relying on bare defaults.
3. Do not log tokens or passwords (debug logging in `api_client.dart` should stay behind `kDebugMode` and never print bodies with credentials).
4. If offline downloads become a piracy risk, document that device storage is not DRM; premium gating still depends on server-issued URLs.

---

## 5. Secure communication (HTTPS / TLS)

### 5.1 Current state

| Item | Status |
|------|--------|
| API base URL | Production HTTPS (`admin.spynigerianews.com/api/`) in `api_endpoints.dart` |
| Main client | Dio with connect/receive timeouts (15s) |
| Certificate pinning | **Not implemented** |
| Cleartext HTTP | Main API is HTTPS; some image URL helpers rewrite `http://` → `https://` |

Architecture intent (“HTTPS JSON (Sanctum)”) matches the main API path.

### 5.2 Recommendations

1. **Keep** HTTPS-only API endpoints; never ship a debug HTTP override in release builds.
2. Certificate pinning is optional for MVP; if you add it later, pin the production cert/SPKI and plan rotation carefully (broken pins brick the app).
3. Serve media mirrors over HTTPS wherever possible so the player does not fall back to cleartext streams.
4. On Android, add a network security config that disallows cleartext for your API host if you ever introduce non-HTTPS debug URLs.

---

## 6. Input validation & injection defense

### 6.1 Flutter (client-side)

Client validation is **UX + first filter**, not the security boundary.

| Screen | Current validation | Gap |
|--------|--------------------|-----|
| Login | Non-empty email/password | No email format check |
| Register | Non-empty + password match | No min length / email format |
| Forgot password | Email regex | Adequate |
| Reset password | Required, min 8, confirm match | Adequate |
| OTP | Digit filtering | Adequate |

**Recommendation:** Align login/register validators with reset-password rules (email format, password min length 8+). Still rely on Laravel validation as the real gate.

### 6.2 Laravel (server-side)

| Area | Status |
|------|--------|
| Auth endpoints | `$request->validate(...)` — email, password min 8, OTP size 6 |
| Register | Missing `confirmed` / `password_confirmation` (client may send it; server ignores) |
| Favorites / watch history | Manual `video_id` checks — weak vs `exists:videos,id` Form Requests |
| Playback events | Allowlisted `event_type`, batch cap 50 | Good |
| Search | Eloquent / bound `whereRaw` for FULLTEXT | Good SQLi posture |
| Premium sanitize | Nulls playable URLs for non-premium | Good |

### 6.3 Prepared statements / ORM

- Main app uses **Eloquent** (parameter binding) — correct defense against SQL injection.
- Search LIKE / FULLTEXT paths use bindings, not string-concatenated SQL.
- **Critical exception:** `public/api/ads-config.php` uses a standalone PDO connection with hardcoded credentials (see §10).

### 6.4 XSS

- Mobile JSON API responses are not rendered as HTML in Flutter widgets the same way a browser would — XSS risk is mainly **Filament admin** and any future web clients.
- Always escape/encode if you ever render user-generated HTML; prefer Blade/Filament defaults and avoid `{!! !!}` for untrusted content.
- Never return raw exception messages or SQL errors to clients (ads-config currently can).

---

## 7. Cookies & session security (admin / Laravel)

Mobile Palm TV uses Bearer tokens, not cookies. Cookie settings matter for **Filament admin** and any session-based web use.

| Flag | Current (typical) | Target for production |
|------|-------------------|------------------------|
| `http_only` | Default `true` | Keep `true` |
| `same_site` | Default `lax` | Keep `lax` (or `strict` if no cross-site needs) |
| `secure` | `SESSION_SECURE_COOKIE` often unset in examples | **Force `true`** on HTTPS cPanel |
| Session encrypt | Default often `false` | Prefer `true` if storing sensitive session data |
| CSRF | Filament panel protected; **all `api/*` CSRF-exempt** | Correct for token API; do not cookie-auth SPA against those routes |

Also ensure `EncryptCookies` remains on the Filament middleware stack (already present in `AdminPanelProvider`).

---

## 8. Encrypt sensitive data at rest (backend)

| Data | Handling today | Notes |
|------|----------------|-------|
| Passwords | `Hash::make` / `'hashed'` cast, bcrypt rounds 12 | Correct — never reversible encryption for passwords |
| OTP codes | Hashed in `password_reset_tokens` | Correct |
| Emails / FCM tokens | Plaintext in DB | Normal for operational use |
| Stream URLs | Plaintext; returned as absolute HTTPS when relative | Consider signed/expiring URLs later for premium |
| Payment / PII | No field-level encryption observed | Add if you store cards/IDs (prefer payment provider tokens) |

**APP_KEY** must stay secret (Laravel encryption, cookies). Never commit `.env` or include it in cPanel zip deploys.

---

## 9. Rate limiting, logging & monitoring

### 9.1 Rate limiting (already strong)

| Route group | Limit | File |
|-------------|-------|------|
| Public `v1/*` | 60/min | `routes/api.php` |
| Register | 5/min | same |
| Login | 10/min | same |
| Forgot / reset password | 5/min | same |
| Verify OTP | 10/min | same |
| Events (auth) | 120/min | same |
| Forgot-password per email | 1 / 60s (`RateLimiter`) | `AuthController` |
| OTP attempts | Max 5 / 15 min window | `AuthController` |

**Keep these.** Optional next step: progressive lockout or CAPTCHA after repeated login failures beyond throttle.

### 9.2 Logging & error handling

| Practice | Current | Target |
|----------|---------|--------|
| API exceptions as JSON | Yes (`bootstrap/app.php`) | Keep |
| Mail failures reported | `report($e)` + `\Log::error` | Keep |
| `MAIL_DEBUG` returns SMTP detail to client | Dangerous if left on | Local only |
| `APP_DEBUG` can expose `debug_otp` | Dangerous if left on | **`APP_DEBUG=false` in prod** |
| ads-config PDO `error_detail` to client | Critical leak path | Generic error only |
| Security event monitoring | Basic Monolog | Log auth failures, rate-limit hits, admin logins; alert on spikes |

**Rule:** Users see generic messages (“Invalid credentials”, “Too many attempts”). Operators see details in logs only.

---

## 10. Critical finding: standalone `ads-config.php`

**File:** `streaming-backend/public/api/ads-config.php`

This script sits **outside** Laravel and currently:

- Hardcodes MySQL username/password in web-reachable source
- Sets `Access-Control-Allow-Origin: *`
- Can return PDO `error_detail` to callers

This is the highest-severity issue in the project. It bypasses Sanctum, env-based config, and Laravel’s error handling.

### Remediation (ordered)

1. **Rotate the database password immediately** on cPanel (assume it is compromised if this file was ever shared or zipped).
2. Move ads config into a Laravel route/controller (e.g. `GET /api/v1/ads-config`) using `.env` DB credentials.
3. Delete or empty the standalone public script; stop referencing it from Flutter/Gradle.
4. Restrict CORS to known origins (or omit CORS for mobile-only clients that do not need browser CORS).
5. Return generic errors; log exceptions server-side.
6. Audit deploy zips and backups for copies of the old file.

---

## 11. Code obfuscation & release hardening (Flutter)

### 11.1 Current state

| Control | Status |
|---------|--------|
| Dart `--obfuscate --split-debug-info` | Not configured in release workflow |
| Android R8 / ProGuard minify | Not enabled |
| Release signing | Uses **debug** `signingConfig` in `build.gradle.kts` |
| Application ID | Still `com.example.palm_tv` pattern |

### 11.2 Target release commands

```bash
# Android
flutter build apk --release --obfuscate --split-debug-info=build/debug-info
# or App Bundle for Play Store
flutter build appbundle --release --obfuscate --split-debug-info=build/debug-info
```

Also:

1. Create a production keystore; never ship debug-signed “release” builds.
2. Enable `minifyEnabled` + ProGuard/R8 for the Android release build type.
3. Rename `applicationId` / package before store listing; update Firebase/AdMob apps to match.
4. Store `split-debug-info` symbols privately for crash symbolication (do not ship them in the APK).

Obfuscation slows reverse engineering; it does **not** replace server-side auth or premium URL protection.

---

## 12. Dependency hygiene (both sides)

| Side | How | Cadence |
|------|-----|---------|
| Flutter | `flutter pub outdated` → upgrade carefully; watch `dio`, `flutter_secure_storage`, Firebase, AdMob | Monthly / before each store release |
| PHP | `composer outdated` → Laravel, Sanctum, Filament, Spatie | Monthly / before each deploy |
| OS / cPanel | PHP version, MySQL, TLS certs | Align with Laravel version requirements |
| Secrets | Rotate DB, `APP_KEY` only with migration plan, Firebase keys if leaked | On incident + periodic audit |

Do not leave unused high-privilege packages half-installed: either **wire** Spatie + Shield properly or remove them to reduce attack surface and confusion.

---

## 13. Scorecard — practice vs Palm TV today

| Practice | Side | Status | Notes |
|----------|------|--------|-------|
| Strong auth (OAuth/JWT/tokens) | Both | **Partial** | Sanctum Bearer is correct for this app; not JWT/OAuth |
| Secure token storage | Flutter | **Good** | `FlutterSecureStorage` |
| Client input validation | Flutter | **Partial** | Reset/OTP strong; login/register weak |
| HTTPS for APIs | Flutter | **Good** | Production HTTPS base URL |
| Avoid / encrypt sensitive on-device data | Flutter | **Good** | No passwords on disk; downloads not encrypted |
| Code obfuscation | Flutter | **Missing** | No obfuscate / minify; debug signing |
| Server validation & sanitization | PHP | **Good** | Auth strong; some media endpoints need Form Requests |
| AuthZ / RBAC | PHP | **Weak** | Packages unused; premium via sanitize only |
| Prepared statements / ORM | PHP | **Good** | Eloquent; ads-config is the outlier |
| Secure cookies | PHP | **Partial** | Defaults OK; force `SESSION_SECURE_COOKIE=true` |
| Encrypt sensitive DB fields | PHP | **Partial** | Passwords/OTP hashed; no field encryption for PII |
| Rate limiting | PHP | **Good** | Auth + public + events |
| Logging & monitoring | PHP | **Partial** | Logs exist; avoid client-facing debug leaks |
| Dependencies updated | Both | **Process** | Needs a recurring checklist |
| Safe error handling | Both | **Partial** | Main API OK; ads-config + MAIL_DEBUG/APP_DEBUG footguns |

---

## 14. Remediation backlog

### P0 — do before next production push

- [ ] Rotate DB password; remove hardcoded credentials from `public/api/ads-config.php` *(deferred — ads left alone for now)*
- [ ] Replace ads endpoint with Laravel route; update Flutter/Gradle consumers *(deferred)*
- [x] Set `APP_DEBUG=false`, disable `MAIL_DEBUG` on cPanel *(documented in `CPANEL_SECURITY_SYNC.md`; enforce in prod `.env`)*
- [x] Set `SESSION_SECURE_COOKIE=true` *(config + sync guide)*
- [x] Restrict CORS (no `*` for API) — `config/cors.php`
- [x] Ensure Firebase service account JSON patterns in `.gitignore`
- [ ] Audit zip/sql backups for secrets before sharing

### P1 — harden auth & release

- [x] Set Sanctum `expiration` (60 days)
- [x] Flutter Dio: clear session on 401
- [x] Android minify/R8 + optional `key.properties` release signing
- [x] Admin gate: `is_admin` + `ADMIN_EMAILS` + Filament `canAccessPanel`
- [x] Register: `password` + `confirmed` + `Password::min(8)`
- [x] Favorites/history: `exists:videos,id` validation
- [x] Align Flutter login/register validators with server rules
- [x] Secure storage Android encrypted prefs / iOS Keychain options

### P2 — deepen defenses

- [ ] Apply or retire `CheckSubscription` middleware deliberately
- [ ] Signed / expiring play URLs for premium streams
- [ ] Security logging dashboard (failed logins, 429 spikes, admin access)
- [ ] Optional certificate pinning after release pipeline is stable
- [ ] Automated tests for auth throttle, premium sanitize, OTP limits
- [ ] Ads-config Laravel migration (see deferred P0)

---

## 15. Production security checklist (cPanel)

Copy into deploy runbooks:

```
[ ] APP_ENV=production
[ ] APP_DEBUG=false
[ ] MAIL_DEBUG unset/false
[ ] SESSION_SECURE_COOKIE=true
[ ] HTTPS certificate valid for admin.spynigerianews.com
[ ] Sanctum token expiration configured
[ ] No public PHP scripts with DB passwords
[ ] Firebase JSON not under public/
[ ] .env not in deploy zip
[ ] Rate limiters active (verify with burst login test)
[ ] Premium video detail returns null URLs without valid premium token
[ ] Filament admin restricted to admin role only
[ ] Flutter release: store keystore + obfuscate + correct applicationId
```

---

## 16. Evidence map (quick index)

| Concern | Primary paths |
|---------|----------------|
| Flutter auth | `streaming_app/lib/core/services/auth_service.dart`, `.../providers/auth_provider.dart` |
| Token storage | `streaming_app/lib/core/services/storage_service.dart` |
| HTTP client | `streaming_app/lib/core/network/api_client.dart`, `.../constants/api_endpoints.dart` |
| Packages | `streaming_app/pubspec.yaml` |
| Android release | `streaming_app/android/app/build.gradle.kts` |
| API routes / throttles | `streaming-backend/routes/api.php` |
| Auth API | `streaming-backend/app/Http/Controllers/API/AuthController.php` |
| Media / premium sanitize | `streaming-backend/app/Http/Controllers/API/MediaApiController.php` |
| Sanctum / session | `streaming-backend/config/sanctum.php`, `config/session.php` |
| Bootstrap / CSRF / API JSON | `streaming-backend/bootstrap/app.php` |
| Unused subscription middleware | `streaming-backend/app/Http/Middleware/CheckSubscription.php` |
| Admin panel | `streaming-backend/app/Providers/Filament/AdminPanelProvider.php` |
| Critical public script | `streaming-backend/public/api/ads-config.php` |

---

## 17. Tools & code patterns (when you implement)

You asked whether specific tools/examples help — yes. Prefer these for **this** stack:

| Goal | Tool / pattern |
|------|----------------|
| Mobile token storage | `flutter_secure_storage` (already in use) |
| Mobile HTTP | Dio interceptors for Bearer + 401 logout |
| API auth | Laravel Sanctum (keep; add expiry) |
| Validation | Laravel Form Requests + Flutter `Form` validators |
| SQLi defense | Eloquent only; delete raw credential scripts |
| RBAC | `spatie/laravel-permission` + Filament Shield (already in `composer.json` — wire them) |
| Rate limits | Laravel `throttle` middleware + `RateLimiter` (already used) |
| Release hardening | `flutter build … --obfuscate`, Android minify, Play App Signing |
| Dependency audit | `composer audit` / `flutter pub outdated` |
| Secrets | cPanel env vars only; never commit `.env` or service accounts |

Concrete implementation snippets for 401 handling, Sanctum expiry, ads-config Laravel route, and ProGuard can be added in a follow-up when you pick items from the backlog.

---

## 18. Verdict

Palm TV’s security story is **not starting from zero**. Sanctum + secure storage + HTTPS + throttles + OTP + premium URL scrubbing are the right bones for a Netflix-style control plane on a budget.

What blocks a trustworthy production release is mostly **operational and release hygiene**: leaked DB credentials in a public script, open CORS, immortal tokens, unused RBAC, and an unobfuscated debug-signed APK. Close the P0 list first; then harden auth expiry, roles, and store builds.

**Next step (recommended):** implement the P0 backlog (ads-config migration + credential rotation + prod env flags), then P1 Sanctum expiry + Flutter 401 logout + release signing/obfuscation.
