import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

class StudioQuickStrip extends StatelessWidget {
  const StudioQuickStrip({
    required this.distancePreset,
    required this.isBeatActive,
    required this.isMirrorActive,
    required this.onCycleDistance,
    required this.onToggleBeat,
    required this.onToggleMirror,
    this.showBeatToggle = true,
    super.key,
  });

  final DistancePreset distancePreset;
  final bool isBeatActive;
  final bool isMirrorActive;
  final VoidCallback onCycleDistance;
  final VoidCallback onToggleBeat;
  final VoidCallback onToggleMirror;
  final bool showBeatToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final distanceLabel = switch (distancePreset) {
      DistancePreset.near3m => l10n.distanceNear,
      DistancePreset.medium15m => l10n.distanceMedium,
      DistancePreset.far40m => l10n.distanceFar,
      DistancePreset.custom => l10n.distanceCustom,
    };

    return Wrap(
      spacing: StudioTokens.spaceSm,
      runSpacing: StudioTokens.spaceXs,
      children: [
        _QuickPill(
          icon: CupertinoIcons.viewfinder,
          label: distanceLabel,
          isSelected: true,
          onTap: onCycleDistance,
        ),
        if (showBeatToggle)
          _QuickPill(
            icon: CupertinoIcons.waveform,
            label: l10n.beatToggle,
            isSelected: isBeatActive,
            onTap: onToggleBeat,
          ),
        _QuickPill(
          icon: CupertinoIcons.arrow_left_right,
          label: l10n.mirrorToggle,
          isSelected: isMirrorActive,
          onTap: onToggleMirror,
        ),
      ],
    );
  }
}

class _QuickPill extends StatelessWidget {
  const _QuickPill({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);

    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          borderRadius: StudioTokens.radiusPill,
          boxShadow: StudioTokens.cardElevationShadows,
        ),
        child: Material(
          color: isSelected ? theme.accentSurfaceTint : theme.surfaceElevated,
          shape: RoundedRectangleBorder(
            borderRadius: StudioTokens.radiusPill,
            side: BorderSide(
              color: isSelected ? theme.borderActive : theme.borderHairline,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: StudioTokens.radiusPill,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: StudioTokens.minTapTarget,
                minHeight: StudioTokens.minTapTarget,
              ),
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: StudioTokens.spaceMd,
                ),
                child: ExcludeSemantics(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        icon,
                        size: 15,
                        color: isSelected
                            ? theme.accentSignal
                            : theme.textSecondary,
                      ),
                      const SizedBox(width: StudioTokens.spaceXs),
                      Flexible(
                        child: Text(
                          label,
                          style: TextStyle(
                            color: isSelected
                                ? theme.textPrimary
                                : theme.textSecondary,
                            fontSize: 13,
                            fontWeight:
                                isSelected ? FontWeight.w700 : FontWeight.w500,
                            fontFeatures: const [FontFeature.tabularFigures()],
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
