import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/widgets/crowd_sync_panel.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/domain/smart_distance_calculator.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/monetization/presentation/entitlement_notifier.dart';
import 'package:led_banner_studio/features/monetization/presentation/pro_unlock_sheet.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

enum StudioDrawerTab { surface, cueList, sync }

class StudioControlCard extends ConsumerStatefulWidget {
  const StudioControlCard({
    required this.onCueSelected,
    this.onStartSyncedDisplay,
    super.key,
  });

  final ValueChanged<String> onCueSelected;
  final VoidCallback? onStartSyncedDisplay;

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
    final isFreeOnlyEdition = ref.watch(isFreeOnlyEditionProvider);
    final effectiveTab =
        (isFreeOnlyEdition && _activeTab == StudioDrawerTab.sync)
            ? StudioDrawerTab.surface
            : _activeTab;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surfaceElevated,
        borderRadius: StudioTokens.radiusLg,
        border: Border.all(color: theme.borderHairline),
        boxShadow: StudioTokens.cardElevationShadows,
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(StudioTokens.spaceMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StudioSegmentedBar(
              activeTab: effectiveTab,
              tabs: [
                (StudioDrawerTab.surface, l10n.tabSurface),
                (StudioDrawerTab.cueList, l10n.tabCueList),
                if (!isFreeOnlyEdition) (StudioDrawerTab.sync, l10n.tabSync),
              ],
              onChanged: (next) => setState(() => _activeTab = next),
            ),
            const SizedBox(height: StudioTokens.spaceMd),
            switch (effectiveTab) {
              StudioDrawerTab.surface => _SurfacePanel(config: config),
              StudioDrawerTab.cueList => _CueListPanel(
                  config: config,
                  onCueSelected: widget.onCueSelected,
                ),
              StudioDrawerTab.sync => CrowdSyncPanel(
                  onStartSyncedDisplay: widget.onStartSyncedDisplay ?? () {},
                ),
            },
          ],
        ),
      ),
    );
  }
}

class _StudioSegmentedBar extends StatelessWidget {
  const _StudioSegmentedBar({
    required this.activeTab,
    required this.tabs,
    required this.onChanged,
  });

