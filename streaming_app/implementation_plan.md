# Flutter AdMob Integration Plan

Now that your API successfully returns the dynamic ad configurations, we are ready to implement **Phase 3, Phase 4, and Phase 5** directly in your Flutter codebase (`streaming_app`).

## Open Questions

> [!IMPORTANT]
> **Ad Placements:** I need to know where you want the Ads to appear in your app's UI:
> 1. Where do you want the **Banner Ads**? (e.g., At the bottom of the home screen, inside a video list, or on a details page?)
> 2. Where do you want the **Interstitial Ads** to trigger? (e.g., When the user clicks on a video to play it?)

## Proposed Changes

---

### Dependencies & Setup
I will add the required packages and configure the Android and iOS platforms to safely initialize AdMob.

#### [MODIFY] pubspec.yaml
- Add `google_mobile_ads` for the AdMob SDK.
- Add `shared_preferences` to cache the API response.

#### [MODIFY] android/app/src/main/AndroidManifest.xml
- Add the `<meta-data>` tag for `com.google.android.gms.ads.APPLICATION_ID` using Google's test Android App ID.

#### [MODIFY] ios/Runner/Info.plist
- Add the `GADApplicationIdentifier` key using Google's test iOS App ID.

---

### Core Ad Services
This handles fetching your configuration from the API and tracking interval logic.

#### [NEW] lib/models/ads_config.dart
- Data model to map the JSON response from `https://admin.spynigerianews.com/public/api/ads-config.php`.

#### [NEW] lib/core/services/ads_service.dart
- A central singleton service that:
  - Fetches and caches the config using `dio` and `shared_preferences`.
  - Initializes the AdMob SDK.
  - Automatically loads and shows the **App Open Ad** when the app launches or resumes.
  - Pre-loads **Interstitial Ads** and handles the probability (e.g. 30%) and interval logic (every 4 clicks).

#### [MODIFY] lib/main.dart
- Update `main()` to initialize the `AdsService` as soon as the app starts.

---

### Ad Widgets
UI components to display the ads.

#### [NEW] lib/features/ads/widgets/banner_ad_widget.dart
- A reusable Flutter widget that checks if banners are enabled in the DB, dynamically gets the Ad Unit ID for the correct platform, and renders the AdMob Banner.

#### [MODIFY] lib/features/... (Various UI screens)
- I will inject the `BannerAdWidget` and trigger the `AdsService.showInterstitialAd()` based on your answers to the open questions above!

## Verification Plan
### Automated Tests
- Run `flutter analyze` to ensure no syntax errors.

### Manual Verification
- Launch the app on an emulator/simulator.
- Verify that an App Open test ad appears.
- Verify that the Banner test ad appears in the designated UI spot.
- Verify that Interstitials trigger correctly based on the interval/probability logic.
