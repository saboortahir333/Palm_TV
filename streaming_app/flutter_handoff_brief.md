# Flutter App — Full Context Handoff Brief
> Copy and paste this entire document as your first message to the Flutter AI.

---

## 1. Project Overview

We are building a **Netflix-style video streaming mobile app** called **Palm TV** in Flutter.  
The app has a working **Laravel 13 backend** already deployed and live at:

```
https://admin.spynigerianews.com
```

The backend is **100% ready** and serves JSON data to the mobile app. Your job is to connect the Flutter app screens to these real APIs and make the app fully functional.

---

## 2. Backend Status — What is DONE ✅

The following is fully built, deployed, and working on the live server:

### Database Tables (all migrated)
- `users` — register/login with Sanctum token auth
- `videos` — movies/content with thumbnail, description, is_premium, is_featured, is_active
- `streams` — multiple stream URLs per video (m3u8/mp4), ordered by priority for failover
- `live_channels` — live TV channels with stream_url, logo, is_active
- `categories` — content categories (movies, series, music, etc.)
- `banners` — homepage banner carousel images
- `series` — TV series (REMOVED from app, kept in DB as inactive)
- `episodes` — belongs to series (REMOVED from app)
- `favorites` — user-specific favorites (video_id or live_channel_id)
- `watch_history` — user-specific, tracks position_seconds per video
- `subscriptions` — subscription plans (name, price, duration_days)
- `payments` — payment records
- `roles` / `permissions` — Spatie Laravel Permission (admin roles in Filament)

### Admin Panel
- Full Filament admin dashboard at `https://admin.spynigerianews.com/admin`
- Admins can add Videos, Live Channels, Series, Episodes, Banners, Categories, Users
- Filament Shield (roles & permissions) is installed

### Authentication
- Laravel Sanctum token-based auth
- Register: `POST /api/v1/auth/register`
- Login: `POST /api/v1/auth/login`
- Logout: `POST /api/v1/auth/logout` (requires Bearer token)

---

## 3. All Live API Endpoints

**Base URL:** `https://admin.spynigerianews.com/api/`

### Public Endpoints (no auth needed)
| Method | Endpoint | Returns |
|--------|----------|---------|
| GET | `v1/media/home` | featured_videos, categories (with videos), live_channels |
| GET | `v1/banners` | active banner carousel items |
| GET | `v1/live-channels` | all active live TV channels |
| GET | `v1/categories/{slug}` | videos in a category by name slug |
| GET | `v1/media/video/{id}` | single video with all stream URLs |
| GET | `v1/search?q={query}` | search videos by title |

### Authenticated Endpoints (Bearer token required)
| Method | Endpoint | Returns |
|--------|----------|---------|
| GET | `v1/user` | logged-in user info |
| GET | `v1/favorites` | user's saved favorites |
| POST | `v1/favorites` | toggle favorite (body: `video_id` or `live_channel_id`) |
| GET | `v1/watch-history` | user's watch history list |
| POST | `v1/watch-history` | save position (body: `video_id`, `position_seconds`) |

### Auth Endpoints
| Method | Endpoint | Body |
|--------|----------|------|
| POST | `v1/auth/register` | `name`, `email`, `password`, `password_confirmation` |
| POST | `v1/auth/login` | `email`, `password` |
| POST | `v1/auth/logout` | Bearer token header |

---

## 4. JSON Response Shape

All endpoints return:
```json
{
  "success": true,
  "data": { ... }
}
```

### Home Feed (`v1/media/home`) returns:
```json
{
  "success": true,
  "data": {
    "featured_videos": [ { "id": 1, "title": "...", "thumbnail": "storage/thumbnails/x.jpg", "is_premium": false, "streams": [ { "url": "https://...", "type": "m3u8", "priority": 1 } ] } ],
    "categories": [ { "id": 1, "name": "Movies", "videos": [ { ... } ] } ],
    "live_channels": [ { "id": 1, "name": "CNN", "stream_url": "https://...", "logo": "...", "is_active": true } ]
  }
}
```

### Image URLs
Images are stored as relative paths like `thumbnails/file.jpg`.  
To build the full URL: `https://admin.spynigerianews.com/storage/thumbnails/file.jpg`  
The Flutter app already has a helper for this in `lib/core/constants/api_endpoints.dart`:
```dart
ApiEndpoints.buildImageUrl(video.thumbnail) // returns full URL
```

---

## 5. Flutter App Current State

**Project path:** `d:\client-project-Flutter\client-project\streaming_app`

