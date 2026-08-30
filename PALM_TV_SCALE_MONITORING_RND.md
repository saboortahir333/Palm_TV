# Palm TV — Scale, Monitoring & Stack R&D

> **Scope:** Evaluate generic “Netflix-scale” recommendations (monitoring, load balancers, Redis, K8s, ELK, etc.) against the **actual** Palm TV codebase and hosting.  
> **Products:** Flutter client (`streaming_app`) + Laravel/Filament backend (`streaming-backend`)  
> **Production host today:** Namecheap shared cPanel — `https://admin.spynigerianews.com`  
> **Related docs:** `PALM_TV_NETFLIX_ARCHITECTURE.md`, `PALM_TV_SECURITY_RND.md`, `CPANEL_PROD_SYNC.md`  
> **Date:** August 2026

---

## 1. Executive verdict

Generic AI advice (Prometheus, Kubernetes, Kafka, PostgreSQL migration, multi-server load balancers) describes **how Netflix / Disney+ run at millions of concurrent streams**. Palm TV is a **single Laravel origin + Flutter app** on shared hosting.

| Verdict | Meaning |
|---------|---------|
| **Keep / already have** | Do not rebuild — harden and use |
| **Do next ($0–low)** | Highest ROI for reliability and visibility |
| **Defer** | Correct idea, wrong phase / wrong host |
| **Skip for now** | Overkill or fights cPanel constraints |

**Bottom line:** Do **not** chase the full “Complete Technology Stack” table. Finish control-plane quality (cache, gateway, health, crashes, slow APIs, CDN for video bytes). Revisit Redis VPS, Cloudflare, and real monitoring only when traffic or revenue justifies leaving shared hosting.

---

## 2. What Palm TV actually runs today

```
Flutter (Dio + Riverpod + media_kit + FCM + AdMob)
        │ HTTPS + Sanctum Bearer
        ▼
Nginx (cPanel) → Laravel internal API Gateway (/api/v1)
        │
        ├── Auth (Sanctum) · Movie/Catalog · Search · Watchlist
        ├── Live/Streaming descriptors · Analytics events · Ads
        │
        ├── Cache: MySQL `cache` table (CACHE_STORE=database)
        │         Predis installed; Redis NOT available on Namecheap plan
        ├── DB: MySQL
        ├── Queue: sync (or database + cron)
        └── Admin: Filament /admin
        │
        ▼
Data plane: HLS/MP4 URLs (external mirrors) — Laravel does NOT proxy video bytes
```

### Already in place (aligned with “good architecture”)

| Concern | Palm TV today |
|---------|----------------|
| Mobile | Flutter (`palm_tv`) |
| Backend | Laravel 13 + Filament |
| Auth | Sanctum personal access tokens (not JWT) — appropriate for first-party app |
| API shape | Versioned `/api/v1/*` + internal gateway middleware (`X-Gateway: palm-v1`, `X-Cache`, `X-Request-Id`) |
| Catalog cache | `CatalogCache` + `CacheAside` (home, banners, video, search, live, ads, related, EPG) |
| Video delivery | HLS/MP4 URLs from API; player fetches bytes off-origin |
| Notifications | Firebase Cloud Messaging |
| Ads | AdMob via `/api/v1/ads-config` |
| Local multi-service | Docker Compose (app, nginx, MySQL, Redis) for **dev** |
| Health probe | `GET /api/v1/health` (DB + Redis ping + `cache_store`) |

### Hard limits of current production

- **One shared cPanel account** — no Kubernetes, no multi-node LB, often **no Redis**
- **CPU/RAM/disk** capped by host plan; long PHP workers are fragile
- **Video on Laravel disk** does not scale; bytes must stay on CDN/object/external hosts
- Switching PostgreSQL / Elasticsearch / Kafka is a **migration project**, not a toggle

---

## 3. Recommendation-by-recommendation scorecard

### 3.1 Monitoring (CPU, RAM, Disk, Errors, Slow APIs, Crashes, Analytics)

| Signal | Generic tool | Palm TV recommendation | Priority |
|--------|--------------|------------------------|----------|
| CPU / RAM / Disk | Prometheus + Grafana | Use **cPanel Resource Usage** + Namecheap metrics first. Prometheus needs a VPS you control. | P2 later |
| Backend errors | ELK / OpenSearch | Keep `LOG_CHANNEL=stack`, `LOG_LEVEL=error`; watch `storage/logs/laravel.log`. Optional: free **Sentry** PHP SDK later. | P1 |
| Slow APIs | APM | Log slow routes via Laravel; use `X-Request-Id` to correlate. Optional Sentry performance. | P1 |
| App crashes | Sentry / Crashlytics | Add **Firebase Crashlytics** and/or **Sentry Flutter** — biggest gap on the client. | **P0** |
| User analytics | Custom / Amplitude | Start with **Firebase Analytics** (free, already have Firebase). Track `home_open`, `play_start`, `search`, `subscribe_tap`. | **P0** |
| Uptime | Pingdom / UptimeRobot | Free **UptimeRobot** on `/api/v1/health` every 5 min. | **P0** |

