import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/features/export/presentation/video_export_notifier.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';
import 'package:led_banner_studio/features/monetization/presentation/entitlement_notifier.dart';
import 'package:led_banner_studio/features/monetization/presentation/pro_unlock_sheet.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/services/export/video_export_gateway.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

/// Opens the Locket dark studio modal sheet for hardware MP4 video export.
Future<void> showExportSheet(BuildContext context) {
  final theme = StudioThemeExtension.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: theme.surfaceElevated,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.only(
        topLeft: StudioTokens.radiusXl.topLeft,
        topRight: StudioTokens.radiusXl.topRight,
      ),
    ),
    builder: (context) => const ExportSheet(),
  );
}

/// Modal sheet for selecting resolution, exporting MP4 video, and sharing.
class ExportSheet extends ConsumerStatefulWidget {
  const ExportSheet({super.key});

  @override
  ConsumerState<ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends ConsumerState<ExportSheet> {
  VideoExportFailure? _shareFailure;
  bool _isSharing = false;

  Future<void> _startExport({required bool isPro}) async {
    setState(() => _shareFailure = null);
    final config = ref.read(bannerSessionProvider);
    final shaders = ref.read(shaderBundleProvider);
    final exportState = ref.read(videoExportProvider);
    final resolution =
        isPro ? exportState.resolution : VideoExportResolution.hd720p;

    final _ = await ref.read(videoExportProvider.notifier).exportBanner(
          config: config,
          resolution: resolution,
          isPro: isPro,
          shaders: shaders,
        );
  }

  Future<void> _shareVideo() async {
    if (_isSharing) return;
    setState(() {
      _isSharing = true;
      _shareFailure = null;
    });
    final result =
        await ref.read(videoExportProvider.notifier).shareExportedVideo();
    if (!mounted) return;
    setState(() {
      _isSharing = false;
      if (result case Err(:final failure)) {
        _shareFailure = failure;
      }
    });
  }

  String _localizeFailure(AppLocalizations l10n, VideoExportFailure failure) {
    return switch (failure) {
      ExportStorageInsufficient() => l10n.exportStorageInsufficientError,
      ExportCancelled() => l10n.exportCancelledNotice,
      ExportEncoderUnavailable() => l10n.exportEncoderUnavailableError,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final exportState = ref.watch(videoExportProvider);
    final exportNotifier = ref.read(videoExportProvider.notifier);
    final isPro = ref.watch(isProEntitledProvider);
    final isMonetizationEnabled = ref.watch(isMonetizationEnabledProvider);
    final isFreeOnlyEdition = ref.watch(isFreeOnlyEditionProvider);
    final selectedResolution =
        isPro ? exportState.resolution : VideoExportResolution.hd720p;
    final activeFailure = _shareFailure ?? exportState.failure;
    final failureMessage =
        activeFailure != null ? _localizeFailure(l10n, activeFailure) : null;
    final maxHeight =
        math.min<double>(540, MediaQuery.sizeOf(context).height * 0.85);

    return SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 680, maxHeight: maxHeight),
          child: SingleChildScrollView(
            padding: const EdgeInsetsDirectional.all(StudioTokens.spaceMd),
            child: _ExportSheetBody(
              exportState: exportState,
              selectedResolution: selectedResolution,
              isPro: isPro,
              isMonetizationEnabled: isMonetizationEnabled,
              isFreeOnlyEdition: isFreeOnlyEdition,
              isSharing: _isSharing,
              failureMessage: failureMessage,
              onClose: () => Navigator.of(context).pop(),
              onSelect720p: () {
                setState(() => _shareFailure = null);
                exportNotifier.selectResolution(VideoExportResolution.hd720p);
              },
              onSelect1080p: () {
                if (!isPro) {
                  unawaited(showProUnlockSheet(context));
                  return;
                }
                setState(() => _shareFailure = null);
                exportNotifier
                    .selectResolution(VideoExportResolution.fullHd1080p);
              },
              onStartExport: () => unawaited(_startExport(isPro: isPro)),
              onCancelExport: () => unawaited(exportNotifier.cancelExport()),
              onShareVideo: () => unawaited(_shareVideo()),
            ),
          ),
        ),
      ),
    );
  }
}

class _ExportSheetBody extends StatelessWidget {
  const _ExportSheetBody({
    required this.exportState,
    required this.selectedResolution,
    required this.isPro,
    required this.isMonetizationEnabled,
    required this.isFreeOnlyEdition,
    required this.isSharing,
    required this.failureMessage,
    required this.onClose,
    required this.onSelect720p,
    required this.onSelect1080p,
    required this.onStartExport,
    required this.onCancelExport,
    required this.onShareVideo,
  });

