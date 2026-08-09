import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/ads/ads_service.dart';
import 'core/constants/app_colors.dart';
import 'core/constants/app_strings.dart';
import 'core/debug/agent_startup_log.dart';
import 'core/navigation/navigator_key.dart';
import 'features/splash/presentation/splash_screen.dart';
import 'core/services/push_notification_service.dart';
import 'core/network/api_client.dart';

import 'core/services/download_service.dart';
import 'core/providers/theme_provider.dart';
import 'package:media_kit/media_kit.dart';

void main() async {
  final sw = Stopwatch()..start();
  WidgetsFlutterBinding.ensureInitialized();
  // #region agent log
  agentStartupLog(
    location: 'main.dart:main',
    message: 'after ensureInitialized',
    hypothesisId: 'A',
    data: {'elapsedMs': sw.elapsedMilliseconds},
  );
  // #endregion

  // Required one-time initialization for media_kit
  MediaKit.ensureInitialized();
  // #region agent log
  agentStartupLog(
    location: 'main.dart:main',
    message: 'after MediaKit.ensureInitialized',
    hypothesisId: 'D',
    data: {'elapsedMs': sw.elapsedMilliseconds},
  );
  // #endregion

  // AdMob — fetch unit IDs from Laravel, fall back to AdIds if offline
  final adsSw = Stopwatch()..start();
  await AdsService.instance.initialize();
  // #region agent log
  agentStartupLog(
    location: 'main.dart:main',
    message: 'after AdsService.initialize (blocks runApp)',
    hypothesisId: 'A',
    data: {
      'adsInitMs': adsSw.elapsedMilliseconds,
      'elapsedMs': sw.elapsedMilliseconds,
    },
  );
  // #endregion

  // Fire and forget these services so they don't block the UI from drawing the first frame
  final apiClient = ApiClient.instance;
  final pushService = PushNotificationService(apiClient);
  pushService.initialize();
  // Netflix-style background downloads + Android progress notifications
  DownloadService().ensureEngineReady();

  // #region agent log
  agentStartupLog(
    location: 'main.dart:main',
    message: 'calling runApp',
    hypothesisId: 'A',
    data: {'elapsedMs': sw.elapsedMilliseconds},
  );
  // #endregion
  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeProvider);

    return MaterialApp(
      navigatorKey: navigatorKey,
      title: AppStrings.appName,
      debugShowCheckedModeBanner: false,
      theme: AppColors.lightTheme,
      darkTheme: AppColors.darkTheme,
      themeMode: themeMode,
      home: const SplashScreen(),
    );
  }
}
