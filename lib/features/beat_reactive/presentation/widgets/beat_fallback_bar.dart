import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/services/audio/audio_beat_gateway.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

class BeatFallbackBar extends StatelessWidget {
  const BeatFallbackBar({
    required this.bpm,
    required this.onTapTempo,
    this.failure,
    this.onOpenSettings,
    super.key,
  });

  final double bpm;
  final VoidCallback onTapTempo;
  final AudioBeatFailure? failure;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);

    final isPermissionDenied = failure is MicPermissionDenied;
    final notice = isPermissionDenied
        ? l10n.beatMicPermissionNotice
        : l10n.beatFallbackNotice;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surfaceElevated,
        borderRadius: StudioTokens.radiusLg,
        border: Border.all(color: theme.borderHairline),
        boxShadow: StudioTokens.cardElevationShadows,
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: StudioTokens.spaceMd,
          vertical: StudioTokens.spaceSm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  isPermissionDenied
                      ? CupertinoIcons.mic_slash_fill
                      : CupertinoIcons.waveform,
                  size: 16,
                  color: theme.accentSignal,
                ),
                const SizedBox(width: StudioTokens.spaceSm),
                Expanded(
                  child: Text(
                    notice,
                    style: TextStyle(
                      color: theme.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: StudioTokens.spaceXs),
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: StudioTokens.spaceSm,
              runSpacing: StudioTokens.spaceXs,
              children: [
                Text(
                  l10n.bpmReadout(bpm.round()),
                  style: TextStyle(
                    color: theme.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                _TapTempoButton(
                  label: l10n.tapTempoAction,
                  isPrimary: true,
                  onTap: onTapTempo,
                ),
                if (isPermissionDenied)
                  if (onOpenSettings case final openSettings?)
                    _TapTempoButton(
                      label: l10n.openSettingsAction,
                      isPrimary: false,
                      onTap: openSettings,
                    ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TapTempoButton extends StatelessWidget {
  const _TapTempoButton({
    required this.label,
    required this.isPrimary,
    required this.onTap,
  });

  final String label;
  final bool isPrimary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final bgColor = isPrimary ? theme.actionPrimaryBg : theme.surfaceControl;
    final fgColor = isPrimary ? theme.actionPrimaryFg : theme.textPrimary;

    return Semantics(
      button: true,
      label: label,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: StudioTokens.radiusPill,
          boxShadow: isPrimary
              ? StudioTokens.primaryGlowShadows
              : StudioTokens.cardElevationShadows,
        ),
        child: Material(
          color: bgColor,
          shape: RoundedRectangleBorder(
            borderRadius: StudioTokens.radiusPill,
            side: isPrimary
                ? BorderSide.none
                : BorderSide(color: theme.borderHairline),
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
                  child: Center(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: fgColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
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
