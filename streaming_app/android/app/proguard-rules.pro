# Flutter / Android keep rules for R8 minify
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**

# Google Play / Firebase
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.android.gms.**
-keep class com.google.firebase.** { *; }
-dontwarn com.google.firebase.**

# media_kit / native players
-keep class com.alexmercerind.** { *; }
-dontwarn com.alexmercerind.**

# background_downloader (Netflix-style offline downloads)
-keep class com.bbflight.background_downloader.** { *; }
-dontwarn com.bbflight.background_downloader.**
