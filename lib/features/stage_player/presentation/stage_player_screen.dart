import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/features/beat_reactive/presentation/beat_reactive_notifier.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_models.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/crowd_sync_notifier.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/domain/synced_scroll_math.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/led_engine/presentation/optical_led_view.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';
import 'package:led_banner_studio/features/stage_player/presentation/stage_player_notifier.dart';
import 'package:led_banner_studio/features/stage_player/presentation/touch_lock_controller.dart';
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
  late final CrowdSyncNotifier _syncNotifier;
  bool _isForeground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _displayGateway = ref.read(displayHardwareGatewayProvider);
    _stagePlayerNotifier = ref.read(stagePlayerProvider.notifier);
    _syncNotifier = ref.read(crowdSyncProvider.notifier);
    _syncHardwareInputs(
      cueCount: ref.read(bannerSessionProvider).cues.length,
    );
    unawaited(_displayGateway.enterStageFullscreen());
  }

  void _syncHardwareInputs({required int cueCount}) {
    if (_isForeground && cueCount > 1) {
      _stagePlayerNotifier.attachHardwareInputs();
    } else {
      _stagePlayerNotifier.detachHardwareInputs();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _isForeground = false;
      _stagePlayerNotifier.detachHardwareInputs();
      unawaited(_displayGateway.restoreNormalDisplay());
    } else if (state == AppLifecycleState.resumed) {
      _isForeground = true;
      _syncHardwareInputs(
        cueCount: ref.read(bannerSessionProvider).cues.length,
      );
      unawaited(_displayGateway.enterStageFullscreen());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stagePlayerNotifier
      ..cancelTimers()
      ..detachHardwareInputs();
    unawaited(_displayGateway.restoreNormalDisplay());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);
    final config = ref.watch(bannerSessionProvider);
    final lockState = ref.watch(stagePlayerProvider);
    ref.listen<int>(
      bannerSessionProvider.select((c) => c.cues.length),
      (_, nextCount) => _syncHardwareInputs(cueCount: nextCount),
    );
    final syncSummary = ref.watch(
      crowdSyncProvider.select(
        (s) => (
          role: s.role,
          isCalibrated: s.isCalibrated,
          slotIndex: s.slotIndex,
          totalSlots: s.totalSlots,
          clockOffsetMs: s.clockOffsetMs,
          sessionStartHostMs: s.sessionStartHostMs,
        ),
      ),
    );
    final shaders = ref.watch(shaderBundleProvider);
    final stageNotifier = ref.read(stagePlayerProvider.notifier);
    final sessionNotifier = ref.read(bannerSessionProvider.notifier);
    final syncTiming = syncSummary.isCalibrated
        ? _syncNotifier.buildTimingForPlayback()
        : null;
    final syncBadgeLabel =
        syncSummary.role != CrowdSyncRole.idle && syncSummary.isCalibrated
            ? l10n.syncSlotBadge(
                syncSummary.slotIndex + 1,
                syncSummary.totalSlots,
              )
            : null;

    return PopScope(
      canPop: !lockState.isLocked,
      child: Scaffold(
        backgroundColor: theme.canvasPureBlack,
        body: _StageSurface(
          config: config,
          lockState: lockState,
          shaders: shaders,
          syncTiming: syncTiming,
          syncBadgeLabel: syncBadgeLabel,
          onLockedTap: stageNotifier.onLockedSurfaceTap,
          onUnlockedTap: stageNotifier.registerUnlockedInteraction,
          onBeginUnlockHold: stageNotifier.beginUnlockHold,
          onCancelUnlockHold: stageNotifier.cancelUnlockHold,
          onPreviousCue: () {
            sessionNotifier.previousCue();
            stageNotifier.registerUnlockedInteraction();
          },
          onNextCue: () {
            sessionNotifier.nextCue();
            stageNotifier.registerUnlockedInteraction();
          },
          onLockNow: stageNotifier.lockNow,
          onExit: () => Navigator.of(context).maybePop(),
        ),
      ),
    );
  }
}

