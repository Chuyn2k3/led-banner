import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/domain/smart_distance_calculator.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

enum StudioDrawerTab { surface, cueList, sync }

class StudioControlCard extends ConsumerStatefulWidget {
  const StudioControlCard({
    required this.onCueSelected,
    super.key,
  });

  final ValueChanged<String> onCueSelected;

  @override
  ConsumerState<StudioControlCard> createState() => _StudioControlCardState();
}

class _StudioControlCardState extends ConsumerState<StudioControlCard> {
  StudioDrawerTab _activeTab = StudioDrawerTab.surface;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);
    final config = ref.watch(bannerSessionProvider);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surfaceElevated,
        borderRadius: StudioTokens.radiusLg,
        border: Border.all(color: theme.borderHairline),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(StudioTokens.spaceMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CupertinoSlidingSegmentedControl<StudioDrawerTab>(
              backgroundColor: theme.canvasPureBlack,
              thumbColor: theme.surfaceControl,
              groupValue: _activeTab,
              onValueChanged: (next) {
                if (next != null) setState(() => _activeTab = next);
              },
              children: {
                StudioDrawerTab.surface: Padding(
                  padding: const EdgeInsetsDirectional.symmetric(vertical: 6),
                  child: Text(
                    l10n.tabSurface,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: theme.textPrimary, fontSize: 13),
                  ),
                ),
                StudioDrawerTab.cueList: Padding(
                  padding: const EdgeInsetsDirectional.symmetric(vertical: 6),
                  child: Text(
                    l10n.tabCueList,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: theme.textPrimary, fontSize: 13),
                  ),
                ),
                StudioDrawerTab.sync: Padding(
                  padding: const EdgeInsetsDirectional.symmetric(vertical: 6),
                  child: Text(
                    l10n.tabSync,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: theme.textPrimary, fontSize: 13),
                  ),
                ),
              },
            ),
            const SizedBox(height: StudioTokens.spaceMd),
            switch (_activeTab) {
              StudioDrawerTab.surface => _SurfacePanel(config: config),
              StudioDrawerTab.cueList => _CueListPanel(
                  config: config,
                  onCueSelected: widget.onCueSelected,
                ),
              StudioDrawerTab.sync => Text(
                  l10n.syncPhaseTwoNotice,
                  style: TextStyle(color: theme.textSecondary, fontSize: 13),
                ),
            },
          ],
        ),
      ),
    );
  }
}

class _SurfacePanel extends ConsumerWidget {
  const _SurfacePanel({required this.config});

  final BannerConfig config;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final notifier = ref.read(bannerSessionProvider.notifier);

    final surfaces = [
      (LedSurfaceType.rgbMatrix, l10n.surfaceRgbMatrix, false),
      (LedSurfaceType.splitFlap, l10n.surfaceSplitFlap, true),
      (LedSurfaceType.neonTube, l10n.surfaceNeonTube, true),
      (LedSurfaceType.dotMask, l10n.surfaceDotMask, true),
    ];

    final directions = [
      (ScrollDirection.left, l10n.directionLeft),
      (ScrollDirection.right, l10n.directionRight),
      (ScrollDirection.up, l10n.directionUp),
      (ScrollDirection.down, l10n.directionDown),
      (ScrollDirection.staticCenter, l10n.directionStatic),
    ];

    final resolved = SmartDistanceCalculator.resolve(config);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: StudioTokens.spaceSm,
          runSpacing: StudioTokens.spaceSm,
          children: [
            for (final (type, title, isPro) in surfaces)
              _ChoiceTile(
                label: title,
                trailingBadge: isPro ? l10n.proBadge : null,
                isSelected: config.surfaceType == type,
                onTap: () => notifier.setSurfaceType(type),
              ),
          ],
        ),
        if (config.surfaceType == LedSurfaceType.dotMask) ...[
          const SizedBox(height: StudioTokens.spaceSm),
          Wrap(
            spacing: StudioTokens.spaceSm,
            runSpacing: StudioTokens.spaceXs,
            children: [
              _ChoiceTile(
                label: l10n.shapeDiamond,
                isSelected: config.dotMaskShape == DotMaskShape.diamond,
                onTap: () => notifier.setDotMaskShape(DotMaskShape.diamond),
              ),
              _ChoiceTile(
                label: l10n.shapeStar,
                isSelected: config.dotMaskShape == DotMaskShape.star,
                onTap: () => notifier.setDotMaskShape(DotMaskShape.star),
              ),
              _ChoiceTile(
                label: l10n.shapeHeart,
                isSelected: config.dotMaskShape == DotMaskShape.heart,
                onTap: () => notifier.setDotMaskShape(DotMaskShape.heart),
              ),
            ],
          ),
        ],
        const SizedBox(height: StudioTokens.spaceMd),
        Wrap(
          spacing: StudioTokens.spaceXs,
          runSpacing: StudioTokens.spaceXs,
          children: [
            for (final (dir, label) in directions)
              _ChoiceTile(
                label: label,
                isSelected: config.scrollDirection == dir,
                onTap: () => notifier.setScrollDirection(dir),
              ),
          ],
        ),
        const SizedBox(height: StudioTokens.spaceMd),
        Wrap(
          spacing: StudioTokens.spaceSm,
          runSpacing: StudioTokens.spaceSm,
          children: [
            for (final swatch in StudioTokens.ledSwatches)
              _ColorSwatchButton(
                color: swatch,
                isSelected: config.primaryColor == swatch,
                onTap: () => notifier.setPrimaryColor(swatch),
              ),
          ],
        ),
        const SizedBox(height: StudioTokens.spaceMd),
        _MetricSliderRow(
          label: l10n.speedLabel,
          value: resolved.velocityDpPerSec,
          min: 60,
          max: 420,
          onChanged: notifier.setCustomVelocity,
        ),
        _MetricSliderRow(
          label: l10n.densityLabel,
          value: resolved.matrixRows.toDouble(),
          min: 10,
          max: 40,
          onChanged: (v) => notifier.setCustomMatrixRows(v.round()),
        ),
      ],
    );
  }
}