**Do not deploy Prometheus + Grafana + ELK on shared cPanel.** Those stacks need dedicated VMs and ops time Palm TV does not have yet.

### 3.2 “Complete Technology Stack” vs Palm TV

| Layer | Generic AI says | Palm TV should use | Action |
|-------|-----------------|--------------------|--------|
| Mobile | Flutter | Flutter | Keep |
| Backend | Laravel / Nest / Go | **Laravel** (already) | Keep; no rewrite |
| Database | PostgreSQL | **MySQL** on cPanel | Keep; Postgres only if leaving cPanel |
| Cache | Redis | **DB cache now**; Redis when on VPS/Docker host | Predis ready; enable Redis after migrate host |
| Search | Elasticsearch | **MySQL FULLTEXT + LIKE** (already) | Keep until catalog > ~100k titles |
| Storage | S3 / R2 | External HLS hosts + cPanel only for posters | Prefer **Cloudflare R2 free** / external mirrors for video |
| CDN | Cloudflare / CloudFront | **Cloudflare free proxy** (DNS) when ready | Defer bytes CDN until traffic hurts |
| Video | HLS | HLS + MP4 failover (already) | Keep multi-mirror `streams` |
| Auth | JWT + refresh | **Sanctum** opaque tokens | Keep; add expiry (see security R&D) |
| Queue | RabbitMQ / Kafka | **sync** or `database` + cron `queue:work` | Kafka = skip |
| Notifications | FCM | FCM (already) | Keep + ensure queue/worker for jobs |
| Containers | Docker | Docker **locally**; cPanel prod | Keep as-is |
| Orchestration | Kubernetes | **Skip** until multi-region / multi-node | Skip |
| Monitoring | Prometheus + Grafana | UptimeRobot + cPanel + Sentry/Crashlytics | See §3.1 |
| Logging | ELK | Laravel log files (+ optional Sentry) | Keep simple |

### 3.3 Load balancer (Server1 / Server2 / Server3)

**Not applicable on one cPanel account.**

| Phase | What to do |
|-------|------------|
| Now | Single origin is fine. Stateless Laravel + Sanctum already allows future horizontal scale. |
| Growth | Put **Cloudflare** in front (DDoS, TLS, optional caching of public GETs). Still one origin. |
| Scale | Move to VPS/managed Laravel (2+ app nodes + Redis + MySQL primary/replica) behind Cloudflare or a cloud LB. |

Do **not** rent three servers “because Netflix does.” Cost and ops complexity will exceed Palm TV’s current traffic.

### 3.4 Netflix principles — mapped to Palm TV

| Principle | Palm TV status | Next step |
|-----------|----------------|-----------|
| Stateless app servers | Mostly yes (Sanctum token in DB; no sticky sessions for API) | Keep sessions for Filament only; mobile stays token-based |
| Horizontal scaling | Blocked by shared hosting | Plan VPS when concurrent users hurt TTFB |
| Caching | Catalog cache-aside live; store = **database** on prod | Move `CACHE_STORE=redis` when Redis exists |
| CDNs for video | Partial (external URLs) | Stop serving large video from cPanel disk; Cloudflare/R2 for hot titles |
| DB replicas / sharding | No | Unnecessary until read load saturates MySQL |
| Async processing | Jobs exist; prod often `QUEUE_CONNECTION=sync` | Cron `queue:work --stop-when-empty` if using `database` queues |
| Health + auto-recovery | `/api/v1/health` exists; no auto-replace on cPanel | UptimeRobot alerts; host restarts PHP-FPM |
| Auto-scaling | No | Cloudflare + later cloud ASG; not cPanel |
| CI/CD | Manual upload / git | GitHub Actions: `flutter analyze` + `php artisan test` on PR; deploy still manual or git pull |

---

## 4. Realistic roadmap (ordered)

### Phase A — This month (finish what you started) — **P0**

1. Confirm gateway live: `/api/v1/health`, response headers `X-Gateway: palm-v1`
2. Keep `CACHE_STORE=database` on Namecheap (no Redis in cPanel search)
3. UptimeRobot → monitor `GET /api/v1/health`
4. Flutter: add **Firebase Crashlytics** + **Firebase Analytics** (core events)
5. Security leftovers from `PALM_TV_SECURITY_RND.md`: Sanctum token expiry, CORS lockdown, no secrets in public PHP

**Exit criteria:** You know when the API is down; you see crash-free sessions and basic funnel events.

### Phase B — Reliability without new servers — **P1**

1. Cloudflare free (DNS only or proxy) in front of `admin.spynigerianews.com`
2. Ensure all playable media is HLS on external hosts; cPanel only for posters/admin uploads
3. Cron: `schedule:run` + optional `queue:work --stop-when-empty`
4. Optional **Sentry** (Flutter + Laravel) free tier for errors/slow transactions
5. Document runbook: “Home empty → `php artisan cache:clear`”

**Exit criteria:** Video bytes rarely touch PHP; errors are searchable in Sentry.

### Phase C — Leave shared hosting when metrics force it — **P2**

Trigger examples: sustained high TTFB, 429s from host, disk full from logs/media, need Redis.