class _StageSurface extends StatelessWidget {
  const _StageSurface({
    required this.config,
    required this.lockState,
    required this.shaders,
    required this.syncTiming,
    required this.syncBadgeLabel,
    required this.onLockedTap,
    required this.onUnlockedTap,
    required this.onBeginUnlockHold,
    required this.onCancelUnlockHold,
    required this.onPreviousCue,
    required this.onNextCue,
    required this.onLockNow,
    required this.onExit,
  });

  final BannerConfig config;
  final TouchLockState lockState;
  final ShaderBundle? shaders;
  final SyncScrollTiming? syncTiming;
  final String? syncBadgeLabel;
  final VoidCallback onLockedTap;
  final VoidCallback onUnlockedTap;
  final VoidCallback onBeginUnlockHold;
  final VoidCallback onCancelUnlockHold;
  final VoidCallback onPreviousCue;
  final VoidCallback onNextCue;
  final VoidCallback onLockNow;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: lockState.isLocked ? onLockedTap : onUnlockedTap,
      onTapDown: lockState.isLocked ? (_) => onBeginUnlockHold() : null,
      onTapUp: lockState.isLocked ? (_) => onCancelUnlockHold() : null,
      onTapCancel: lockState.isLocked ? onCancelUnlockHold : null,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _StageBeatLedView(
            config: config,
            shaders: shaders,
            syncTiming: syncTiming,
          ),
          if (!lockState.isLocked)
            _UnlockedStageHud(
              currentCue: config.activeCueIndex + 1,
              totalCues: config.cues.length,
              syncBadgeLabel: syncBadgeLabel,
              onPrevious: onPreviousCue,
              onNext: onNextCue,
              onLockNow: onLockNow,
              onExit: onExit,
            ),
          if (lockState.isLocked &&
              (lockState.showHint || lockState.holdProgress > 0))
            _LockedUnlockOverlay(
              label: l10n.holdToUnlockHint,
              progress: lockState.holdProgress,
            ),
        ],
      ),
    );
  }
}

class _StageBeatLedView extends ConsumerWidget {
  const _StageBeatLedView({
    required this.config,
    required this.shaders,
    this.syncTiming,
  });

  final BannerConfig config;
  final ShaderBundle? shaders;
  final SyncScrollTiming? syncTiming;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final beatLevel = config.isBeatReactive
        ? ref.watch(beatReactiveProvider.select((s) => s.beatLevel))
        : 0.0;

    return OpticalLedView(
      config: config,
      shaderBundle: shaders,
      beatLevel: beatLevel,
      syncTiming: syncTiming,
    );
  }
}

class _LockedUnlockOverlay extends StatelessWidget {
  const _LockedUnlockOverlay({
    required this.label,
    required this.progress,
  });

  final String label;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.bottomEnd,
      child: Padding(
        padding: const EdgeInsetsDirectional.all(StudioTokens.spaceLg),
        child: _HoldUnlockPill(label: label, progress: progress),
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
    this.syncBadgeLabel,
  });

  final int currentCue;
  final int totalCues;
  final String? syncBadgeLabel;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onLockNow;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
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
                Flexible(
                  child: Wrap(
                    spacing: StudioTokens.spaceXs,
                    runSpacing: StudioTokens.spaceXs,
                    children: [
                      if (totalCues > 1)
                        _HudStatusPill(
                          label: l10n.cueIndexBadge(currentCue, totalCues),
                        ),
                      if (syncBadgeLabel case final badgeLabel?)
                        _HudStatusPill(label: badgeLabel),
                    ],
                  ),
                ),
                const SizedBox(width: StudioTokens.spaceSm),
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

class _HudStatusPill extends StatelessWidget {
  const _HudStatusPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return DecoratedBox(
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
          label,
          style: TextStyle(
            color: theme.textPrimary,
            fontSize: 13,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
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
              child: ExcludeSemantics(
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