  final VideoExportState exportState;
  final VideoExportResolution selectedResolution;
  final bool isPro;
  final bool isMonetizationEnabled;
  final bool isFreeOnlyEdition;
  final bool isSharing;
  final String? failureMessage;
  final VoidCallback onClose;
  final VoidCallback onSelect720p;
  final VoidCallback onSelect1080p;
  final VoidCallback onStartExport;
  final VoidCallback onCancelExport;
  final VoidCallback onShareVideo;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isExporting = exportState.phase == VideoExportPhase.exporting;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SheetDragHandle(),
        const SizedBox(height: StudioTokens.spaceSm),
        _ExportHeader(title: l10n.exportTitle, onClose: onClose),
        const SizedBox(height: StudioTokens.spaceSm),
        if (!isExporting) ...[
          _ResolutionTile(
            label: isMonetizationEnabled
                ? l10n.resolution720pFree
                : l10n.resolution720p,
            isSelected: selectedResolution == VideoExportResolution.hd720p,
            onTap: onSelect720p,
          ),
          if (!isFreeOnlyEdition) ...[
            const SizedBox(height: StudioTokens.spaceXs),
            _ResolutionTile(
              label: isMonetizationEnabled
                  ? l10n.resolution1080pPro
                  : l10n.resolution1080p,
              trailingBadge: isPro ? null : l10n.proBadge,
              isSelected:
                  selectedResolution == VideoExportResolution.fullHd1080p,
              onTap: onSelect1080p,
            ),
          ],
          const SizedBox(height: StudioTokens.spaceMd),
        ],
        if (failureMessage != null) ...[
          _ExportNoticeBanner(
            icon: CupertinoIcons.exclamationmark_circle,
            label: failureMessage ?? '',
            isSuccess: false,
          ),
          const SizedBox(height: StudioTokens.spaceSm),
        ],
        _ExportPhaseSection(
          exportState: exportState,
          isSharing: isSharing,
          hasError: failureMessage != null,
          onStartExport: onStartExport,
          onCancelExport: onCancelExport,
          onShareVideo: onShareVideo,
        ),
      ],
    );
  }
}

class _SheetDragHandle extends StatelessWidget {
  const _SheetDragHandle();

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return Center(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.borderActive.withAlpha(115),
          borderRadius: StudioTokens.radiusPill,
        ),
        child: const SizedBox(width: 40, height: 4),
      ),
    );
  }
}

class _ExportHeader extends StatelessWidget {
  const _ExportHeader({required this.title, required this.onClose});

  final String title;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: theme.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
        ),
        IconButton(
          tooltip: l10n.closeAction,
          constraints: const BoxConstraints(
            minWidth: StudioTokens.minTapTarget,
            minHeight: StudioTokens.minTapTarget,
          ),
          icon: Icon(CupertinoIcons.xmark, color: theme.textSecondary),
          onPressed: onClose,
        ),
      ],
    );
  }
}

class _ResolutionTile extends StatelessWidget {
  const _ResolutionTile({
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.trailingBadge,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final String? trailingBadge;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final semanticLabel =
        trailingBadge == null ? label : '$label $trailingBadge';

    return Semantics(
      button: true,
      selected: isSelected,
      label: semanticLabel,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          borderRadius: StudioTokens.radiusMd,
          boxShadow: StudioTokens.cardElevationShadows,
        ),
        child: Material(
          color: isSelected ? theme.accentSurfaceTint : theme.surfaceControl,
          shape: RoundedRectangleBorder(
            borderRadius: StudioTokens.radiusMd,
            side: BorderSide(
              color: isSelected ? theme.borderActive : theme.borderHairline,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: StudioTokens.radiusMd,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: StudioTokens.minTapTarget,
                minHeight: StudioTokens.minTapTarget,
              ),
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: StudioTokens.spaceMd,
                  vertical: StudioTokens.spaceSm,
                ),
                child: ExcludeSemantics(
                  child: Row(
                    children: [
                      Icon(
                        isSelected
                            ? CupertinoIcons.checkmark_circle_fill
                            : CupertinoIcons.circle,
                        size: 16,
                        color: isSelected
                            ? theme.accentSignal
                            : theme.textSecondary,
                      ),
                      const SizedBox(width: StudioTokens.spaceSm),
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            color: isSelected
                                ? theme.textPrimary
                                : theme.textSecondary,
                            fontSize: 14,
                            fontWeight:
                                isSelected ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ),
                      if (trailingBadge case final badge?)
                        _ProBadgePill(label: badge),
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

class _ProBadgePill extends StatelessWidget {
  const _ProBadgePill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.accentProTint,
        borderRadius: StudioTokens.radiusPill,
        border: Border.all(color: theme.accentPro),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: StudioTokens.spaceXs,
          vertical: 2,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: theme.accentPro,
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _ExportPhaseSection extends StatelessWidget {
  const _ExportPhaseSection({
    required this.exportState,
    required this.isSharing,
    required this.hasError,
    required this.onStartExport,
    required this.onCancelExport,
    required this.onShareVideo,
  });

  final VideoExportState exportState;
  final bool isSharing;
  final bool hasError;
  final VoidCallback onStartExport;
  final VoidCallback onCancelExport;
  final VoidCallback onShareVideo;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return switch (exportState.phase) {
      VideoExportPhase.exporting => _ExportingProgressView(
          progress: exportState.progress,
          onCancelExport: onCancelExport,
        ),
      VideoExportPhase.completed => _ExportCompletedView(
          isSharing: isSharing,
          showSuccessBanner: !hasError,
          onShareVideo: onShareVideo,
          onStartExport: onStartExport,
        ),
      VideoExportPhase.cancelled => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ExportNoticeBanner(
              icon: CupertinoIcons.info_circle,
              label: l10n.exportCancelledNotice,
              isSuccess: false,
            ),
            const SizedBox(height: StudioTokens.spaceSm),
            _ExportActionButton(
              icon: CupertinoIcons.film,
              label: l10n.exportAction,
              isPrimary: true,
              onPressed: onStartExport,
            ),
          ],
        ),
      VideoExportPhase.idle || VideoExportPhase.failed => _ExportActionButton(
          icon: CupertinoIcons.film,
          label: l10n.exportAction,
          isPrimary: true,
          onPressed: onStartExport,
        ),
    };
  }
}

class _ExportingProgressView extends StatelessWidget {
  const _ExportingProgressView({
    required this.progress,
    required this.onCancelExport,
  });

  final double progress;
  final VoidCallback onCancelExport;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);
    final percent = (progress * 100).round().clamp(0, 100);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.exportingProgress(percent),
          style: TextStyle(
            color: theme.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: StudioTokens.spaceSm),
        ClipRRect(
          borderRadius: StudioTokens.radiusPill,
          child: LinearProgressIndicator(
            value: progress.clamp(0.0, 1.0),
            minHeight: 6,
            backgroundColor: theme.surfaceControl,
            color: theme.accentSignal,
          ),
        ),
        const SizedBox(height: StudioTokens.spaceMd),
        _ExportActionButton(
          icon: CupertinoIcons.xmark,
          label: l10n.cancelAction,
          isPrimary: false,
          onPressed: onCancelExport,
        ),
      ],
    );
  }
}

