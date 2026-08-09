-- Palm TV AdMob settings (cPanel phpMyAdmin / MySQL)
-- Safe to re-run. Does NOT drop existing ad_settings.

-- If these fail with "Duplicate column", ignore that line and continue.
ALTER TABLE `ad_settings` ADD COLUMN `admob_app_id` varchar(255) DEFAULT NULL;
ALTER TABLE `ad_settings` ADD COLUMN `created_at` timestamp NULL DEFAULT NULL;
ALTER TABLE `ad_settings` ADD COLUMN `updated_at` timestamp NULL DEFAULT NULL;

INSERT INTO `ad_settings` (
  `platform`, `admob_app_id`, `app_open_id`, `banner_id`, `interstitial_id`, `rewarded_id`,
  `app_open_enabled`, `banner_enabled`, `interstitial_enabled`, `rewarded_enabled`,
  `interstitial_probability`, `interstitial_interval`
) VALUES
(
  'android',
  'ca-app-pub-2176826903948419~7631744860',
  'ca-app-pub-2176826903948419/1857150338',
  'ca-app-pub-2176826903948419/3804656823',
  'ca-app-pub-2176826903948419/8460006140',
  'ca-app-pub-2176826903948419/7384809180',
  1, 1, 1, 1, 100, 45
),
(
  'ios',
  '',
  '',
  '',
  '',
  '',
  0, 0, 0, 0, 100, 45
)
ON DUPLICATE KEY UPDATE
  `admob_app_id` = VALUES(`admob_app_id`),
  `app_open_id` = VALUES(`app_open_id`),
  `banner_id` = VALUES(`banner_id`),
  `interstitial_id` = VALUES(`interstitial_id`),
  `rewarded_id` = VALUES(`rewarded_id`),
  `app_open_enabled` = VALUES(`app_open_enabled`),
  `banner_enabled` = VALUES(`banner_enabled`),
  `interstitial_enabled` = VALUES(`interstitial_enabled`),
  `rewarded_enabled` = VALUES(`rewarded_enabled`),
  `interstitial_probability` = VALUES(`interstitial_probability`),
  `interstitial_interval` = VALUES(`interstitial_interval`);
