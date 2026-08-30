# cPanel: 2025–2026 free Indian TV (official YouTube)

Without a written license, **current** Indian hits can only be added when the
rights holder already publishes **full episodes free on official YouTube**.

## Seeded for Play review (verified oEmbed · Aug 2026)

| Show | Year | Channel | Episodes |
|------|------|---------|----------|
| **India's Got Latent S2** | 2026 | Samay Raina | 4 |
| **Laughter Chefs S3** | 2026 | Colors TV | 4 |
| **Dr. Aarambhi** | 2026 | Colors TV | 2 |
| **Parineeti** | 2026 | Colors Rishtey | 2 |
| Byomkesh Bakshi | classic | DD National | 4 (not featured) |

**Still not allowed without a license:** Alliance, The Traitors, Kapil Sharma (Netflix), Bigg Boss exclusives.

## SSH — Indian TV

```bash
php artisan db:seed --class=IndianTvShowsSeeder --force
php artisan cache:clear
```

Upload updated `database/seeders/IndianTvShowsSeeder.php` first.

## SSH — International movies & series

Upload these files first:

- `database/seeders/InternationalCatalogSeeder.php`
- `app/Support/InternationalPosterCatalog.php`
- `app/Support/ThumbnailUrl.php`
- `app/Models/Video.php` (thumbnail normalizer)
- `app/Models/Episode.php` (thumbnail normalizer)
- `database/seeders/FixBrokenThumbnailsSeeder.php`
- `app/Console/Commands/SeedInternationalCatalog.php`
- `app/Console/Commands/FixCatalogPosters.php`

Then run **one** of:

```bash
php artisan catalog:seed-international
```

or:

```bash
php artisan db:seed --class=InternationalCatalogSeeder --force
php artisan db:seed --class=FixBrokenThumbnailsSeeder --force
php artisan cache:clear
```

**Expected result:** ~35+ active international videos (movies + series), 5 Indian TV rows unchanged, Filament shows **40+ total** instead of 16, with real TMDB/TVMaze/YouTube posters.

Adds Hollywood / global titles (Breaking Bad, Wednesday, Extraction, *The Last House on the Left*, etc.) with demo HLS playback. Deactivates broken prod rows (`Stranger`, `The Crown Season 5`). Does **not** remove Indian TV Shows.

## SSH — Fix posters only (if catalog already seeded but images broken)

```bash
php artisan catalog:fix-posters
php artisan cache:clear
```

Repairs wrong TMDB paths, Google sample clip art, empty Indian TV posters, and episode stills without re-inserting videos.

## Play Console note

> Palm TV streams current Indian shows via official free YouTube full-episode uploads (India's Got Latent S2, Laughter Chefs S3, Colors dramas), played in-app with YouTube embed. Home → Shows → pick a 2026 title → Play episode.
