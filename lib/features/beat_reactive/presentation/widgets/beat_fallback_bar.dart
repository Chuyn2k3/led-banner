import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

class BeatFallbackBar extends StatelessWidget {
  const BeatFallbackBar({
    required this.bpm,
    required this.onTapTempo,
    super.key,
  });

  final double bpm;
  final VoidCallback onTapTempo;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surfaceElevated,
        borderRadius: StudioTokens.radiusMd,
        border: Border.all(color: theme.borderHairline),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: StudioTokens.spaceMd,
          vertical: StudioTokens.spaceSm,
        ),
        child: Row(
          children: [
            Icon(
              CupertinoIcons.waveform,
              size: 16,
              color: theme.textSecondary,
            ),
            const SizedBox(width: StudioTokens.spaceSm),
            Expanded(
              child: Text(
                l10n.beatFallbackNotice,
                style: TextStyle(
                  color: theme.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: StudioTokens.spaceSm),
            Text(
              l10n.bpmReadout(bpm.round()),
              style: TextStyle(
                color: theme.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: StudioTokens.spaceSm),
            _TapTempoButton(
              label: l10n.tapTempoAction,
              onTap: onTapTempo,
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
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);

    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: theme.surfaceControl,
        shape: RoundedRectangleBorder(
          borderRadius: StudioTokens.radiusSm,
          side: BorderSide(color: theme.borderActive),
        ),
        child: InkWell(
          borderRadius: StudioTokens.radiusSm,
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
                      color: theme.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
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
