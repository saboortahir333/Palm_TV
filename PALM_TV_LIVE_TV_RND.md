# Palm TV — Live TV Integration R&D & Roadmap

> **Scope:** Flutter client (`streaming_app` / Palm TV) + Laravel/Filament backend (`streaming-backend`)  
> **Live domain / API base:** `https://admin.spynigerianews.com`  
> **Player stack:** `media_kit` + `media_kit_video` + HLS quality resolver (not `better_player`)  
> **Related docs:** `PALM_TV_NETFLIX_ARCHITECTURE.md`, `PALM_TV_SECURITY_RND.md`, `CPANEL_PROD_SYNC.md`  
> **Date:** August 2026 — *revised after client direction (Home placement + m3u8 & YouTube Live sources); see Section 4A*  
> **Status:** Phases 1–3 **verified in code + prod smoke** (API, Home Live row, live player UX, health/mirrors/failover, live-buffer fix). Phase 4 **implemented** (live favorites, category chips, manual EPG now/next, FCM deep-link, search includes live). XMLTV import deferred. *Not* Play Store–ready until Phase 5 + rights channel rights.

This document maps a production Live TV plan onto **what Palm TV already has**, **what is missing**, and **phased backend + frontend work** so live channels can play accurately in HD. It is not generic IPTV advice — claims are tied to this codebase.

---

## 1. Executive summary

Palm TV has a strong **VOD + HLS** foundation (`media_kit`, master-playlist quality pinning, offline HLS packager) and a **half-built Live TV domain**:

| Layer | Status |
|--------|--------|
| Backend `live_channels` table + `LiveChannel` model | Present |
| Filament `LiveChannelResource` CRUD | Present |
| FCM `app:notify-live-event` / topic `live_events` | Present |
| Favorites column `live_channel_id` | Schema exists; API ignores it |
| Public `/api/v1/live/*` endpoints | **Done** (Phase 1) |
| Flutter `LiveChannelModel` + `ChannelTile` | **Wired** (Phase 1+) |
| Live row on Home / navigation | **Home Live TV row** + category chips (Phase 4) |
| Live-specific player mode | **Phase 2** — `isLive` on media_kit + YouTube official player |
| Health checks, mirrors | **Done** (Phase 3) |
| Favorites `live_channel_id` | **Wired** (Phase 4) |
| EPG | **Manual now/next** (Phase 4); XMLTV deferred |

**Bottom line:** Do not start from a greenfield `Channel` model or `better_player`. Extend `LiveChannel` with a **`source_type`** (HLS vs YouTube) and wire APIs → **Home “Live TV” row** → media_kit (HLS) or the official YouTube player, then add reliability and compliance. Sources must be **licensed, owned, or officially embeddable** — never scraped YouTube URLs or public free IPTV dumps.

---

## 2. Codebase baseline (R&D findings)

### 2.1 Project structure

| Path | Role |
|------|------|
| `streaming_app/` | Flutter app **Palm TV** (`palm_tv`) |
| `streaming-backend/` | Laravel + Filament + Sanctum + Firebase |

Nav tabs today: **Home · Clips · Search · Downloads · Profile** — no Live TV tab.

### 2.2 Backend — partially built

| Piece | Status |
|-------|--------|
| `live_channels` table | Yes — `name`, `slug`, `category`, `logo_path`, `stream_url`, `description`, `is_active`, `is_featured`; later `is_premium`, `starts_at` |
| `LiveChannel` model | Yes — push on create; `starts_at` cast |
| Filament `LiveChannelResource` | Yes — admin CRUD for channels + stream URLs |
| `app:notify-live-event` | Yes — FCM when `starts_at` is within ~15 minutes |
| Favorites `live_channel_id` | Column/fillable exist; API only uses `video_id` |
| Categories `type` includes `live` | Schema comment only |
| Videos `video_type` includes `live` | Filament option; treated like VOD in media API |
| M3U import / stream health cron | **No** |
| Public live channel API | Added in Phase 1 |
| EPG / TV guide | **No** |
| Live quality variants / mirrors | **No** (single `stream_url`) |

### 2.3 Frontend — scaffolding only

| Piece | Status |
|-------|--------|
| `lib/models/live_channel_model.dart` | Defined, never used |
| `lib/features/shared/widgets/channel_tile.dart` | LIVE badge UI, never used |
| Live screen / provider / API client | Missing |
| Notification `typeLive` | Seed/UI type only; no deep-link to a channel |

### 2.4 Video player stack (reuse for live)

- **Package:** `media_kit` + `media_kit_video` + `media_kit_libs_video` (replaces older `better_player_enhanced` notes in `pubspec.yaml`).
- **Path:** `VideoPlayerScreen` → offline URI if present → else `HlsQualityResolver` (master → pinned media playlist) → `Player` / `Media(url)` with HLS-tuned props.
- **HD:** client can pin ≤1080p; ABR thrash avoided by not opening masters raw when pinning.
- **Not live-specific yet:** no live edge latency mode, DVR window, mirror failover, or auto-reconnect loop.

### 2.5 APIs the app consumed before Phase 1

From `routes/api.php` — originally **no `/live` or `/channels` routes**.