### Packages already installed (`pubspec.yaml`)
```yaml
dio: ^5.7.0                        # HTTP client for API calls
flutter_riverpod: ^2.5.2           # State management
better_player_enhanced: ^1.0.2     # Video player (HLS/M3U8, PiP, quality selection)
flutter_secure_storage: ^9.2.2     # Secure token storage
cupertino_icons: ^1.0.8
```

### Folder Structure (`lib/`)
```
lib/
├── core/
│   ├── constants/
│   │   └── api_endpoints.dart     ✅ DONE — has all endpoint URLs and buildImageUrl()
│   └── network/                   🔲 EMPTY — needs Dio client setup
├── features/
│   ├── home/                      ✅ DONE — HomeScreen + API connection
│   ├── live_tv/                   🔲 EMPTY — needs LiveTV screen
│   ├── movies/                    🔲 EMPTY — needs Clips screen (renamed from Movies)
│   ├── navigation/                ✅ DONE — Bottom Nav shell (5 tabs)
│   ├── player/                    🔲 EMPTY — needs VideoPlayer screen
│   ├── profile/                   🔲 EMPTY — needs Profile/Auth screen
│   ├── search/                    🔲 EMPTY — needs Search screen
│   └── shared/                    ✅ DONE — shared widgets
├── models/                        🔲 EMPTY — needs Dart model classes
└── main.dart                      ✅ EXISTS (basic)
```

---

## 6. What Needs to Be Built (Priority Order)

Build in this exact order — get data flowing before adding polish:

### Priority 1 — Foundation (do this first)
1. **Dart Models** (`lib/models/`) — create `video.dart`, `live_channel.dart`, `category.dart`, `banner.dart`, `episode.dart`, `series.dart`, `user.dart` with `fromJson()` factory methods
2. **Dio API Client** (`lib/core/network/api_client.dart`) — singleton Dio instance with base URL, interceptors for adding Bearer token from secure storage to every request
3. **API Services** — one service class per feature area (e.g. `MediaService`, `AuthService`) using the Dio client

### Priority 2 — Core Screens
4. **Bottom Navigation Shell** (`features/navigation/`) — 5 tabs: Home, Live TV, Clips, Search, Profile
5. **Home Screen** (`features/home/`) — calls `v1/media/home`, shows:
   - Banner carousel at top (auto-scrolling, from `/v1/banners`)
   - "Featured" horizontal scroll row
   - Category rows (Netflix-style horizontal scroll per category)
   - "Live Now" section
6. **Video Player Screen** (`features/player/`) — using `better_player_enhanced`:
   - Plays the first stream URL by priority
   - Falls back to next stream if first fails
   - Saves watch position to `POST /v1/watch-history` on pause/exit
   - Shows "Resume from X:XX?" if history exists for this video
7. **Live TV Screen** (`features/live_tv/`) — grid of channels, tap to play stream_url

### Priority 3 — More Screens
8. **Clips Screen** — calls `v1/categories/clips`, shows grid of clips
10. **Search Screen** — calls `v1/search?q=` with debounced input
11. **Profile / Auth Screen** — Login/Register form, show user info if logged in

### Priority 4 — Premium Features
12. **Favorites** — heart icon on content, toggles `POST /v1/favorites` (requires login)
13. **Watch History** — "Continue Watching" row on Home screen using `GET /v1/watch-history`

---

## 7. Design Style

The app should look and feel **exactly like Netflix**:
- **Dark theme** throughout (`#0a0a0a` background, not pure black)
- **Red accent** color (`#E50914` — Netflix red) for buttons, active states, progress bars
- **White** for primary text, `#808080` grey for secondary text
- **Horizontal scroll rows** with poster-style cards (portrait aspect ratio for movies/series)
- **Banner carousel** taking up ~40% of the top of the home screen with gradient overlay and text on top
- Smooth animations and transitions between screens
- No login wall — guest users can browse everything, only favorites/history prompt login

---

## 8. Key Technical Notes

1. **Stream Failover**: Videos have multiple stream URLs in the `streams` array, ordered by `priority`. Always try priority 1 first, catch errors, and fall back to priority 2, etc.
2. **Token Storage**: After login, store the `token` from the response in `flutter_secure_storage`. The Dio interceptor should read this and add it as `Authorization: Bearer {token}` to every request automatically.
3. **Guest Mode**: All public API endpoints work without any token. Do NOT show a login screen on app launch — users can browse freely.
4. **Image URLs**: Always use `ApiEndpoints.buildImageUrl(path)` to convert relative paths to full URLs. Never hardcode the domain in individual widgets.
5. **State Management**: Use **Riverpod** (`flutter_riverpod`) for all state. Use `AsyncNotifierProvider` or `FutureProvider` for API data. Do NOT use setState for anything that involves API calls.
