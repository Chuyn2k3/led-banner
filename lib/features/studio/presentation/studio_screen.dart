import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:led_banner_studio/features/beat_reactive/presentation/beat_reactive_notifier.dart';
import 'package:led_banner_studio/features/beat_reactive/presentation/widgets/beat_fallback_bar.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/crowd_sync_notifier.dart';
import 'package:led_banner_studio/features/export/presentation/export_sheet.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/domain/synced_scroll_math.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/led_engine/presentation/optical_led_view.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';
import 'package:led_banner_studio/features/monetization/presentation/entitlement_notifier.dart';
import 'package:led_banner_studio/features/monetization/presentation/pro_unlock_sheet.dart';
import 'package:led_banner_studio/features/presets/presentation/presets_sheet.dart';
import 'package:led_banner_studio/features/studio/presentation/widgets/studio_control_card.dart';
import 'package:led_banner_studio/features/studio/presentation/widgets/studio_quick_strip.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/services/audio/audio_beat_gateway.dart';
import 'package:led_banner_studio/services/display/display_hardware_gateway.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

class StudioScreen extends ConsumerStatefulWidget {
  const StudioScreen({super.key});

  @override
  ConsumerState<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends ConsumerState<StudioScreen> {
  late final TextEditingController _textController;
  late final BeatReactiveNotifier _beatNotifier;
  late final CrowdSyncNotifier _syncNotifier;
  bool _isModalSheetOpen = false;

  @override
  void initState() {
    super.initState();
    _beatNotifier = ref.read(beatReactiveProvider.notifier);
    _syncNotifier = ref.read(crowdSyncProvider.notifier);
    _textController = TextEditingController(
      text: ref.read(bannerSessionProvider).activeText,
    );
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _syncTextController(String nextText) {
    if (_textController.text == nextText) return;
    _textController.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextText.length),
    );
  }

  Future<void> _openStage() async {
    FocusScope.of(context).unfocus();
    _syncNotifier.setQrDisplayPaused(true);
    try {
      await context.push('/stage');
    } finally {
      _syncNotifier.setQrDisplayPaused(false);
    }
  }

  Future<void> _openModalSheet(
    Future<void> Function(BuildContext) showSheet,
  ) async {
    if (_isModalSheetOpen) return;
    setState(() => _isModalSheetOpen = true);
    try {
      await showSheet(context);
    } finally {
      if (mounted) {
        setState(() => _isModalSheetOpen = false);
      }
    }
  }