class _ExportCompletedView extends StatelessWidget {
  const _ExportCompletedView({
    required this.isSharing,
    required this.showSuccessBanner,
    required this.onShareVideo,
    required this.onStartExport,
  });

  final bool isSharing;
  final bool showSuccessBanner;
  final VoidCallback onShareVideo;
  final VoidCallback onStartExport;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showSuccessBanner) ...[
          _ExportNoticeBanner(
            icon: CupertinoIcons.checkmark_circle_fill,
            label: l10n.exportCompleted,
            isSuccess: true,
          ),
          const SizedBox(height: StudioTokens.spaceSm),
        ],
        _ExportActionButton(
          icon: CupertinoIcons.share,
          label: l10n.shareVideoAction,
          isPrimary: true,
          isEnabled: !isSharing,
          onPressed: onShareVideo,
        ),
        const SizedBox(height: StudioTokens.spaceSm),
        _ExportActionButton(
          icon: CupertinoIcons.film,
          label: l10n.exportAction,
          isPrimary: false,
          onPressed: onStartExport,
        ),
      ],
    );
  }
}

class _ExportNoticeBanner extends StatelessWidget {
  const _ExportNoticeBanner({
    required this.icon,
    required this.label,
    required this.isSuccess,
  });

  final IconData icon;
  final String label;
  final bool isSuccess;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: isSuccess ? theme.accentSurfaceTint : theme.surfaceControl,
        borderRadius: StudioTokens.radiusMd,
        border: Border.all(
          color: isSuccess ? theme.accentSignal : theme.borderActive,
        ),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: StudioTokens.spaceMd,
          vertical: StudioTokens.spaceSm,
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: isSuccess ? theme.accentSignal : theme.textPrimary,
            ),
            const SizedBox(width: StudioTokens.spaceSm),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: theme.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExportActionButton extends StatelessWidget {
  const _ExportActionButton({
    required this.icon,
    required this.label,
    required this.isPrimary,
    required this.onPressed,
    this.isEnabled = true,
  });

  final IconData icon;
  final String label;
  final bool isPrimary;
  final VoidCallback onPressed;
  final bool isEnabled;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final bgColor = isPrimary ? theme.actionPrimaryBg : theme.surfaceControl;
    final fgColor = isPrimary ? theme.actionPrimaryFg : theme.textPrimary;
    final radius = isPrimary ? StudioTokens.radiusPill : StudioTokens.radiusMd;

    return Semantics(
      button: true,
      enabled: isEnabled,
      label: label,
      child: Opacity(
        opacity: isEnabled ? 1.0 : 0.5,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: isPrimary
                ? StudioTokens.primaryGlowShadows
                : StudioTokens.cardElevationShadows,
          ),
          child: Material(
            color: bgColor,
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: isPrimary
                  ? BorderSide.none
                  : BorderSide(color: theme.borderHairline),
            ),
            child: InkWell(
              borderRadius: radius,
              onTap: isEnabled ? onPressed : null,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: StudioTokens.minTapTarget,
                  minHeight: StudioTokens.minTapTarget,
                ),
                child: Padding(
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: StudioTokens.spaceMd,
                    vertical: StudioTokens.spaceSm,
                  ),
                  child: ExcludeSemantics(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon, size: 16, color: fgColor),
                        const SizedBox(width: StudioTokens.spaceXs),
                        Flexible(
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: fgColor,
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
      ),
    );
  }
}