class _MetricSliderRow extends StatelessWidget {
  const _MetricSliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return Row(
      children: [
        SizedBox(
          width: 72,
          child: Text(
            label,
            style: TextStyle(color: theme.textSecondary, fontSize: 12),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            activeColor: theme.textPrimary,
            inactiveColor: theme.surfaceControl,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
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
    return Material(
      color: theme.surfaceControl,
      shape: RoundedRectangleBorder(
        borderRadius: StudioTokens.radiusSm,
        side: BorderSide(
          color: isSelected ? theme.borderActive : theme.borderHairline,
        ),
      ),
      child: InkWell(
        borderRadius: StudioTokens.radiusSm,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: StudioTokens.minTapTarget,
          ),
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: StudioTokens.spaceMd,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: isSelected ? theme.textPrimary : theme.textSecondary,
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
                if (trailingBadge != null) ...[
                  const SizedBox(width: StudioTokens.spaceXs),
                  Text(
                    trailingBadge!,
                    style: TextStyle(
                      color: theme.textSecondary,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ColorSwatchButton extends StatelessWidget {
  const _ColorSwatchButton({
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return Semantics(
      button: true,
      selected: isSelected,
      label: 'LED color ${color.value.toRadixString(16)}',
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: StudioTokens.minTapTarget,
          height: StudioTokens.minTapTarget,
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? theme.textPrimary : theme.borderHairline,
                  width: isSelected ? 2.5 : 1,
                ),
              ),
              child: const SizedBox(width: 28, height: 28),
            ),
          ),
        ),
      ),
    );
  }
}

class _CueListPanel extends ConsumerWidget {
  const _CueListPanel({
    required this.config,
    required this.onCueSelected,
  });

  final BannerConfig config;
  final ValueChanged<String> onCueSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);
    final notifier = ref.read(bannerSessionProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < config.cues.length; i++)
          Padding(
            padding: const EdgeInsetsDirectional.only(
              bottom: StudioTokens.spaceXs,
            ),
            child: Material(
              color: theme.surfaceControl,
              shape: RoundedRectangleBorder(
                borderRadius: StudioTokens.radiusSm,
                side: BorderSide(
                  color: i == config.activeCueIndex
                      ? theme.borderActive
                      : theme.borderHairline,
                ),
              ),
              child: InkWell(
                borderRadius: StudioTokens.radiusSm,
                onTap: () {
                  notifier.selectCue(i);
                  onCueSelected(config.cues[i].text);
                },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: StudioTokens.minTapTarget,
                  ),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: StudioTokens.spaceMd,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${i + 1}. ${config.cues[i].text}',
                            style: TextStyle(
                              color: theme.textPrimary,
                              fontSize: 13,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        if (config.cues.length > 1)
                          IconButton(
                            icon: Icon(
                              CupertinoIcons.minus_circle,
                              size: 18,
                              color: theme.textSecondary,
                            ),
                            onPressed: () {
                              notifier.removeCueAt(i);
                              onCueSelected(
                                ref.read(bannerSessionProvider).activeText,
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: StudioTokens.spaceXs),
        OutlinedButton.icon(
          onPressed: () {
            notifier.addCue();
            final updated = ref.read(bannerSessionProvider);
            onCueSelected(updated.activeText);
          },
          icon: const Icon(CupertinoIcons.add, size: 16),
          label: Text(l10n.addCueAction),
        ),
      ],
    );
  }
}
