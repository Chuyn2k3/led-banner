import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:led_banner_studio/features/stage_player/presentation/stage_player_screen.dart';
import 'package:led_banner_studio/features/studio/presentation/studio_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const StudioScreen(),
      ),
      GoRoute(
        path: '/stage',
        builder: (context, state) => const StagePlayerScreen(),
      ),
    ],
  );
});