  final StudioDrawerTab activeTab;
  final List<(StudioDrawerTab, String)> tabs;
  final ValueChanged<StudioDrawerTab> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surfacePrimary,
        borderRadius: StudioTokens.radiusMd,
        border: Border.all(color: theme.borderHairline),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(4),
        child: Row(
          children: [
            for (final (tab, label) in tabs)
              Expanded(
                child: _SegmentTabButton(
                  label: label,
                  isSelected: activeTab == tab,
                  onTap: () => onChanged(tab),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SegmentTabButton extends StatelessWidget {
  const _SegmentTabButton({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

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
      child: Material(
        color: isSelected ? theme.accentSurfaceTint : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: StudioTokens.radiusSm,
          side: BorderSide(
            color: isSelected ? theme.borderActive : Colors.transparent,
          ),
        ),
        child: InkWell(
          borderRadius: StudioTokens.radiusSm,
          onTap: onTap,
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(minHeight: StudioTokens.minTapTarget),
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: StudioTokens.spaceXs,
              ),
              child: ExcludeSemantics(
                child: Center(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color:
                          isSelected ? theme.textPrimary : theme.textSecondary,
                      fontSize: 13,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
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

class _SurfacePanel extends ConsumerWidget {
  const _SurfacePanel({required this.config});

  final BannerConfig config;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(bannerSessionProvider.notifier);
    final isPro = ref.watch(isProEntitledProvider);
    final isFreeOnlyEdition = ref.watch(isFreeOnlyEditionProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SurfaceTypeSelector(
          surfaceType: config.surfaceType,
          dotMaskShape: config.dotMaskShape,
          isProEntitled: isPro,
          isFreeOnlyEdition: isFreeOnlyEdition,
          onSelectSurface: notifier.setSurfaceType,
          onSelectDotShape: notifier.setDotMaskShape,
          onOpenProSheet: () => unawaited(showProUnlockSheet(context)),
        ),
        const SizedBox(height: StudioTokens.spaceMd),
        _DirectionSelector(
          scrollDirection: config.scrollDirection,
          onSelectDirection: notifier.setScrollDirection,
        ),
        const SizedBox(height: StudioTokens.spaceMd),
        _ColorSwatchRow(
          activeColor: config.primaryColor,
          onSelectColor: notifier.setPrimaryColor,
        ),
        const SizedBox(height: StudioTokens.spaceMd),
        _SpeedDensitySliders(
          config: config,
          onVelocityChanged: notifier.setCustomVelocity,
          onMatrixRowsChanged: notifier.setCustomMatrixRows,
        ),
      ],
    );
  }
}

class _SurfaceTypeSelector extends StatelessWidget {
  const _SurfaceTypeSelector({
    required this.surfaceType,
    required this.dotMaskShape,
    required this.isProEntitled,
    required this.isFreeOnlyEdition,
    required this.onSelectSurface,
    required this.onSelectDotShape,
    required this.onOpenProSheet,
  });

  final LedSurfaceType surfaceType;
  final DotMaskShape dotMaskShape;
  final bool isProEntitled;
  final bool isFreeOnlyEdition;
  final ValueChanged<LedSurfaceType> onSelectSurface;
  final ValueChanged<DotMaskShape> onSelectDotShape;
  final VoidCallback onOpenProSheet;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final surfaces = [
      (LedSurfaceType.rgbMatrix, l10n.surfaceRgbMatrix, false),
      if (!isFreeOnlyEdition) ...[
        (LedSurfaceType.splitFlap, l10n.surfaceSplitFlap, true),
        (LedSurfaceType.neonTube, l10n.surfaceNeonTube, true),
        (LedSurfaceType.dotMask, l10n.surfaceDotMask, true),
      ],
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: StudioTokens.spaceSm,
          runSpacing: StudioTokens.spaceSm,
          children: [
            for (final (type, title, requiresPro) in surfaces)
              _ChoiceTile(
                label: title,
                trailingBadge:
                    (requiresPro && !isProEntitled) ? l10n.proBadge : null,
                isSelected: surfaceType == type,
                onTap: () {
                  if (requiresPro && !isProEntitled) {
                    onOpenProSheet();
                    return;
                  }
                  onSelectSurface(type);
                },
              ),
          ],
        ),
        if (!isFreeOnlyEdition && surfaceType == LedSurfaceType.dotMask) ...[
          const SizedBox(height: StudioTokens.spaceSm),
          Wrap(
            spacing: StudioTokens.spaceSm,
            runSpacing: StudioTokens.spaceXs,
            children: [
              _ChoiceTile(
                label: l10n.shapeDiamond,
                isSelected: dotMaskShape == DotMaskShape.diamond,
                onTap: () => isProEntitled
                    ? onSelectDotShape(DotMaskShape.diamond)
                    : onOpenProSheet(),
              ),
              _ChoiceTile(
                label: l10n.shapeStar,
                isSelected: dotMaskShape == DotMaskShape.star,
                onTap: () => isProEntitled
                    ? onSelectDotShape(DotMaskShape.star)
                    : onOpenProSheet(),
              ),
              _ChoiceTile(
                label: l10n.shapeHeart,
                isSelected: dotMaskShape == DotMaskShape.heart,
                onTap: () => isProEntitled
                    ? onSelectDotShape(DotMaskShape.heart)
                    : onOpenProSheet(),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _DirectionSelector extends StatelessWidget {
  const _DirectionSelector({
    required this.scrollDirection,
    required this.onSelectDirection,
  });

  final ScrollDirection scrollDirection;
  final ValueChanged<ScrollDirection> onSelectDirection;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final directions = [
      (ScrollDirection.left, l10n.directionLeft),
      (ScrollDirection.right, l10n.directionRight),
      (ScrollDirection.up, l10n.directionUp),
      (ScrollDirection.down, l10n.directionDown),
      (ScrollDirection.staticCenter, l10n.directionStatic),
    ];

    return Wrap(
      spacing: StudioTokens.spaceXs,
      runSpacing: StudioTokens.spaceXs,
      children: [
        for (final (dir, label) in directions)
          _ChoiceTile(
            label: label,
            isSelected: scrollDirection == dir,
            onTap: () => onSelectDirection(dir),
          ),
      ],
    );
  }
}

class _ColorSwatchRow extends StatelessWidget {
  const _ColorSwatchRow({
    required this.activeColor,
    required this.onSelectColor,
  });

  final Color activeColor;
  final ValueChanged<Color> onSelectColor;

  String _colorNameFor(AppLocalizations l10n, Color swatch) {
    if (swatch == StudioTokens.ledSwatches[0]) return l10n.colorWhite;
    if (swatch == StudioTokens.ledSwatches[1]) return l10n.colorMint;
    if (swatch == StudioTokens.ledSwatches[2]) return l10n.colorCyan;
    if (swatch == StudioTokens.ledSwatches[3]) return l10n.colorAmber;
    if (swatch == StudioTokens.ledSwatches[4]) return l10n.colorRed;
    if (swatch == StudioTokens.ledSwatches[5]) return l10n.colorMagenta;
    return swatch.value.toRadixString(16);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Wrap(
      spacing: StudioTokens.spaceSm,
      runSpacing: StudioTokens.spaceSm,
      children: [
        for (final swatch in StudioTokens.ledSwatches)
          _ColorSwatchButton(
            color: swatch,
            semanticLabel: l10n.ledColorLabel(_colorNameFor(l10n, swatch)),
            isSelected: activeColor == swatch,
            onTap: () => onSelectColor(swatch),
          ),
      ],
    );
  }
}

class _SpeedDensitySliders extends StatelessWidget {
  const _SpeedDensitySliders({
    required this.config,
    required this.onVelocityChanged,
    required this.onMatrixRowsChanged,
  });

  final BannerConfig config;
  final ValueChanged<double> onVelocityChanged;
  final ValueChanged<int> onMatrixRowsChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final resolved = SmartDistanceCalculator.resolve(config);

    return Column(
      children: [
        _MetricSliderRow(
          label: l10n.speedLabel,
          value: resolved.velocityDpPerSec,
          min: 60,
          max: 420,
          onChanged: onVelocityChanged,
        ),
        _MetricSliderRow(
          label: l10n.densityLabel,
          value: resolved.matrixRows.toDouble(),
          min: 10,
          max: 40,
          onChanged: (v) => onMatrixRowsChanged(v.round()),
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
            activeColor: theme.accentSignal,
            inactiveColor: theme.surfaceControl,
            thumbColor: theme.textPrimary,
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
    final semanticLabel =
        trailingBadge == null ? label : '$label $trailingBadge';

    return Semantics(
      button: true,
      selected: isSelected,
      label: semanticLabel,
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
              ),
              child: ExcludeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isSelected) ...[
                      Icon(
                        CupertinoIcons.checkmark,
                        size: 12,
                        color: theme.accentSignal,
                      ),
                      const SizedBox(width: StudioTokens.spaceXs),
                    ],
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
                        ),
                      ),
                    ),
                    if (trailingBadge case final badge?) ...[
                      const SizedBox(width: StudioTokens.spaceXs),
                      _ProLockBadge(label: badge),
                    ],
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

class _ProLockBadge extends StatelessWidget {
  const _ProLockBadge({required this.label});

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

class _ColorSwatchButton extends StatelessWidget {
  const _ColorSwatchButton({
    required this.color,
    required this.semanticLabel,
    required this.isSelected,
    required this.onTap,
  });

  final Color color;
  final String semanticLabel;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return Semantics(
      button: true,
      selected: isSelected,
      label: semanticLabel,
      child: SizedBox(
        width: StudioTokens.minTapTarget,
        height: StudioTokens.minTapTarget,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: ExcludeSemantics(
              child: Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected
                          ? theme.borderActive
                          : theme.borderHairline,
                      width: isSelected ? 2.5 : 1,
                    ),
                    boxShadow: isSelected
                        ? StudioTokens.primaryGlowShadows
                        : StudioTokens.cardElevationShadows,
                  ),
                  child: const SizedBox(width: 28, height: 28),
                ),
              ),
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
    final isPro = ref.watch(isProEntitledProvider);
    final isFreeOnlyEdition = ref.watch(isFreeOnlyEditionProvider);
    final showAddCue = !isFreeOnlyEdition || config.cues.length < 3;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < config.cues.length; i++)
          _CueRowTile(
            index: i,
            cueText: config.cues[i].text,
            isSelected: i == config.activeCueIndex,
            canRemove: config.cues.length > 1,
            onSelect: () {
              notifier.selectCue(i);
              onCueSelected(config.cues[i].text);
            },
            onRemove: () {
              notifier.removeCueAt(i);
              onCueSelected(ref.read(bannerSessionProvider).activeText);
            },
          ),
        if (showAddCue) ...[
          const SizedBox(height: StudioTokens.spaceXs),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              backgroundColor: theme.surfaceControl,
              foregroundColor: theme.textPrimary,
              side: BorderSide(color: theme.borderHairline),
              shape: const RoundedRectangleBorder(
                borderRadius: StudioTokens.radiusMd,
              ),
              minimumSize: const Size(
                StudioTokens.minTapTarget,
                StudioTokens.minTapTarget,
              ),
            ),
            onPressed: () {
              if (config.cues.length >= 3 && !isPro) {
                unawaited(showProUnlockSheet(context));
                return;
              }
              notifier.addCue();
              final updated = ref.read(bannerSessionProvider);
              onCueSelected(updated.activeText);
            },
            icon: const Icon(CupertinoIcons.add, size: 16),
            label: Text(l10n.addCueAction),
          ),
        ],
      ],
    );
  }
}

class _CueRowTile extends StatelessWidget {
  const _CueRowTile({
    required this.index,
    required this.cueText,
    required this.isSelected,
    required this.canRemove,
    required this.onSelect,
    required this.onRemove,
  });

  final int index;
  final String cueText;
  final bool isSelected;
  final bool canRemove;
  final VoidCallback onSelect;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);
    final displayText = '${index + 1}. $cueText';

    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: StudioTokens.spaceXs),
      child: Material(
        color: isSelected ? theme.accentSurfaceTint : theme.surfaceControl,
        shape: RoundedRectangleBorder(
          borderRadius: StudioTokens.radiusMd,
          side: BorderSide(
            color: isSelected ? theme.borderActive : theme.borderHairline,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: StudioTokens.minTapTarget,
          ),
          child: Row(
            children: [
              Expanded(
                child: _CueRowButton(
                  displayText: displayText,
                  isSelected: isSelected,
                  onSelect: onSelect,
                ),
              ),
              if (canRemove)
                IconButton(
                  tooltip: l10n.removeCueTooltip,
                  icon: Icon(
                    CupertinoIcons.minus_circle,
                    size: 18,
                    color: theme.textSecondary,
                  ),
                  onPressed: onRemove,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CueRowButton extends StatelessWidget {
  const _CueRowButton({
    required this.displayText,
    required this.isSelected,
    required this.onSelect,
  });

  final String displayText;
  final bool isSelected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return Semantics(
      button: true,
      selected: isSelected,
      label: displayText,
      child: InkWell(
        borderRadius: StudioTokens.radiusMd,
        onTap: onSelect,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: StudioTokens.minTapTarget,
          ),
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: StudioTokens.spaceMd,
            ),
            child: ExcludeSemantics(
              child: Row(
                children: [
                  if (isSelected) ...[
                    Icon(
                      CupertinoIcons.play_fill,
                      size: 11,
                      color: theme.accentSignal,
                    ),
                    const SizedBox(width: StudioTokens.spaceXs),
                  ],
                  Expanded(
                    child: Text(
                      displayText,
                      style: TextStyle(
                        color: theme.textPrimary,
                        fontSize: 13,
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
    );
  }
}