Then move to a small VPS or managed app host:

```
Cloudflare → Nginx → Laravel (1–2 nodes)
                → Redis (cache + queue + rate limiter)
                → MySQL (primary; replica later)
```

Enable:

```env
CACHE_STORE=redis
QUEUE_CONNECTION=redis
REDIS_CLIENT=predis
```

Supervisor/systemd for `queue:work` and scheduler.

**Still skip:** Kubernetes, Kafka, Elasticsearch, multi-region — until catalog and concurrency justify them.

### Phase D — “Netflix-shaped” only at real scale — **P3**

- Read replicas / partitioning  
- Dedicated search (OpenSearch)  
- Multi-CDN for video  
- Prometheus/Grafana on your own infra  
- JWT only if you add third-party OAuth or many microservices  

---

## 5. Monitoring blueprint (practical, not enterprise)

### Now (free)

| What | How |
|------|-----|
| API up | UptimeRobot → `/api/v1/health` |
| Host resources | cPanel → Metrics / Resource Usage / Disk Usage |
| Backend errors | `storage/logs/laravel.log` |
| Cache mode | Health JSON `cache_store` |
| Gateway | Response headers `X-Gateway`, `X-Cache`, `X-Request-Id` |
| App crashes | Firebase Crashlytics (to add) |
| Product usage | Firebase Analytics (to add) |

### Later (after VPS)

| What | How |
|------|-----|
| Metrics | Prometheus node exporter + Grafana (or host provider dashboards) |
| Traces / errors | Sentry |
| Central logs | Only if log volume hurts; else Sentry + Laravel daily logs |

### Suggested Flutter analytics events

| Event | Why |
|-------|-----|
| `home_feed_loaded` | Discovery health |
| `search_performed` | Search usage |
| `video_details_open` | Funnel |
| `play_start` / `play_error` | Playback quality |
| `live_channel_open` | Live TV adoption |
| `download_enqueue` | Offline feature |
| `paywall_shown` | Monetization |

Backend already accepts `/api/v1/events` for playback — keep using it; mirror key events to Firebase for product dashboards.

---

## 6. What general AI gets wrong for Palm TV

1. **“Use Redis”** — Correct pattern; **wrong host**. Predis is installed; Namecheap shared has no Redis UI/service. DB cache is the right prod setting until a VPS.
2. **“JWT + refresh”** — Not required for a first-party Flutter app. Sanctum is simpler and revocable. Prefer **token TTL**, not a JWT rewrite.
3. **“PostgreSQL”** — No benefit that justifies migrating Filament/MySQL on cPanel mid-product.
4. **“Load balancer + 3 servers”** — Solves Netflix HA; your bottleneck is usually **video origin + single PHP host limits**, not missing Server2.
5. **“Kubernetes / Kafka / ELK”** — Ops products. They do not fix empty home feeds, missing Crashlytics, or HLS on the wrong host.
6. **“Rewrite backend in Go/Nest”** — Destroys Filament admin velocity for zero user-facing gain at this stage.

---

## 7. Decision matrix (print this)

| If you want… | Do this | Don’t do this |
|--------------|---------|---------------|
| Know when prod is down | UptimeRobot on `/health` | Build Prometheus on cPanel |
| Know why the app dies | Crashlytics / Sentry Flutter | Ignore until Play reviews tank |
| Faster home under load | Keep catalog cache; later Redis on VPS | Microservices split |
| Better playback | External HLS + mirrors + Cloudflare | Proxy video through Laravel |
| Scale API horizontally | Stateless Sanctum + future 2nd node | Sticky sessions for mobile API |
| Search “like Netflix” | MySQL FULLTEXT until scale hurts | Elasticsearch on day one |
| CI/CD | GitHub Actions tests on PR | Full K8s deploy pipeline |

---

## 8. Immediate checklist (owner actions)

- [ ] Confirm `https://admin.spynigerianews.com/api/v1/health` returns JSON with `gateway: palm-v1` and `cache_store: database`
- [ ] Confirm home API returns `X-Gateway: palm-v1` (browser DevTools or `curl.exe -I`)
- [ ] Keep production `.env` on **database** cache / **sync** (or database) queue — not Redis — while on Namecheap shared
- [ ] Add UptimeRobot monitor
- [ ] Add Firebase Crashlytics + Analytics to Flutter (next engineering sprint)
- [ ] Re-read `PALM_TV_SECURITY_RND.md` P0 items before store scale-up
- [ ] Revisit Redis + Cloudflare when moving off shared hosting

---

## 9. Summary

Palm TV already follows the **important** Netflix idea: **control plane (Laravel) vs data plane (HLS URLs)**, with an internal API gateway and catalog cache-aside. Generic “full stack” charts are a **future map**, not a shopping list.

**Invest next in:** crash/analytics visibility, uptime checks, video off-origin, security hardening, then a VPS+Redis when shared hosting becomes the bottleneck.

**Ignore until scale forces it:** Kubernetes, Kafka, Elasticsearch, multi-server load balancers, PostgreSQL migration, JWT rewrite, Prometheus-on-cPanel.