- `GET /api/v1/media/home`
- `GET /api/v1/media/video/{id}` (+ `streams[]`)
- Categories, search, banners, favorites, watch-history, downloads, FCM

**Live-channel JSON shape as it stood before Phase 1** (matches the original Flutter `LiveChannelModel`). The current shape adds `source_type` and the YouTube fields — see Section 11:

```json
{
  "id": 1,
  "name": "…",
  "slug": "…",
  "category": "News",
  "logo_path": "…",
  "stream_url": "https://….m3u8",
  "description": "…",
  "is_active": true,
  "is_featured": false,
  "is_premium": false,
  "starts_at": "2026-…"
}
```

### 2.6 Key file paths

**Flutter**

| File | Role |
|------|------|
| `streaming_app/pubspec.yaml` | Declares media_kit; HLS notes |
| `streaming_app/lib/models/live_channel_model.dart` | Unused live channel DTO |
| `streaming_app/lib/features/shared/widgets/channel_tile.dart` | Unused LIVE channel tile |
| `streaming_app/lib/features/player/presentation/video_player_screen.dart` | Main media_kit player |
| `streaming_app/lib/core/services/hls_quality_resolver.dart` | Master playlist → pinned quality |
| `streaming_app/lib/core/services/hls_offline_packager.dart` | Offline HLS pack rewrite |
| `streaming_app/lib/core/constants/api_endpoints.dart` | Base URL / endpoints (no live yet) |
| `streaming_app/lib/models/stream_model.dart` | VOD multi-stream mirrors |
| `streaming_app/lib/core/services/media_service.dart` | Home/play/search API client |
| `streaming_app/lib/features/navigation/presentation/main_app.dart` | Tabs — no Live |

**Backend**

| File | Role |
|------|------|
| `streaming-backend/routes/api.php` | Public API — live routes added in Phase 1 |
| `streaming-backend/app/Models/LiveChannel.php` | Live channel Eloquent model |
| `streaming-backend/app/Http/Controllers/API/LiveChannelApiController.php` | Live control plane (Phase 1) |
| `streaming-backend/app/Filament/Resources/LiveChannelResource.php` | Admin CRUD |
| `streaming-backend/database/migrations/2026_06_20_133632_create_live_channels_table.php` | Channels schema |
| `streaming-backend/database/migrations/2026_07_10_000001_add_starts_at_to_live_channels_table.php` | Event start time |
| `streaming-backend/database/migrations/2026_08_08_000001_add_source_type_to_live_channels_table.php` | Dual-source fields (Phase 1) |
| `streaming-backend/database/migrations/2026_06_20_142116_create_streams_table.php` | VOD stream mirrors |
| `streaming-backend/app/Services/CatalogCache.php` | Shared catalog + live cache keys |
| `streaming-backend/app/Support/PlayableMediaUrl.php` | Demo → Mux HLS rewrite |
| `streaming-backend/app/Http/Controllers/API/MediaApiController.php` | Home/play/favorites |
| `streaming-backend/app/Console/Commands/NotifyLiveEventStarting.php` | Live-event FCM |

---

## 3. Gaps & risks for reliable HD live TV

1. **No end-to-end Live TV product** — DB/admin/push vs unused Flutter stubs; frontend not wired.
2. **No EPG** — `ChannelTile.currentProgram` unused; no schedule data.
3. **No health / failover** — VOD has `streams.priority`; live has one URL; player does not walk backups.
4. **Demo/Mux URLs** — seed/client rewrite still point at public test HLS; not production live feeds.
5. **Play Store / IPTV compliance** — pasting third-party free IPTV URLs is a policy and legal risk.
6. **Live UX** — VOD seek/resume/history must not apply blindly to live.
7. **Premium** — `is_premium` on channels; entitlement enforced server-side in Phase 1. Applies to Palm-controlled/licensed HLS only — never as a paywall over YouTube content (Section 4A).
8. **Push incomplete** — FCM may carry `channel_id`; app doesn’t navigate to live. Favorites ignore `live_channel_id`.
9. **media_kit** — basic error string UI; no structured auto-retry / mirror failover for live.
10. **Quality** — multi-bitrate HD only works if `stream_url` is a proper HLS master (or discrete variants are added).
11. **Rotating YouTube IDs** — a station's live broadcast video id changes between broadcasts, so a permanently stored `youtube_video_id` will eventually point at an ended stream (Section 4A).
12. **Stale-but-200 HLS** — a live playlist can return HTTP 200 while its segments are hours old; a naive health check will call a dead feed healthy (Phase 3).

---

## 4. Hard constraint (sources & compliance)

**Do not** mass-import `iptv-org` or random free `.m3u` dumps into production for Google Play.

Use only:

- Streams you **own** (your encoder → HLS → CDN)
- Streams you **license** from a broadcaster / aggregator with written rights
- Contracted CDN/IPTV APIs that grant redistribution into your app
- Officially **embeddable** broadcasts from the station's own YouTube channel

Automation (M3U parse, health checks) is for **your approved playlists and ops** — not piracy ingest.

**HD target:** HTTPS HLS master with at least **720p + 1080p** variants; app already pins quality via `HlsQualityResolver`.

### Why "free online" is not "free to ship"