  void _registerListeners() {
    ref
      ..listen<String>(
        bannerSessionProvider.select((c) => c.activeText),
        (_, next) => _syncTextController(next),
      )
      ..listen<bool>(
        bannerSessionProvider.select((c) => c.isBeatReactive),
        (prev, next) {
          if (prev != next) {
            if (next && ref.read(isFreeOnlyEditionProvider)) {
              return;
            }
            unawaited(_beatNotifier.setEnabled(next));
          }
        },
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final config = ref.watch(bannerSessionProvider);
    final beatSummary = ref.watch(
      beatReactiveProvider.select(
        (s) => (mode: s.mode, bpm: s.bpm, failure: s.failure),
      ),
    );
    final syncSummary = ref.watch(
      crowdSyncProvider.select(
        (s) => (isCalibrated: s.isCalibrated, slotIndex: s.slotIndex),
      ),
    );
    final shaders = ref.watch(shaderBundleProvider);
    final isLifetimePro =
        ref.watch(entitlementProvider.select((e) => e.isLifetimePro));
    final isDebugPro = ref.watch(debugUnlockAllProProvider);
    final isMonetizationEnabled = ref.watch(isMonetizationEnabledProvider);
    final isFreeOnlyEdition = ref.watch(isFreeOnlyEditionProvider);
    final isPro = ref.watch(isProEntitledProvider);
    final notifier = ref.read(bannerSessionProvider.notifier);
    final syncTiming = syncSummary.isCalibrated
        ? _syncNotifier.buildTimingForPlayback()
        : null;

    _registerListeners();
    final displayGateway = ref.read(displayHardwareGatewayProvider);

    return Scaffold(
      backgroundColor: theme.surfacePrimary,
      body: _StudioScrollBody(
        config: config,
        beatMode: beatSummary.mode,
        beatBpm: beatSummary.bpm,
        beatFailure: beatSummary.failure,
        shaders: shaders,
        syncTiming: syncTiming,
        isPreviewPaused: _isModalSheetOpen,
        isPro: isPro,
        isLifetimePro: isLifetimePro,
        isDebugPro: isDebugPro,
        isMonetizationEnabled: isMonetizationEnabled,
        isFreeOnlyEdition: isFreeOnlyEdition,
        textController: _textController,
        onTextChanged: notifier.updateActiveCueText,
        onClearText: () {
          _syncTextController('');
          notifier.updateActiveCueText('');
        },
        onCycleDistance: notifier.cycleDistancePreset,
        onToggleBeat: () {
          if (!config.isBeatReactive && !isPro) {
            unawaited(_openModalSheet(showProUnlockSheet));
            return;
          }
          notifier.toggleBeatReactive();
          unawaited(_beatNotifier.setEnabled(!config.isBeatReactive));
        },
        onToggleMirror: notifier.toggleMirror,
        onTapTempo: _beatNotifier.recordTapTempo,
        onOpenSettings: () => unawaited(displayGateway.openAppSettings()),
        onCueSelected: _syncTextController,
        onDisplayPressed: () => unawaited(_openStage()),
        onOpenPresets: () => unawaited(_openModalSheet(showPresetsSheet)),
        onOpenExport: () => unawaited(_openModalSheet(showExportSheet)),
        onOpenPro: () => unawaited(_openModalSheet(showProUnlockSheet)),
      ),
    );
  }
}

class _StudioScrollBody extends StatelessWidget {
  const _StudioScrollBody({
    required this.config,
    required this.beatMode,
    required this.beatBpm,
    required this.beatFailure,
    required this.shaders,
    required this.syncTiming,
    required this.isPreviewPaused,
    required this.isPro,
    required this.isLifetimePro,
    required this.isDebugPro,
    required this.isMonetizationEnabled,
    required this.isFreeOnlyEdition,
    required this.textController,
    required this.onTextChanged,
    required this.onClearText,
    required this.onCycleDistance,
    required this.onToggleBeat,
    required this.onToggleMirror,
    required this.onTapTempo,
    required this.onOpenSettings,
    required this.onCueSelected,
    required this.onDisplayPressed,
    required this.onOpenPresets,
    required this.onOpenExport,
    required this.onOpenPro,
  });

