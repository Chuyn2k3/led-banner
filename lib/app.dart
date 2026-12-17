import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/features/beat_reactive/presentation/beat_reactive_notifier.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/crowd_sync_notifier.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/routing/app_router.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';

class LedStudioApp extends ConsumerStatefulWidget {
  const LedStudioApp({super.key});

  @override
  ConsumerState<LedStudioApp> createState() => _LedStudioAppState();
}

class _LedStudioAppState extends ConsumerState<LedStudioApp>
    with WidgetsBindingObserver {
  late final BeatReactiveNotifier _beatNotifier;
  late final CrowdSyncNotifier _syncNotifier;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _beatNotifier = ref.read(beatReactiveProvider.notifier);
    _syncNotifier = ref.read(crowdSyncProvider.notifier);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      unawaited(_beatNotifier.pauseForLifecycle());
      unawaited(_syncNotifier.pauseForLifecycle());
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_beatNotifier.resumeFromLifecycle());
      unawaited(_syncNotifier.resumeFromLifecycle());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: buildStudioDarkTheme(),
      routerConfig: router,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
    );
  }
}