Google Play's [IP policy](https://support.google.com/googleplay/android-developer/answer/9888072) requires content to be yours or licensed, bans apps that encourage unauthorized streaming, and lets Google demand proof of rights. A stream being publicly reachable, listed on iptv-org, or playable in VLC does **not** grant redistribution rights.

State this plainly, because both halves are routinely assumed away:

- A publicly accessible `.m3u8` URL does **not** mean Palm TV has redistribution rights.
- A YouTube Live URL does **not** mean Palm TV has rights to redistribute that broadcaster's content.

For YouTube, use only official, publicly playable and embeddable broadcasts, through the official player. Never extract YouTube HLS URLs. Never mass-import free IPTV dumps for production. This is a Play Store / content-rights compliance gate — obtain legal sign-off for the specific channels rather than relying on this document as legal advice.

| Approach | Play risk | Notes |
|----------|-----------|-------|
| Unauthorized BBC / CNN / sports HLS from the web | **High** | Reads as IPTV piracy; rights holders complain |
| Mass iptv-org import in production | **High** | Same problem at scale |
| Your own live/looped HLS on your CDN | **Low** | Best for demo + real product |
| Licensed aggregator / broadcaster deal (written) | **Low** | Keep the contract on file |
| Official YouTube Live via the official player | **Lower** | Follow YouTube ToS; see Section 4A |
| Dev-only test HLS (e.g. Mux demos) | OK for internal QA | Never brand as a real station in the store listing |
| Ship Live empty / behind a flag until rights exist | **Safest launch** | VOD ships; Live turns on when sources are legal |

---

## 4A. Client direction review (August 2026)

Client instruction received:

> “Integrate live TV into the **home page** of the app. We will use **m3u8** and **YouTube Live** streaming links to stream the TV stations.”

### Verdict per claim

| Client statement | Technically possible? | Verdict |
|------------------|----------------------|---------|
| Put Live TV on the **home page** | Yes | **Accepted** — becomes the default Phase 1 placement (Live row/carousel on Home), Live tab optional later |
| Stream stations via **`.m3u8` (HLS)** | Yes — media_kit already plays HLS | **Accepted technically**, but source rights still required (Section 4 unchanged) |
| Stream stations via **YouTube Live link** | Yes — **only** through the official YouTube embedded player | **Accepted with conditions** (see below) |
| Extract an `.m3u8` from a YouTube Live URL | Works in tools, **not permitted** | **Rejected** — YouTube ToS bans scraping / non-official playback |

### YouTube Live — what is actually allowed