  final BannerConfig config;
  final BeatMode beatMode;
  final double beatBpm;
  final AudioBeatFailure? beatFailure;
  final ShaderBundle? shaders;
  final SyncScrollTiming? syncTiming;
  final bool isPreviewPaused;
  final bool isPro;
  final bool isLifetimePro;
  final bool isDebugPro;
  final bool isMonetizationEnabled;
  final bool isFreeOnlyEdition;
  final TextEditingController textController;
  final ValueChanged<String> onTextChanged;
  final VoidCallback onClearText;
  final VoidCallback onCycleDistance;
  final VoidCallback onToggleBeat;
  final VoidCallback onToggleMirror;
  final VoidCallback onTapTempo;
  final VoidCallback onOpenSettings;
  final ValueChanged<String> onCueSelected;
  final VoidCallback onDisplayPressed;
  final VoidCallback onOpenPresets;
  final VoidCallback onOpenExport;
  final VoidCallback onOpenPro;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.all(StudioTokens.spaceMd),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _StudioHeader(
                  currentCue: config.activeCueIndex + 1,
                  totalCues: config.cues.length,
                  isPro: isPro,
                  isLifetimePro: isLifetimePro,
                  isDebugPro: isDebugPro,
                  isMonetizationEnabled: isMonetizationEnabled,
                  isFreeOnlyEdition: isFreeOnlyEdition,
                  onOpenPresets: onOpenPresets,
                  onOpenExport: onOpenExport,
                  onOpenPro: onOpenPro,
                ),
                const SizedBox(height: StudioTokens.spaceMd),
                _StudioPreviewCard(
                  config: config,
                  shaders: shaders,
                  isPaused: isPreviewPaused,
                  syncTiming: syncTiming,
                ),
                const SizedBox(height: StudioTokens.spaceMd),
                _MessageComposerBar(
                  controller: textController,
                  onTextChanged: onTextChanged,
                  onClear: onClearText,
                  onDisplayPressed: onDisplayPressed,
                ),
                const SizedBox(height: StudioTokens.spaceMd),
                StudioQuickStrip(
                  distancePreset: config.distancePreset,
                  isBeatActive: config.isBeatReactive,
                  isMirrorActive: config.isMirrored,
                  showBeatToggle: !isFreeOnlyEdition,
                  onCycleDistance: onCycleDistance,
                  onToggleBeat: onToggleBeat,
                  onToggleMirror: onToggleMirror,
                ),
                if (!isFreeOnlyEdition &&
                    config.isBeatReactive &&
                    beatMode == BeatMode.tapTempoFallback) ...[
                  const SizedBox(height: StudioTokens.spaceSm),
                  BeatFallbackBar(
                    bpm: beatBpm,
                    failure: beatFailure,
                    onTapTempo: onTapTempo,
                    onOpenSettings: onOpenSettings,
                  ),
                ],
                const SizedBox(height: StudioTokens.spaceMd),
                StudioControlCard(
                  onCueSelected: onCueSelected,
                  onStartSyncedDisplay: onDisplayPressed,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StudioHeader extends StatelessWidget {
  const _StudioHeader({
    required this.currentCue,
    required this.totalCues,
    required this.isPro,
    required this.isLifetimePro,
    required this.isDebugPro,
    required this.isMonetizationEnabled,
    required this.isFreeOnlyEdition,
    required this.onOpenPresets,
    required this.onOpenExport,
    required this.onOpenPro,
  });

  final int currentCue;
  final int totalCues;
  final bool isPro;
  final bool isLifetimePro;
  final bool isDebugPro;
  final bool isMonetizationEnabled;
  final bool isFreeOnlyEdition;
  final VoidCallback onOpenPresets;
  final VoidCallback onOpenExport;
  final VoidCallback onOpenPro;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);
    final proLabel = !isMonetizationEnabled
        ? l10n.earlyAccessBadge
        : ((isLifetimePro || isDebugPro)
            ? l10n.proActiveBadge
            : (isPro ? l10n.pro24hActiveBadge : l10n.proBadge));

    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: StudioTokens.spaceSm,
        runSpacing: StudioTokens.spaceXs,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _BrandSquircleBadge(),
              const SizedBox(width: StudioTokens.spaceSm),
              Flexible(
                child: Text(
                  l10n.appTitle,
                  style: TextStyle(
                    color: theme.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
              ),
            ],
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: StudioTokens.spaceXs,
            runSpacing: StudioTokens.spaceXs,
            children: [
              if (totalCues > 1)
                _HeaderPill(
                  label: l10n.cueIndexBadge(currentCue, totalCues),
                  textColor: theme.textSecondary,
                  fillColor: theme.surfaceElevated,
                  borderColor: theme.borderHairline,
                ),
              _HeaderIconButton(
                icon: CupertinoIcons.square_grid_2x2,
                tooltip: l10n.presetsAction,
                onPressed: onOpenPresets,
              ),
              _HeaderIconButton(
                icon: CupertinoIcons.share,
                tooltip: l10n.exportAction,
                onPressed: onOpenExport,
              ),
              if (!isFreeOnlyEdition)
                _HeaderPill(
                  label: proLabel,
                  leadingIcon: CupertinoIcons.bolt_fill,
                  textColor: isPro ? theme.accentProFg : theme.accentPro,
                  fillColor: isPro ? theme.accentPro : theme.accentProTint,
                  borderColor: theme.accentPro,
                  shadows: isPro
                      ? StudioTokens.proGlowShadows
                      : StudioTokens.cardElevationShadows,
                  fontWeight: FontWeight.w800,
                  onTap: onOpenPro,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BrandSquircleBadge extends StatelessWidget {
  const _BrandSquircleBadge();

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.accentSurfaceTint,
        borderRadius: StudioTokens.radiusSm,
        border: Border.all(color: theme.accentSignal, width: 1.5),
        boxShadow: StudioTokens.primaryGlowShadows,
      ),
      child: SizedBox(
        width: 34,
        height: 34,
        child: ExcludeSemantics(
          child: Icon(
            CupertinoIcons.chevron_right_2,
            size: 16,
            color: theme.accentSignal,
          ),
        ),
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.surfaceElevated,
            borderRadius: StudioTokens.radiusSm,
            border: Border.all(color: theme.borderHairline),
            boxShadow: StudioTokens.cardElevationShadows,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: StudioTokens.radiusSm,
              onTap: onPressed,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: StudioTokens.minTapTarget,
                  minHeight: StudioTokens.minTapTarget,
                ),
                child: ExcludeSemantics(
                  child: Icon(icon, size: 19, color: theme.textPrimary),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderPill extends StatelessWidget {
  const _HeaderPill({
    required this.label,
    required this.textColor,
    required this.fillColor,
    required this.borderColor,
    this.leadingIcon,
    this.shadows = StudioTokens.cardElevationShadows,
    this.fontWeight = FontWeight.w500,
    this.onTap,
  });

  final String label;
  final Color textColor;
  final Color fillColor;
  final Color borderColor;
  final IconData? leadingIcon;
  final List<BoxShadow> shadows;
  final FontWeight fontWeight;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pillBody = ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: onTap != null ? StudioTokens.minTapTarget : 0,
        minHeight: onTap != null ? StudioTokens.minTapTarget : 0,
      ),
      child: Center(
        widthFactor: 1,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: StudioTokens.spaceMd,
            vertical: StudioTokens.spaceXs,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leadingIcon case final icon?) ...[
                Icon(icon, size: 13, color: textColor),
                const SizedBox(width: StudioTokens.spaceXs),
              ],
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 12,
                    fontWeight: fontWeight,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (onTap == null) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: fillColor,
          borderRadius: StudioTokens.radiusPill,
          border: Border.all(color: borderColor),
          boxShadow: shadows,
        ),
        child: pillBody,
      );
    }

    return Semantics(
      button: true,
      label: label,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fillColor,
          borderRadius: StudioTokens.radiusPill,
          border: Border.all(color: borderColor, width: 1.5),
          boxShadow: shadows,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const RoundedRectangleBorder(
              borderRadius: StudioTokens.radiusPill,
            ),
            onTap: onTap,
            child: ExcludeSemantics(child: pillBody),
          ),
        ),
      ),
    );
  }
}

