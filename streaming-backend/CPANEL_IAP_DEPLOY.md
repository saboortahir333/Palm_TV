# cPanel — Google Play Subscription (IAP) Production Deploy

**Production API:** `https://admin.spynigerianews.com`  
**RTDN webhook (Pub/Sub push):** `https://admin.spynigerianews.com/api/v1/iap/rtdn`

> **Important:** Do **NOT** use `https://spynigerianews.com` for the webhook.  
> That is the marketing site. The Laravel API lives on `admin.spynigerianews.com`.

---

## Before you start

1. Backup Laravel folder + MySQL database in cPanel.
2. Have `google-service-account.json` ready locally (`storage/app/private/`).

---

## Step 1 — Upload PHP files

Upload these from local `streaming-backend/` to the same paths on the server:

```
app/Services/Billing/GooglePlayBillingService.php
app/Services/Billing/VerifiedSubscription.php
app/Http/Controllers/API/IapController.php
app/Models/User.php
app/Models/Subscription.php
app/Models/Payment.php
config/iap.php
routes/api.php
database/seeders/SubscriptionPlanSeeder.php
database/migrations/2026_06_24_075713_create_subscriptions_table.php
database/migrations/2026_07_07_041855_add_subscription_fields_to_users_table.php
database/migrations/2026_08_26_120000_extend_subscriptions_for_iap.php
database/migrations/2026_08_28_120000_add_play_acknowledgment_fields_to_users_table.php
database/migrations/2026_08_28_130000_ensure_google_purchase_token_unique_on_users_table.php
```

**Do not overwrite:** `.env`, `storage/` (except private JSON below), `vendor/`.

---

## Step 2 — Upload service account JSON

Path on server:

```
storage/app/private/google-service-account.json
```

Permissions: **600** or **640** (never public).

---

## Step 3 — Edit `.env` on server

Add or update:

```env
IAP_PACKAGE_NAME=com.spynigerianews.palmtv
GOOGLE_SERVICE_ACCOUNT_PATH=storage/app/private/google-service-account.json
IAP_RTDN_WEBHOOK_URL=https://admin.spynigerianews.com/api/v1/iap/rtdn
```

Remove `IAP_SANDBOX` if it exists.

---

## Step 4 — Run migrations (cPanel Terminal)

```bash
cd ~/admin.spynigerianews.com
# use YOUR actual Laravel root path

php artisan migrate --force
php artisan db:seed --class=SubscriptionPlanSeeder --force
php artisan config:clear
php artisan cache:clear
```

---

## Step 5 — Verify endpoints

**Plans (browser):**

```
https://admin.spynigerianews.com/api/v1/iap/plans
```

Expect JSON with 3 plans: Basic, Standard, Premium.

**RTDN webhook (Terminal):**

```bash
curl -X POST https://admin.spynigerianews.com/api/v1/iap/rtdn \
  -H "Content-Type: application/json" \
  -d '{"message":{"data":""}}'
```

Expect: `{"ok":true}`

---

## Step 6 — Fix Google Cloud Pub/Sub push URL

In **Google Cloud → Pub/Sub → Subscriptions → palm-tv-laravel-webhook**:

| Field | Correct value |
|-------|----------------|
| Delivery type | Push |
| Endpoint URL | `https://admin.spynigerianews.com/api/v1/iap/rtdn` |

**Topic permissions:** Only this principal should be Pub/Sub Publisher:

```
google-play-developer-notifications@system.gserviceaccount.com
```

Remove `allAuthenticatedUsers` from the topic.

---

## Step 7 — Test a real purchase

1. Upload app to Play Console internal/closed testing.
2. Install on a **physical Android device** (not emulator).
3. Sign in → Profile → Subscription → Subscribe.
4. After payment, app shows **Subscription active**.
5. Check database: user row should have `subscription_tier`, `subscription_expires_at`, `google_purchase_token`.

---

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| `503 Google Play verification is not configured` | JSON missing or wrong `GOOGLE_SERVICE_ACCOUNT_PATH` |
| `422 Purchase could not be verified` | Service account not linked in Play Console API access |
| Plans empty | Run `SubscriptionPlanSeeder` |
| RTDN 404 | Upload `routes/api.php`, run `config:clear` |
| Pub/Sub retries failing | Endpoint must be `admin.spynigerianews.com`, return HTTP 200 |
| Token already linked | Same Google purchase on two Palm TV accounts (by design) |

---

## What the code does (already implemented)

| Step | Endpoint | Action |
|------|----------|--------|
| User subscribes | `POST /api/v1/iap/verify` | Verify token → acknowledge with Google → grant tier |
| User restores | `POST /api/v1/iap/restore` | Same as verify |
| Renewal/cancel | `POST /api/v1/iap/rtdn` | Pub/Sub → re-query Google → sync expiry/status |
| Check access | `GET /api/v1/iap/status` | Returns tier, expiry, ad-free, max quality |

Flutter app calls `admin.spynigerianews.com` automatically (`api_endpoints.dart`).
