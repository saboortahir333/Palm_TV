# Palm TV

**A full-stack video streaming platform** — Netflix-style on-demand content, Live TV, offline downloads, subscriptions, and a content-management admin panel.

Palm TV is built as two connected systems:

| Part | Folder | Role |
|------|--------|------|
| **Mobile app** | `streaming_app/` | Flutter client users install and watch on |
| **Backend + Admin** | `streaming-backend/` | Laravel API + Filament CMS that powers the app |

If you are new to this project, start with [How the system works](#how-the-system-works), then skim [Repository structure](#repository-structure).

---

## Table of contents

1. [What is Palm TV?](#what-is-palm-tv)
2. [Key features](#key-features)
3. [How the system works](#how-the-system-works)
4. [Architecture](#architecture)
5. [Repository structure](#repository-structure)
6. [Tech stack](#tech-stack)
7. [API overview](#api-overview)
8. [Getting started](#getting-started)
9. [Admin panel](#admin-panel)
10. [Security & design principles](#security--design-principles)
11. [Further documentation](#further-documentation)

---

## What is Palm TV?

Palm TV is a **digital media streaming product** similar in user experience to Netflix or YouTube TV, but implemented as a custom end-to-end system.

Users can:

- Browse movies, series, clips, and categories on a Home feed
- Watch **on-demand (VOD)** videos with adaptive HLS quality
- Watch **Live TV** channels (HLS streams or official YouTube Live embeds)
- Search content, save favorites, and resume from watch history
- Download videos for **offline** viewing
- Register / log in with email OTP verification
- Receive push notifications (e.g. live events, subscription reminders)

Operators (admins) manage all of the above through a web **Filament admin panel**: upload/link videos, configure live channels, banners, categories, users, subscriptions, and ads.

---

## Key features

### Mobile application (`streaming_app`)

- **Home feed** with banners, category rows, and a Live TV row  
- **Clips**, **Search**, **Downloads**, and **Profile** tabs  
- **Auth**: register, login, email OTP verification, forgot/reset password  
- **Player**: `media_kit` for HLS/MP4 with quality selection; YouTube Live via official in-app embed  
- **Offline downloads** with local HLS packaging  
- **Favorites** and **watch history** synced to the account  
- **Push notifications** via Firebase Cloud Messaging  
- **AdMob** banner/config driven by the backend  

### Backend & CMS (`streaming-backend`)

- Versioned REST API under `/api/v1/*`  
- **Laravel Sanctum** token authentication  
- **Filament** admin for content and users  
- Live TV catalog, EPG (now/next), stream health checks, multi-mirror failover  
- Subscriptions / premium content gating  
- Playback event recording and scheduled notification jobs  
- Role-based admin access (Filament Shield / Spatie Permission)  

---

## How the system works

Palm TV separates **control** (who can watch what) from **media delivery** (the actual video bytes).

```text
  ┌──────────────────────────────┐
  │  Flutter app (Palm TV)       │
  │  Browse → Tap → Play         │
  └──────────────┬───────────────┘
                 │ HTTPS JSON (API)
                 ▼
  ┌──────────────────────────────┐
  │  Laravel API (control plane) │
  │  Auth · Catalog · Live ·     │
  │  History · Premium rules     │
  │  Returns playable URLs only  │
  └──────────────┬───────────────┘
                 │ URLs (not heavy video through PHP)
                 ▼
  ┌──────────────────────────────┐
  │  Media sources (data plane)  │
  │  HLS .m3u8 · MP4 · YouTube   │
  │  Live · local offline files  │
  └──────────────────────────────┘
```

### Typical user journey

1. User opens the app → splash → Home feed loads from `GET /api/v1/media/home` and Live TV from `GET /api/v1/live/home`.
2. User taps a video → details from `GET /api/v1/media/video/{id}` (streams, related titles).
3. Player opens the **best available URL** (HLS preferred; mirrors for failover).
4. For Live TV: HLS plays in `media_kit`, or YouTube Live opens in the official embed player.
5. Progress is saved to watch history; downloads can be registered for offline use.
6. Admins change catalog/channels in Filament → the next API response reflects the update.

---

## Architecture

```mermaid
flowchart TB
  subgraph Client["Flutter client — streaming_app"]
    UI[Home / Clips / Search / Downloads / Profile]
    Player[media_kit + YouTube Live embed]
    State[Riverpod + Dio + Secure Storage]
    UI --> State
    State --> Player
  end

  subgraph Backend["Laravel — streaming-backend"]
    API["/api/v1 REST + Sanctum"]
    Admin[Filament Admin CMS]
    DB[(MySQL / SQLite)]
    Jobs[Queues · FCM · Schedulers]
    API --> DB
    Admin --> DB
    API --> Jobs
  end

  subgraph Media["External / local media"]
    HLS[HLS / MP4 mirrors]
    YT[YouTube Live]
    Offline[Device offline files]
  end

  State -->|JSON HTTPS| API
  Player --> HLS
  Player --> YT
  Player --> Offline
```

**Design idea (inspired by large streaming platforms):** the backend is the *control plane* (auth, discovery, entitlements). Video bytes stay on the *data plane* (CDN/host/YouTube/device). Laravel returns metadata and URLs; it does not stream large video through PHP when avoidable.

---

## Repository structure

```text
Palm_TV/
├── README.md                          ← you are here
├── streaming_app/                     ← Flutter mobile app (Palm TV)
│   ├── lib/
│   │   ├── main.dart
│   │   ├── core/                      ← API client, auth, constants, services
│   │   ├── features/                  ← screens by feature (home, player, auth…)
│   │   └── models/                    ← shared data models
│   ├── android/ · ios/ · web/ …
│   └── pubspec.yaml
│
├── streaming-backend/                 ← Laravel API + Filament admin
│   ├── app/
│   │   ├── Filament/                  ← Admin resources (videos, live, users…)
│   │   ├── Http/Controllers/API/      ← REST controllers
│   │   ├── Models/
│   │   ├── Services/                  ← Live health, YouTube resolver, cache…
│   │   └── Jobs/ · Mail/ · Console/
│   ├── database/migrations/
│   ├── routes/api.php                 ← Public & protected API routes
│   ├── docker-compose.yml
│   └── composer.json
│
└── *.md                               ← Architecture / Live TV / security notes
```

---

## Tech stack

| Layer | Technologies |
|-------|----------------|
| **Mobile** | Flutter, Dart, Riverpod, Dio, media_kit, flutter_inappwebview, Firebase Messaging, AdMob, flutter_secure_storage |
| **Backend** | PHP 8.3+, Laravel 13, Laravel Sanctum, Filament 3, Spatie Permission / Filament Shield |
| **Data** | MySQL (production) / SQLite (local default), Redis optional for cache/queues |
| **Realtime / push** | Firebase Cloud Messaging (FCM) |
| **Media** | HLS (`.m3u8`), progressive MP4, official YouTube Live embeds |
| **Ops** | Docker Compose (local), cPanel-oriented production notes in repo docs |

---

## API overview

Base path: `/api/v1`

### Public (rate-limited)

| Area | Examples |
|------|----------|
| **Auth** | `POST /auth/register`, `/login`, `/verify-email-otp`, `/forgot-password`, … |
| **Media** | `GET /media/home`, `/media/video/{id}`, `/media/video/{id}/related` |
| **Live TV** | `GET /live/home`, `/live/channels`, `/live/channels/{slug}`, `/live/channels/{slug}/epg` |
| **Discovery** | `GET /banners`, `/categories/{slug}`, `/search` |
| **Ads** | `GET /ads-config` |

### Authenticated (Sanctum bearer token)

| Area | Examples |
|------|----------|
| **User** | `GET /user`, `POST /auth/logout`, `POST /user/fcm-token` |
| **Library** | favorites, watch-history, downloads registry |
| **Analytics** | `POST /events` (playback events) |

Full route definitions: [`streaming-backend/routes/api.php`](streaming-backend/routes/api.php).

Production API host used by the app (configurable in code): `https://admin.spynigerianews.com/api/`.

---

## Getting started

### Prerequisites

- **Flutter** (stable) + Android Studio / Xcode as needed  
- **PHP 8.3+**, Composer  
- **MySQL** (or use SQLite for quick local backend)  
- Optional: Docker, Redis, Firebase project for push/ads  

### 1. Backend

```bash
cd streaming-backend
cp .env.example .env
composer install
php artisan key:generate
# Configure DB_* in .env, then:
php artisan migrate
php artisan serve
```

- API: `http://127.0.0.1:8000/api/v1/...`  
- Admin UI: `http://127.0.0.1:8000/admin` (create an admin user per your Filament setup / `ADMIN_EMAILS`)  

Docker alternative (if preferred):

```bash
cd streaming-backend
docker compose up -d
```

### 2. Flutter app

```bash
cd streaming_app
flutter pub get
flutter run
```

Point the app at your backend by updating the live/base URL in:

[`streaming_app/lib/core/constants/api_endpoints.dart`](streaming_app/lib/core/constants/api_endpoints.dart)

> **Secrets:** never commit `.env`, Firebase private keys, or production credentials. Only `.env.example` is tracked.

---

## Admin panel

The Filament CMS (under `streaming-backend/app/Filament/`) lets operators manage:

- Videos, episodes, streams, and categories  
- Live channels (HLS / YouTube), EPG now/next  
- Banners and home discovery content  
- Users, subscriptions, payments  
- Ad settings  

This is the **source of truth** for what the mobile app displays.

---

## Security & design principles

- Token-based API auth with **Laravel Sanctum**  
- Rate limiting on auth and write endpoints  
- Premium / subscription checks before exposing privileged playback paths  
- Control plane vs data plane: API returns URLs; video is not forced through Laravel  
- Live YouTube content uses **official embeds** (not scraped stream URLs)  
- Sensitive files are excluded via `.gitignore` (`.env`, zips, credential JSON, etc.)  

Additional notes: `PALM_TV_SECURITY_RND.md`, `CPANEL_SECURITY_SYNC.md`.

---

## Further documentation

| Document | Topic |
|----------|--------|
| [`PALM_TV_NETFLIX_ARCHITECTURE.md`](PALM_TV_NETFLIX_ARCHITECTURE.md) | Control/data plane design & Netflix-inspired blueprint |
| [`PALM_TV_LIVE_TV_RND.md`](PALM_TV_LIVE_TV_RND.md) | Live TV roadmap, HLS + YouTube, EPG, health/failover |
| [`PALM_TV_SECURITY_RND.md`](PALM_TV_SECURITY_RND.md) | Security research notes |
| [`CPANEL_PROD_SYNC.md`](CPANEL_PROD_SYNC.md) | Production / cPanel sync guidance |
| [`CPANEL_SECURITY_SYNC.md`](CPANEL_SECURITY_SYNC.md) | Production security checklist |

---

## Project status

Palm TV is an active full-stack implementation covering VOD, Live TV (HLS + YouTube Live), user accounts, offline downloads, admin CMS, and push notifications. Some production hardening and store-release steps may still be ongoing — see the Live TV and security documents above for phase details.

---

## License

Project source is provided for evaluation and development as configured by the repository owner. Third-party frameworks (Laravel, Flutter, Filament, etc.) remain under their respective open-source licenses.