class _StudioPreviewCard extends StatelessWidget {
  const _StudioPreviewCard({
    required this.config,
    required this.shaders,
    required this.isPaused,
    this.syncTiming,
  });

  final BannerConfig config;
  final ShaderBundle? shaders;
  final bool isPaused;
  final SyncScrollTiming? syncTiming;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surfaceElevated,
        borderRadius: StudioTokens.radiusXl,
        border: Border.all(color: theme.borderHairline, width: 1.5),
        boxShadow: StudioTokens.cardElevationShadows,
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(StudioTokens.spaceXs),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.canvasPureBlack,
            borderRadius: StudioTokens.radiusLg,
          ),
          child: ClipRRect(
            borderRadius: StudioTokens.radiusLg,
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: _StudioBeatLedView(
                config: config,
                shaders: shaders,
                isPaused: isPaused,
                syncTiming: syncTiming,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StudioBeatLedView extends ConsumerWidget {
  const _StudioBeatLedView({
    required this.config,
    required this.shaders,
    required this.isPaused,
    this.syncTiming,
  });

  final BannerConfig config;
  final ShaderBundle? shaders;
  final bool isPaused;
  final SyncScrollTiming? syncTiming;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tickersEnabled = TickerMode.of(context);
    final beatLevel = (tickersEnabled && config.isBeatReactive)
        ? ref.watch(beatReactiveProvider.select((s) => s.beatLevel))
        : 0.0;

    return OpticalLedView(
      config: config,
      shaderBundle: shaders,
      beatLevel: beatLevel,
      syncTiming: syncTiming,
      isPaused: isPaused,
    );
  }
}

class _MessageComposerBar extends StatelessWidget {
  const _MessageComposerBar({
    required this.controller,
    required this.onTextChanged,
    required this.onClear,
    required this.onDisplayPressed,
  });

  final TextEditingController controller;
  final ValueChanged<String> onTextChanged;
  final VoidCallback onClear;
  final VoidCallback onDisplayPressed;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final textField = _BannerTextField(
      controller: controller,
      onTextChanged: onTextChanged,
      onClear: onClear,
      onSubmitted: onDisplayPressed,
    );
    final displayButton = _DisplayActionButton(onPressed: onDisplayPressed);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surfaceElevated,
        borderRadius: StudioTokens.radiusLg,
        border: Border.all(color: theme.borderHairline),
        boxShadow: StudioTokens.cardElevationShadows,
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(StudioTokens.spaceXs),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final scaledText = MediaQuery.textScalerOf(context).scale(14);
            final useVertical = constraints.maxWidth < 330 || scaledText > 20;

            if (useVertical) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  textField,
                  const SizedBox(height: StudioTokens.spaceXs),
                  displayButton,
                ],
              );
            }

            return Row(
              children: [
                Expanded(child: textField),
                const SizedBox(width: StudioTokens.spaceXs),
                displayButton,
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BannerTextField extends StatelessWidget {
  const _BannerTextField({
    required this.controller,
    required this.onTextChanged,
    required this.onClear,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final ValueChanged<String> onTextChanged;
  final VoidCallback onClear;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);

    return TextField(
      controller: controller,
      onChanged: onTextChanged,
      onSubmitted: (_) => onSubmitted(),
      maxLength: BannerSessionNotifier.maxCueTextLength,
      buildCounter: (
        _, {
        required currentLength,
        required isFocused,
        maxLength,
      }) =>
          null,
      textInputAction: TextInputAction.go,
      style: TextStyle(
        color: theme.textPrimary,
        fontSize: 15,
        fontWeight: FontWeight.w500,
      ),
      cursorColor: theme.accentSignal,
      decoration: InputDecoration(
        hintText: l10n.messagePlaceholder,
        hintStyle: TextStyle(color: theme.textSecondary, fontSize: 15),
        filled: true,
        fillColor: theme.surfaceControl,
        contentPadding: const EdgeInsetsDirectional.symmetric(
          horizontal: StudioTokens.spaceMd,
          vertical: StudioTokens.spaceSm,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: StudioTokens.radiusMd,
          borderSide: BorderSide(color: theme.borderHairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: StudioTokens.radiusMd,
          borderSide: BorderSide(color: theme.borderActive, width: 1.5),
        ),
        suffixIcon: ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            if (value.text.isEmpty) return const SizedBox.shrink();
            return IconButton(
              tooltip: l10n.clearMessageTooltip,
              icon: Icon(
                CupertinoIcons.xmark_circle_fill,
                size: 18,
                color: theme.textSecondary,
              ),
              onPressed: onClear,
            );
          },
        ),
      ),
    );
  }
}

class _DisplayActionButton extends StatelessWidget {
  const _DisplayActionButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);

    return Semantics(
      button: true,
      label: l10n.displayAction,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          borderRadius: StudioTokens.radiusPill,
          boxShadow: StudioTokens.primaryGlowShadows,
        ),
        child: Material(
          color: theme.actionPrimaryBg,
          borderRadius: StudioTokens.radiusPill,
          child: InkWell(
            borderRadius: StudioTokens.radiusPill,
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: StudioTokens.minTapTarget,
                minWidth: StudioTokens.minTapTarget,
              ),
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: StudioTokens.spaceLg,
                  vertical: StudioTokens.spaceSm,
                ),
                child: ExcludeSemantics(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        CupertinoIcons.play_fill,
                        size: 15,
                        color: theme.actionPrimaryFg,
                      ),
                      const SizedBox(width: StudioTokens.spaceXs),
                      Flexible(
                        child: Text(
                          l10n.displayAction,
                          style: TextStyle(
                            color: theme.actionPrimaryFg,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