Google’s [YouTube API Developer Policies](https://developers.google.com/youtube/terms/developer-policies) and [Terms of Service](https://www.youtube.com/static?template=terms) mean:

**Allowed**
- Playing a **publicly embeddable** YouTube Live broadcast inside the **official YouTube player** (IFrame Player API / official Flutter wrapper).
- Listing that broadcast as a channel in Palm TV, opened via that player.

**Not allowed**
- Ripping the underlying HLS/`.m3u8` from a YouTube URL and feeding it to media_kit.
- Scraping YouTube watch pages to discover streams or the current live broadcast.
- Obscuring, replacing, cropping, or otherwise interfering with the official player; removing YouTube branding; blocking or stripping YouTube ads.
- Caching / recording / offline download of YouTube content.
- Using YouTube as a backdoor to restream channels the uploader has no rights to.

**Consequences for Palm TV**
1. YouTube channels **cannot** use `HlsQualityResolver`, our HLS pinning, mirrors, or the offline packager.
2. A **second player path** is required (e.g. `youtube_player_iframe`), separate from `VideoPlayerScreen`.
3. The channel record needs a **`source_type`** discriminator (`hls` vs `youtube`) plus `youtube_video_id` / `youtube_channel_id` — which are **not** interchangeable (Amendment A1).
4. Embeds can be disabled or the broadcast ended by the uploader at any time — health checks must handle this differently from HLS probes (Amendment A2).
5. YouTube keeps **its own ads**; we cannot monetize over their player.

### Amendment A1 — YouTube ID resolution (which field is playable)

Both fields stay, but they are **not interchangeable**. The official player ultimately needs a **playable broadcast/video ID**.

| Field | Meaning | Playable? |
|-------|---------|-----------|
| `youtube_channel_id` | Official station/channel identity; resolution + fallback reference | **No** — never handed to the player as a stream |
| `youtube_video_id` | The **currently active** live broadcast/video ID | **Yes** — this is what Flutter plays |

Intended resolution flow — **Laravel owns this, not Flutter**:

```text
Official YouTube channel ID
        ↓
Laravel / server-side YouTube Data API lookup
        ↓
currently active/live broadcast
        ↓
current youtube_video_id
        ↓
Flutter official YouTube player
```

Rules:

- Flutter receives the current playable `video_id` **through the backend playback descriptor**.
- Flutter must **not** independently discover the live broadcast, and must never scrape YouTube.
- Where a station rotates broadcast IDs, Laravel refreshes `youtube_video_id` from `youtube_channel_id`.
- Keep `youtube_channel_id` — it is precisely what makes rotating IDs resolvable later.

### Amendment A2 — embeddability and live status are not assumed

"Official channel" does **not** imply "every broadcast is playable in our app." Treat these as **separate** checks, verified server-side through the official YouTube Data API where it exposes the needed signals:

1. Channel is the official station channel.
2. There is a **currently live** broadcast.
3. That broadcast is **publicly** viewable.
4. That broadcast is **embeddable**.
5. The stored `youtube_video_id` is still the **current, valid** one.

A broadcast can end, be made private, lose embeddability, or change ID at any time. The backend should therefore **resolve and refresh** the current playable broadcast rather than assume one `youtube_video_id` stays valid forever. Verification and refresh design live in Phase 3; the schema that supports it shipped in Phase 1.

### Amendment A3 — monetization constraint (explicit, not an open question)

This is a **product/architecture constraint**, not a preference:

- Palm TV must **not** sell access to a YouTube broadcast through a Palm TV premium entitlement.
- Do **not** implement `Palm TV subscription → unlock YouTube video` as a monetization mechanism.
- YouTube content remains governed by YouTube's own playback and access model.

| Source | Palm TV premium entitlement | Playback control |
|--------|----------------------------|------------------|
| **HLS** (owned/licensed) | Allowed where rights permit; may use signed/expiring playback URLs | Full — media_kit |
| **YouTube** | **Not permitted** as a paywall over the content | Official YouTube player only |

Practically: `is_premium` should be reserved for HLS channels. See Phase 5.

### Amendment A4 — player UI boundary (precise wording)

The requirement is **non-interference**, not a blanket ban on all UI:

**Must not**
- Obscure, replace, modify, crop, or interfere with the official player UI.
- Remove YouTube branding.
- Remove or block YouTube ads.
- Extract or replace the YouTube playback mechanism.

**May**
- Render normal Palm TV chrome **outside** the player area: back navigation, screen title, channel metadata, and a favorite action where appropriate.
- Perform UI/consent interactions that official YouTube policies expressly permit.

The controlling rule is that Palm TV must not interfere with or substitute the official YouTube player experience.

### Rights position (unchanged)

Using YouTube’s player does **not** grant rights to a TV station’s content. If a station has an **official** YouTube channel with embedding enabled, embedding it is the lowest-risk free option. Embedding **unofficial re-uploads / pirate restreams** of a station is still an [IP policy](https://support.google.com/googleplay/android-developer/answer/9888072) violation for Palm TV on Google Play.

### Recommendation to proceed

Build the pipeline as **dual-source** (HLS + YouTube embed). For launch content:

1. Prefer **official station YouTube Live channels** (free, embeddable, verifiable owner) — fastest legal path.
2. Add **licensed HLS** channels as deals close — best quality and full player control.
3. Keep **Palm-owned** feed as demo/filler.
4. Never paste scraped `.m3u8` from YouTube or free IPTV dumps.

---

## 5. Critique of generic “free IPTV automation” advice

A generic plan often proposes: Artisan M3U import from iptv-org, HEAD-based health cron, `better_player` fallback UI, and DMCA/report flows.

| Generic suggestion | Verdict for Palm TV |
|--------------------|---------------------|
| Single `stream_url` for every channel | **Discard** — need `source_type` (`hls` \| `youtube`) after client direction |
| New `Channel` model + manual cPanel paste story | **Discard** — extend existing `LiveChannel` / `live_channels` |
| Laravel M3U import from iptv-org | **Reject for production** — and **not part of the Phase 1 MVP** at all; only ever an optional Phase 3 ops tool for *your* approved playlist URLs |
| Cron health check via HTTP HEAD | **Keep the cron, reject HEAD** — many CDNs reject HEAD and a 200 proves nothing; use GET + playlist parse + segment freshness (Phase 3 amendment) |
| `better_player` live widget | **Discard** — extend **media_kit** + existing `_error` UI |
| Report channel + DMCA page | **Keep** — Phase 5 |
| EPG database architecture | **Keep** — Phase 4, after playback works |

---

## 6. Phased roadmap

### Phase 0 — Source & compliance gate *(before heavy coding)*

| Decision | Recommendation |
|----------|----------------|
| Stream source | Official station **YouTube Live** (embeddable), licensed HLS feeds, own encoder (OBS/FFmpeg → HLS), or paid provider with rights |
| Delivery | HLS (`.m3u8`) over HTTPS + CDN; **or** official YouTube embedded player |
| HD target | HLS master with 720p + 1080p (YouTube handles its own ABR) |
| Per-channel record | Must state `source_type`, owner/rights basis, and evidence reference |
| Policy pages | Plan DMCA / report — implement in Phase 5 after legal sources exist |

**Hard gate — every channel needs all five before it goes live in production:**

1. `source_type` (`hls` or `youtube`)
2. Source URL (HLS) or official YouTube reference (channel/broadcast)
3. Ownership / licensing / permission basis
4. Evidence or reference supporting that rights basis
5. Technical playback verification

**Exit criteria:** a written channel list where each row carries all five items above — HLS verified in VLC/ffplay at 1080p; YouTube verified as an official, currently live, publicly viewable, **embeddable** broadcast (see Amendment A2).

---

### Phase 1 — End-to-end MVP (play one live channel in-app)

**Goal:** Open app → **Home “Live TV” row** → tap channel → stream plays on device (HLS *or* YouTube).

> **Scope note.** Phase 1 is the **MVP that proves playback**. The client's immediate request does **not** require Phases 2–5 to be finished first. Phase 1 = existing `LiveChannel` model/table + `source_type` + source fields + Filament CRUD + live API + playback descriptor on the backend; Home Live TV row + `LiveChannelModel` + `LiveChannelService` + player router on the Flutter side. Everything else (live player UX, quality handling, reconnect, mirrors, health checks, categories, favorites, EPG, push deep-linking, premium HLS entitlement, reports/takedown, Play Store hardening) is progressive hardening in Phases 2–5 and must not block the MVP.
>
> **Not in Phase 1:** M3U bulk import. Channels are created by hand in the existing Filament `LiveChannelResource` from approved sources. See Phase 3 for the optional, approved-playlist-only import tool.

#### Backend

1. Migration `add_source_type_to_live_channels`:
   - `source_type` (`hls`, `youtube`), default `hls`
   - `youtube_video_id` / `youtube_channel_id` (nullable)
   - `stream_url` becomes nullable (YouTube rows have no `.m3u8`)
2. Public API under `/api/v1`:
   - `GET /live/channels` — `is_active` only; optional `?category=`
   - `GET /live/channels/{slug}` — detail + playback payload
   - `GET /live/home` — featured live channels for the Home row
   - Also surface live channels inside existing `GET /media/home` so Home needs one call
3. Playback payload includes `source_type`; HLS rows return `stream_url`, YouTube rows return the **current playable** `youtube_video_id` (with `youtube_channel_id` carried only as an identity/resolution reference — see Amendment A1).
4. Filament: conditional fields by `source_type`; validate HTTPS `.m3u8` for HLS, id format for YouTube.
5. Seed **2–5 real** channels with recorded rights basis (Phase 0 hard gate).

For the MVP a manually entered, currently valid `youtube_video_id` is acceptable. Automatic server-side resolution and refresh from `youtube_channel_id` is Phase 3 work; until it exists, an ended broadcast must be corrected in Filament.

#### Frontend

1. `LiveChannelService` + live endpoints in `api_endpoints.dart`.
2. Extend `LiveChannelModel` with `sourceType` + YouTube ids (`stream_url` now optional).
3. **Home “Live TV” row/carousel** using `ChannelTile` (client’s requested placement); Live tab deferred.
4. Router picks the player by `sourceType`:
   - `hls` → existing media_kit `VideoPlayerScreen` with `isLive: true`
   - `youtube` → new `YoutubeLiveScreen` using the **official** embedded player (`youtube_player_iframe`), driven by the `video_id` from the backend descriptor. No stream extraction, no scraping, and no interference with the official player UI (Amendment A4).
5. Add the YouTube player dependency to `pubspec.yaml` (new — not currently present).

**Exit criteria:** from Home, one HLS channel and one YouTube Live channel both play on a physical Android device.

---

### Phase 2 — Live player UX + HD quality

**Goal:** Feels like live TV, not VOD with a seek bar; stable HD.

#### Backend

1. Optional `live_channel_streams` (like VOD `streams`): `url`, `label` (720p/1080p), `priority`, `is_active`.
2. Prefer **one master HLS** when the encoder already does ABR; discrete URLs only if needed.
3. Return playback metadata, e.g. `{ type: "hls", url, is_live: true, suggested_max_height: 1080 }`; YouTube rows return `{ type: "youtube", video_id, is_live: true }`.
4. Mirrors/quality apply to **HLS only** — YouTube quality and ABR are controlled by their player.

##### Amendment — signed HLS playback URLs (security hardening)

Keeping the URL out of listing endpoints (already done in Phase 1) is the baseline. For **premium or licensed HLS**, prefer a short-lived credential over a permanently reusable master URL, **where the CDN or provider supports it**:

```text
Flutter
    ↓
Laravel authorization / entitlement check
    ↓
short-lived signed HLS playback URL
    ↓
CDN / authorized HLS origin
    ↓
HLS segments
```

Mechanisms to use if available: signed URLs, expiring playback tokens, CDN tokenization, or provider-supported access controls.

Scope and honesty about limits:

- This is an **operational recommendation** for premium/licensed HLS, hardening across Phase 2–3 — **not** a requirement for simple public/free HLS channels.
- Signed URLs do **not** make a stream impossible to copy. Once an authorized client can play a stream, extraction cannot be absolutely prevented; the goal is to limit casual URL sharing and reuse.
- Not applicable to YouTube channels, which are governed by the official player (Amendment A3).

#### Frontend

1. Live mode on media_kit:
   - LIVE badge
   - Hide long seek / disable VOD resume scrub (or limited DVR only if playlist supports it)
   - No watch-history “resume at N seconds” for live
   - Keep screen awake; PiP optional later
2. Reuse `HlsQualityResolver` — pin 720/1080 from user prefs; prefer highest ≤1080 on Wi‑Fi.
3. Buffering + reconnect UI (“Reconnecting…”).
4. Manual quality picker when master has multiple variants.
5. YouTube channels keep the **official player UI** intact — no replacement controls over the player surface, no branding removal, no ad blocking, no forced fullscreen hacks. Palm chrome (title, back, channel metadata, favorite) sits **outside** the player area, per Amendment A4.

**Exit criteria:** stable 720/1080 on Wi‑Fi for HLS; YouTube channels play in the official player without interfering with its UI; no VOD resume bugs on live.

---

### Phase 3 — Reliability (dead streams don’t kill the product)

**Goal:** Failover + health so offline origins degrade gracefully.

#### Backend

1. Artisan `streams:check` (cPanel cron every 15–60 min), branching on `source_type` — see the two amendments below for the probe depth and state model.
2. Failover mirrors: ordered backups per channel; API returns `stream_url` + `fallback_urls[]` (HLS only).
3. Do **not** proxy full video through Laravel (kills HD and scale). Prefer CDN → app direct. Proxy/normalize only if origins need special headers.
4. Optional M3U import command for **approved** playlist URL only — upsert by slug; never blindly activate everything. **Explicitly not part of the Phase 1 MVP**, and never a generic "import all IPTV channels from the internet" workflow.

##### Amendment — HLS health checks must prove freshness, not just HTTP 200

HTTP 200 alone does **not** prove a live stream is playable. A stale playlist can serve 200 indefinitely while the feed is effectively dead. Probe depth:

```text
GET master.m3u8
        ↓
HTTP success?
        ↓
#EXTM3U present?
        ↓
valid HLS playlist?
        ↓
for a master playlist: resolve a media playlist
        ↓
media playlist contains recent/fresh segments?
        ↓
optionally probe one segment
        ↓
HEALTHY
```

Keep it cheap: the segment probe is optional, and the whole check stays on the existing Laravel/cPanel cron architecture. HEAD-only checks remain rejected (many CDNs reject HEAD outright, and it proves nothing about freshness).

##### Amendment — tolerant health states, not instant deactivation

A single transient failure must **not** pull a channel off the Home feed; broadcaster and CDN blips are normal. Model three states — `healthy`, `degraded`, `offline` — using the existing `fail_count` / `is_active` fields if they can represent it cleanly, rather than forcing a new column:

| Event | Behavior |
|-------|----------|
| First failure | Record the failure; keep the channel listed |
| Consecutive failures | Mark `degraded`; still listed |
| Failures past a **configurable** threshold | Mark `offline` / drop from public listings |
| Successful check | Reset `fail_count`, restore `healthy` |

The threshold stays configurable rather than hard-coded here. Supporting fields: `last_checked_at`, `last_status`, `fail_count`.

##### Amendment — server-side YouTube resolution, credentials, and caching

**Credentials.** YouTube Data API keys/credentials used for broadcast resolution and health checking are **server-side only**. They must never ship inside the Flutter app, and Flutter must never perform the privileged discovery workflow itself.

**Resolution + caching.** Do not let each Flutter client hit the YouTube Data API. Resolve once on the backend, cache, and serve:

```text
Laravel scheduled job / backend service
        ↓
YouTube Data API
        ↓
current live video ID (+ live / public / embeddable status)
        ↓
Laravel cache or database (reuse the existing CatalogCache approach)
        ↓
Flutter playback descriptor
```

This keeps API quota consumption bounded and playback stable. Use the existing `CatalogCache` keys and TTL conventions rather than inventing a separate caching layer. Verify the Amendment A2 signals (live, public, embeddable, current ID) here, and refresh `youtube_video_id` when a station rotates broadcasts. Never scrape YouTube watch pages as a substitute for the API.

#### Frontend

1. On player error/stall: retry 2–3× with backoff → next fallback URL → offline UI.
2. Offline UI: “Channel temporarily unavailable” + Retry (extend current `_error` path).
3. Avoid dispose/hot-restart crashes (media_kit sensitivity already noted).
4. Optional later: log `channel_id` + error reason to Laravel for ops.

**Exit criteria:** killing primary URL still plays via mirror or shows clean offline state; dead channels drop from listings after cron.

---

### Phase 4 — Product features (guide, favorites, discovery)

> **August 2026 status:** Core Phase 4 shipped with **manual EPG** (Filament CRUD + `current_program` + day guide API). XMLTV/provider import remains deferred until ops has a real guide feed.

#### Backend

1. Categories: use `categories.type = live` or channel `category` consistently; filter API.
2. Favorites: wire existing `live_channel_id` (today video-only).
3. EPG (optional but valuable):
   - `epg_programs` (`live_channel_id`, `title`, `start_at`, `end_at`, `description`)
   - Import from XMLTV / provider API on schedule
   - `GET /live/channels/{id}/epg?date=`
4. Deep-link FCM payload with `channel_id` / `slug` for `NotifyLiveEventStarting`.

#### Frontend

1. Category chips + featured carousel on Live home.
2. Favorites for live channels.
3. Show `currentProgram` on `ChannelTile` when EPG exists.
4. Notification tap → open live player.
5. Search includes live channels.

**Exit criteria:** browse by category, favorite, open from push; optional now/next guide.

---

### Phase 5 — Premium, reports, Play Store hardening

#### Backend

1. Enforce `is_premium` against subscription/entitlement (same trust model as VOD — server-side). **Restricted to `source_type = hls`** channels Palm TV owns or is licensed to distribute; combine with signed/expiring playback URLs where the CDN supports it (Phase 2 amendment). Amendment A3 is already enforced in Phase 1 code via `LiveChannel::isPremiumGated()`, which never gates a YouTube row.
2. `POST /live/channels/{id}/report` → store flags; auto-deactivate after threshold; Filament review queue.
3. Public DMCA / takedown page on production domain; admin email + response SLA.
4. Rate-limit report + channel list endpoints.

#### Frontend

1. Report Channel on player / detail.
2. Settings → Terms / DMCA / Contact.
3. Premium lock UI for premium **HLS** channels only.
4. Store listing: accurate live TV claims only for content you have rights to.

**Exit criteria:** takedown path exists; reported junk can be killed without an app release.

---

## 7. Suggested build order

```text
Phase 0  Sources & rights
   ↓
Phase 1  API + Home Live row + HLS & YouTube playback  ← internal MVP
   ↓
Phase 2  Live player UX + HD quality pin
   ↓
Phase 3  Health checks + mirrors + client retry ← public beta
   ↓
Phase 4  Categories / favorites / EPG / push
   ↓
Phase 5  Premium + report + DMCA              ← Play Store–ready
```

**Rough effort** (one engineer, both sides): Phase 1–2 ~1–2 weeks; Phase 3 ~1 week; Phase 4–5 ~1–2 weeks (EPG depends on XMLTV/provider availability).

---

## 8. Target architecture (after Phase 3)

The playback architecture is fixed. `media_kit`, `media_kit_video`, `HlsQualityResolver`, `LiveChannel`, `LiveChannelResource`, `LiveChannelApiController`, the `/api/v1/live/*` routes, and the `live_channels` block in `/api/v1/media/home` all stay. No third playback path is introduced without a specific technical requirement.

```text
                         PALM TV
                            |
                            v
                    Laravel API / Filament
                            |
                      live_channels
                            |
              +-------------+-------------+
              |                           |
        source_type=hls             source_type=youtube
              |                           |
              v                           v
       authorized .m3u8          youtube_channel_id (identity)
              |                           |
              |                           v
              |                 Laravel YouTube Data API
              |                 resolve + cache current
              |                           |
              |                           v
              |                   youtube_video_id
              |                    (playable now)
              v                           v
         media_kit              Official YouTube player
              |                           |
              +-------------+-------------+
                            |
                            v
                    Flutter Live TV
                            |
                            v
                     Home Live TV row
```

Supporting behavior around that spine:

- Filament CRUD with `source_type`-conditional fields.
- `streams:check` cron: HLS playlist-freshness probe, or YouTube Data API status check.
- HLS only: `HlsQualityResolver` (≤1080), mirrors/`fallback_urls`, retry → offline UI; signed URLs for premium/licensed streams.
- YouTube only: official player, no extraction, no UI interference; unavailable broadcast → offline UI.

---

## 9. Recommended first implementation slice

Highest leverage next step: **Phase 1 only**.

1. Backend: `source_type` migration + `LiveChannelApiController` + routes + resource transformers + Filament conditional fields. **(Done — Section 11)**
2. Flutter: `LiveChannelService`, Home “Live TV” row, and a player router (media_kit for HLS, official YouTube player for YouTube). **(Pending)**
3. Validate on a physical Android device: 1 real HTTPS HLS master at 1080p **and** 1 official embeddable YouTube Live channel.

Do not block MVP on EPG, M3U bulk import, or DMCA until a channel actually plays.

---

## 10. Open questions for product / ops

1. Which channels are confirmed licensed (or officially embeddable) for in-app redistribution?
2. For each launch channel: `source_type` = HLS or YouTube, and what is the rights evidence?
3. Will HD come from a single ABR master or discrete 720/1080 URLs?
4. Home row only for v1, or also a dedicated Live tab?
5. For **HLS** premium channels: same entitlement as VOD premium, or a separate SKU? (Premium over YouTube is settled and closed — not permitted, per Amendment A3.)
6. Is EPG required for v1 launch, or Phase 4 post-launch?
7. Do the launch YouTube stations rotate their live broadcast IDs? That determines how early the Phase 3 resolution job is needed.

---

## 11. Phase 1 backend — implementation record (August 2026)

> **Read this first.** Backend + Flutter Phase 1/2 **code** is in the repo. That does **not** mean Live TV is deployed or production-ready.

| Item | Status |
|------|--------|
| Backend Phase 1 code | **Implemented** |
| Target-environment migration | Pending |
| Real approved channel configuration | Pending (blocked on the Phase 0 gate) |
| Flutter Live TV integration (Phase 1) | **Implemented** — Home row, service, dual-source router |
| Phase 2 live player UX | **Implemented** — media_kit `isLive`, reconnect, YouTube official player, live buffers |
| Phase 3 reliability (health cron, mirrors, YouTube resolve, Flutter failover) | **Implemented** — migrations + `streams:check` on prod |
| Phase 4 product (categories, live favorites, manual EPG, FCM deep-link, search) | **Implemented** — run migration `2026_08_08_000003_*`; XMLTV deferred |
| Optional `live_channel_streams` / signed CDN URLs | Mirrors table **shipped**; signed CDN URLs still deferred until a real CDN token story exists |
| End-to-end physical-device testing | Pending |
| Production readiness | Pending |

### Endpoints shipped

```
GET /api/v1/live/home              → featured_channels + channels + categories
GET /api/v1/live/channels          → channels + categories, optional ?category=
GET /api/v1/live/channels/{slug}   → channel + playback descriptor
```

Live channels also appear as a `live_channels` key inside `GET /api/v1/media/home`, so the Flutter Home screen needs no extra request. That row is individually guarded — a live outage returns `[]` instead of failing the home feed.

### Schema change

`2026_08_08_000001_add_source_type_to_live_channels_table.php`

| Column | Type | Notes |
|--------|------|-------|
| `source_type` | `string(16)`, default `hls` | `hls` \| `youtube` |
| `youtube_video_id` | `string(64)` nullable | **Currently playable** public, embeddable broadcast id |
| `youtube_channel_id` | `string(64)` nullable | Official channel identity; resolution reference for rotating broadcast ids — **not itself playable** |
| `stream_url` | now **nullable** | YouTube rows carry no `.m3u8` |

### Playback descriptors

```json
{ "type": "hls",     "is_live": true, "url": "https://….m3u8", "suggested_max_height": 1080 }
{ "type": "youtube", "is_live": true, "video_id": "…", "channel_id": "…" }
```

`null` descriptor means not playable for this user (premium without entitlement, or missing source reference).

The YouTube descriptor's `video_id` is what the official player consumes; `channel_id` travels only as identity/context and is never treated as playable (Amendment A1). A YouTube row without a `youtube_video_id` resolves to a `null` descriptor — a channel id alone is not playable until the Phase 3 resolution job exists. As shipped, `youtube_video_id` is whatever an admin entered in Filament.

### Security posture (per `PALM_TV_SECURITY_RND.md`)

- Premium redaction is server-side in `LiveChannel::toPlaybackArray()` — unentitled users get `requires_subscription: true` and a `null` descriptor; no URL is serialized.
- Entitlement is gated through `LiveChannel::isPremiumGated()`, which returns false for every YouTube row. Amendment A3 is enforced in code, not just by admin convention: even if `is_premium` were set on a YouTube channel by seeder or tinker, it cannot paywall the broadcast.
- Listing endpoints (`/live/home`, `/live/channels`) never include stream URLs or YouTube ids; those come only from the detail endpoint.
- Routes sit in the existing `throttle:60,1` public group; slug constrained to `[A-Za-z0-9\-_]+`.
- All handlers wrap failures in a logged 500 with a generic client message.

### Caching

`CatalogCache` gained `LIVE_HOME_KEY`, `LIVE_CHANNELS_KEY`, `LIVE_HOME_ROW_KEY`, `liveChannelKey($slug)`, and `LIVE_TTL_SECONDS = 120` (shorter than VOD — line-ups change more often). The model busts live caches on `saved`/`deleted`, including the previous key when a slug is renamed.

### Admin

`LiveChannelResource` now shows a **Source Type** selector with reactive fields: HLS requires an HTTPS `.m3u8`; YouTube requires a `youtube_video_id` (the only playable field) and offers `youtube_channel_id` as optional identity, with a helper warning against pasting extracted YouTube URLs. The premium toggle is disabled and forced to `false` for YouTube rows. Table gains a source badge and a source-type filter.

### Verification performed

- `php -l` clean on all changed files; no linter errors.
- `php artisan route:list --path=live` shows the three routes registered.
- `php artisan migrate --pretend` produces the expected DDL.

### Remaining before this is user-visible

1. Run `php artisan migrate` on the target environment (only a dry run was executed).
2. Add real channels in Filament — blocked on the Phase 0 rights gate, not on code.
3. Build the Flutter side (Phase 1 frontend items above).
4. Test end-to-end on a physical device with one HLS channel and one YouTube channel.

---

## 12. Final implementation constraints

Non-negotiable rules for anyone implementing from this document:

1. **HLS → media_kit.** `source_type = hls` plays through the existing media_kit path.
2. **YouTube → official YouTube player.** `source_type = youtube` plays only through the official embedded player.
3. **Never extract a YouTube `.m3u8`** or feed one to media_kit.
4. **Never scrape YouTube watch pages** — use the official YouTube Data API.
5. **Never import random IPTV dumps** for production.
6. **Only owned, licensed, or authorized HLS sources**, or official and appropriately embeddable YouTube broadcasts.
7. **Keep YouTube API credentials server-side** — never in the Flutter app.
8. **Resolve and cache rotating YouTube live video IDs server-side**; Flutter receives a ready-to-play `video_id`.
9. **Use signed/expiring HLS playback URLs for premium/licensed streams** where the CDN or provider supports it.
10. **Do not proxy full HLS video through Laravel** — control plane only.
11. **The Home Live TV row is the client's required v1 placement**; a dedicated Live tab is optional and later.
12. **Phase 1 is the MVP**; Phases 2–5 are progressive hardening and product features.

Plus the two settled distinctions this document must never contradict:

- `youtube_channel_id` = official station identity / resolution reference. `youtube_video_id` = the current playable broadcast. Only the latter reaches the player.
- Palm TV premium entitlement applies to Palm-controlled/licensed **HLS** content. YouTube playback stays under YouTube's own access model and is never sold behind a Palm TV subscription.

---

*End of Live TV R&D document. Update this file when Phase exit criteria are met or architecture decisions change.*
