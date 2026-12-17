import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/led_engine/presentation/optical_led_view.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';
import 'package:led_banner_studio/features/stage_player/presentation/stage_player_notifier.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/services/display/display_hardware_gateway.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

class StagePlayerScreen extends ConsumerStatefulWidget {
  const StagePlayerScreen({super.key});

  @override
  ConsumerState<StagePlayerScreen> createState() => _StagePlayerScreenState();
}

class _StagePlayerScreenState extends ConsumerState<StagePlayerScreen>
    with WidgetsBindingObserver {
  late final DisplayHardwareGateway _displayGateway;
  late final StagePlayerNotifier _stagePlayerNotifier;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _displayGateway = ref.read(displayHardwareGatewayProvider);
    _stagePlayerNotifier = ref.read(stagePlayerProvider.notifier);
    unawaited(_displayGateway.enterStageFullscreen());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(_displayGateway.restoreNormalDisplay());
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_displayGateway.enterStageFullscreen());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stagePlayerNotifier.cancelTimers();
    unawaited(_displayGateway.restoreNormalDisplay());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);
    final config = ref.watch(bannerSessionProvider);
    final lockState = ref.watch(stagePlayerProvider);
    final shaders = ref.watch(shaderBundleProvider);

    return PopScope(
      canPop: !lockState.isLocked,
      child: Scaffold(
        backgroundColor: theme.canvasPureBlack,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (lockState.isLocked) {
              ref.read(stagePlayerProvider.notifier).onLockedSurfaceTap();
            } else {
              ref
                  .read(stagePlayerProvider.notifier)
                  .registerUnlockedInteraction();
            }
          },
          onTapDown: lockState.isLocked
              ? (_) => ref.read(stagePlayerProvider.notifier).beginUnlockHold()
              : null,
          onTapUp: lockState.isLocked
              ? (_) => ref.read(stagePlayerProvider.notifier).cancelUnlockHold()
              : null,
          onTapCancel: lockState.isLocked
              ? () => ref.read(stagePlayerProvider.notifier).cancelUnlockHold()
              : null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              OpticalLedView(
                config: config,
                shaderBundle: shaders,
              ),
              if (!lockState.isLocked)
                _UnlockedStageHud(
                  currentCue: config.activeCueIndex + 1,
                  totalCues: config.cues.length,
                  onPrevious: () {
                    ref.read(bannerSessionProvider.notifier).previousCue();
                    ref
                        .read(stagePlayerProvider.notifier)
                        .registerUnlockedInteraction();
                  },
                  onNext: () {
                    ref.read(bannerSessionProvider.notifier).nextCue();
                    ref
                        .read(stagePlayerProvider.notifier)
                        .registerUnlockedInteraction();
                  },
                  onLockNow: () =>
                      ref.read(stagePlayerProvider.notifier).lockNow(),
                  onExit: () => Navigator.of(context).maybePop(),
                ),
              if (lockState.isLocked &&
                  (lockState.showHint || lockState.holdProgress > 0))
                Align(
                  alignment: AlignmentDirectional.bottomEnd,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.all(
                      StudioTokens.spaceLg,
                    ),
                    child: _HoldUnlockPill(
                      label: l10n.holdToUnlockHint,
                      progress: lockState.holdProgress,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UnlockedStageHud extends StatelessWidget {
  const _UnlockedStageHud({
    required this.currentCue,
    required this.totalCues,
    required this.onPrevious,
    required this.onNext,
    required this.onLockNow,
    required this.onExit,
  });

  final int currentCue;
  final int totalCues;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onLockNow;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(StudioTokens.spaceMd),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (totalCues > 1)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: theme.surfaceElevated,
                      borderRadius: StudioTokens.radiusPill,
                      border: Border.all(color: theme.borderHairline),
                    ),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: StudioTokens.spaceMd,
                        vertical: StudioTokens.spaceXs,
                      ),
                      child: Text(
                        l10n.cueIndexBadge(currentCue, totalCues),
                        style: TextStyle(
                          color: theme.textPrimary,
                          fontSize: 13,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  )
                else
                  const SizedBox.shrink(),
                Row(
                  children: [
                    _HudButton(
                      icon: CupertinoIcons.lock,
                      label: l10n.lockNowAction,
                      onPressed: onLockNow,
                    ),
                    const SizedBox(width: StudioTokens.spaceSm),
                    _HudButton(
                      icon: CupertinoIcons.xmark,
                      label: l10n.exitStageAction,
                      onPressed: onExit,
                    ),
                  ],
                ),
              ],
            ),
            if (totalCues > 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _HudButton(
                    icon: CupertinoIcons.chevron_back,
                    label: l10n.prevCueAction,
                    onPressed: onPrevious,
                  ),
                  const SizedBox(width: StudioTokens.spaceMd),
                  _HudButton(
                    icon: CupertinoIcons.chevron_forward,
                    label: l10n.nextCueAction,
                    onPressed: onNext,
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _HudButton extends StatelessWidget {
  const _HudButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: theme.surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: StudioTokens.radiusPill,
          side: BorderSide(color: theme.borderHairline),
        ),
        child: InkWell(
          customBorder: const RoundedRectangleBorder(
            borderRadius: StudioTokens.radiusPill,
          ),
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: StudioTokens.minTapTarget,
              minWidth: StudioTokens.minTapTarget,
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: StudioTokens.spaceMd,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: theme.textPrimary),
                  const SizedBox(width: StudioTokens.spaceXs),
                  Text(
                    label,
                    style: TextStyle(
                      color: theme.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HoldUnlockPill extends StatelessWidget {
  const _HoldUnlockPill({
    required this.label,
    required this.progress,
  });

  final String label;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surfaceElevated,
        borderRadius: StudioTokens.radiusPill,
        border: Border.all(color: theme.borderActive),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: StudioTokens.spaceMd,
          vertical: StudioTokens.spaceSm,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                value: progress > 0 ? progress : null,
                strokeWidth: 2,
                color: theme.textPrimary,
              ),
            ),
            const SizedBox(width: StudioTokens.spaceSm),
            Text(
              label,
              style: TextStyle(
                color: theme.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
