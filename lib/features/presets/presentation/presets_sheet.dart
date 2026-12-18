import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/data/models/saved_banner.dart';
import 'package:led_banner_studio/data/repositories/preset_repository.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/monetization/presentation/entitlement_notifier.dart';
import 'package:led_banner_studio/features/monetization/presentation/pro_unlock_sheet.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

/// Reactive stream of user-saved banners ordered pinned-first, newest-first.
final savedBannersProvider = StreamProvider.autoDispose<List<SavedBanner>>(
  (ref) => ref.watch(presetRepositoryProvider).watchAll(),
);

enum _PresetsTab { templates, saved }

/// Opens the Locket dark studio modal sheet for Templates and Saved Banners.
Future<void> showPresetsSheet(BuildContext context) {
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
    builder: (context) => const PresetsSheet(),
  );
}

/// Modal sheet browsing built-in scenario templates and saved banners.
class PresetsSheet extends ConsumerStatefulWidget {
  const PresetsSheet({super.key});

  @override
  ConsumerState<PresetsSheet> createState() => _PresetsSheetState();
}

class _PresetsSheetState extends ConsumerState<PresetsSheet> {
  _PresetsTab _activeTab = _PresetsTab.templates;
  String? _statusError;
  bool _isSaving = false;

  void _applyAndClose(BannerConfig config) {
    final isPro = ref.read(isProEntitledProvider);
    final sanitized = isPro
        ? config
        : config.copyWith(
            surfaceType: LedSurfaceType.rgbMatrix,
            isBeatReactive: false,
            cues: config.cues.length > 3 ? config.cues.sublist(0, 3) : null,
            activeCueIndex: config.cues.length > 3
                ? config.activeCueIndex.clamp(0, 2)
                : null,
          );
    ref.read(bannerSessionProvider.notifier).applyBannerConfig(sanitized);
    Navigator.of(context).pop();
  }

  Future<void> _saveCurrentBanner() async {
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _statusError = null;
    });

    final l10n = AppLocalizations.of(context);
    final config = ref.read(bannerSessionProvider);
    final isPro = ref.read(isProEntitledProvider);
    final repo = ref.read(presetRepositoryProvider);
    final title = config.activeText.trim().isEmpty
        ? l10n.appTitle
        : config.activeText.trim();

    final result = await repo.saveBanner(
      title: title,
      config: config,
      isPro: isPro,
    );
    if (!mounted) return;
    setState(() => _isSaving = false);

    switch (result) {
      case Ok():
        break;
      case Err(failure: FreeBannerLimitReached()):
        setState(() => _statusError = l10n.freeLimitReached);
        if (!ref.read(isFreeOnlyEditionProvider)) {
          await showProUnlockSheet(context);
        }
      case Err(failure: PersistWriteFailed()):
      case Err(failure: PersistDecodeFailed()):
        setState(() => _statusError = l10n.persistActionFailed);
    }
  }

  Future<void> _togglePin(SavedBanner banner) async {
    final l10n = AppLocalizations.of(context);
    final result = await ref.read(presetRepositoryProvider).togglePin(
          id: banner.id,
          isPinned: !banner.isPinned,
        );
    if (!mounted) return;
    if (result case Err()) {
      setState(() => _statusError = l10n.persistActionFailed);
    }
  }

  Future<void> _deleteBanner(SavedBanner banner) async {
    final l10n = AppLocalizations.of(context);
    final result =
        await ref.read(presetRepositoryProvider).deleteBanner(banner.id);
    if (!mounted) return;
    if (result case Err()) {
      setState(() => _statusError = l10n.persistActionFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);
    final maxHeight =
        math.min<double>(580, MediaQuery.sizeOf(context).height * 0.85);

    return SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 680, maxHeight: maxHeight),
          child: Padding(
            padding: const EdgeInsetsDirectional.all(StudioTokens.spaceMd),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SheetDragHandle(),
                const SizedBox(height: StudioTokens.spaceSm),
                _PresetsHeader(
                  title: l10n.presetsAction,
                  onClose: () => Navigator.of(context).pop(),
                ),
                const SizedBox(height: StudioTokens.spaceSm),
                _PresetsSegmentedTabs(
                  activeTab: _activeTab,
                  theme: theme,
                  onChanged: (next) => setState(() {
                    _activeTab = next;
                    _statusError = null;
                  }),
                ),
                const SizedBox(height: StudioTokens.spaceMd),
                Flexible(
                  child: switch (_activeTab) {
                    _PresetsTab.templates => _TemplatesListView(
                        onSelectTemplate: (template) =>
                            _applyAndClose(template.config),
                      ),
                    _PresetsTab.saved => _SavedTabView(
                        isSaving: _isSaving,
                        statusError: _statusError,
                        onSaveCurrent: () => unawaited(_saveCurrentBanner()),
                        onSelectBanner: (banner) =>
                            _applyAndClose(banner.config),
                        onTogglePin: (banner) => unawaited(_togglePin(banner)),
                        onDeleteBanner: (banner) =>
                            unawaited(_deleteBanner(banner)),
                      ),
                  },
                ),
              ],
            ),
          ),
        ),
      ),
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

class _PresetsHeader extends StatelessWidget {
  const _PresetsHeader({required this.title, required this.onClose});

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

class _PresetsSegmentedTabs extends StatelessWidget {
  const _PresetsSegmentedTabs({
    required this.activeTab,
    required this.theme,
    required this.onChanged,
  });

  final _PresetsTab activeTab;
  final StudioThemeExtension theme;
  final ValueChanged<_PresetsTab> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
            Expanded(
              child: _SegmentTabButton(
                label: l10n.templatesTab,
                isSelected: activeTab == _PresetsTab.templates,
                onTap: () => onChanged(_PresetsTab.templates),
              ),
            ),
            Expanded(
              child: _SegmentTabButton(
                label: l10n.savedTab,
                isSelected: activeTab == _PresetsTab.saved,
                onTap: () => onChanged(_PresetsTab.saved),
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
            child: ExcludeSemantics(
              child: Center(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isSelected ? theme.textPrimary : theme.textSecondary,
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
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

class _TemplatesListView extends StatelessWidget {
  const _TemplatesListView({required this.onSelectTemplate});

  final ValueChanged<BuiltInTemplate> onSelectTemplate;

  String _localizedTitle(AppLocalizations l10n, BannerTemplateKind kind) {
    return switch (kind) {
      BannerTemplateKind.airportPickup => l10n.templateAirportTitle,
      BannerTemplateKind.concertCheering => l10n.templateConcertTitle,
      BannerTemplateKind.carCourtesyHud => l10n.templateCarTitle,
      BannerTemplateKind.barCafeOrder => l10n.templateCafeTitle,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final templates = PresetRepository.builtInTemplates;

    return ListView.separated(
      shrinkWrap: true,
      itemCount: templates.length,
      separatorBuilder: (_, __) => const SizedBox(height: StudioTokens.spaceXs),
      itemBuilder: (context, index) {
        final template = templates[index];
        return _TemplateTile(
          title: _localizedTitle(l10n, template.kind),
          previewText: template.config.activeText,
          accentColor: template.config.primaryColor,
          onTap: () => onSelectTemplate(template),
        );
      },
    );
  }
}

class _TemplateTile extends StatelessWidget {
  const _TemplateTile({
    required this.title,
    required this.previewText,
    required this.accentColor,
    required this.onTap,
  });

  final String title;
  final String previewText;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return Semantics(
      button: true,
      label: title,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          borderRadius: StudioTokens.radiusMd,
          boxShadow: StudioTokens.cardElevationShadows,
        ),
        child: Material(
          color: theme.surfaceControl,
          shape: RoundedRectangleBorder(
            borderRadius: StudioTokens.radiusMd,
            side: BorderSide(color: theme.borderHairline),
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
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: accentColor,
                          shape: BoxShape.circle,
                        ),
                        child: const SizedBox(width: 10, height: 10),
                      ),
                      const SizedBox(width: StudioTokens.spaceSm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                color: theme.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              previewText,
                              style: TextStyle(
                                color: theme.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        CupertinoIcons.forward,
                        size: 16,
                        color: theme.textSecondary,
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

class _SavedTabView extends ConsumerWidget {
  const _SavedTabView({
    required this.isSaving,
    required this.statusError,
    required this.onSaveCurrent,
    required this.onSelectBanner,
    required this.onTogglePin,
    required this.onDeleteBanner,
  });

  final bool isSaving;
  final String? statusError;
  final VoidCallback onSaveCurrent;
  final ValueChanged<SavedBanner> onSelectBanner;
  final ValueChanged<SavedBanner> onTogglePin;
  final ValueChanged<SavedBanner> onDeleteBanner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final savedAsync = ref.watch(savedBannersProvider);
    final errorMessage = statusError;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SaveCurrentButton(isSaving: isSaving, onPressed: onSaveCurrent),
        if (errorMessage != null) ...[
          const SizedBox(height: StudioTokens.spaceSm),
          _SavedErrorBanner(message: errorMessage),
        ],
        const SizedBox(height: StudioTokens.spaceSm),
        Flexible(
          child: switch (savedAsync) {
            AsyncLoading() => const SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsetsDirectional.all(StudioTokens.spaceLg),
                  child: Center(child: CupertinoActivityIndicator()),
                ),
              ),
            AsyncError() => SingleChildScrollView(
                child: _SavedEmptyOrError(
                  icon: CupertinoIcons.exclamationmark_circle,
                  message: l10n.persistActionFailed,
                ),
              ),
            AsyncData(:final value) when value.isEmpty => SingleChildScrollView(
                child: _SavedEmptyOrError(
                  icon: CupertinoIcons.bookmark,
                  message: l10n.noSavedBannersYet,
                ),
              ),
            AsyncData(:final value) => ListView.separated(
                shrinkWrap: true,
                itemCount: value.length,
                separatorBuilder: (_, __) =>
                    const SizedBox(height: StudioTokens.spaceXs),
                itemBuilder: (context, index) {
                  final banner = value[index];
                  return _SavedBannerTile(
                    banner: banner,
                    onTap: () => onSelectBanner(banner),
                    onTogglePin: () => onTogglePin(banner),
                    onDelete: () => onDeleteBanner(banner),
                  );
                },
              ),
            _ => const SizedBox.shrink(),
          },
        ),
      ],
    );
  }
}

class _SaveCurrentButton extends StatelessWidget {
  const _SaveCurrentButton({required this.isSaving, required this.onPressed});

  final bool isSaving;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);
    return Semantics(
      button: true,
      enabled: !isSaving,
      label: l10n.saveCurrentAction,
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
            onTap: isSaving ? null : onPressed,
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
                      Icon(
                        CupertinoIcons.bookmark_fill,
                        size: 15,
                        color: theme.actionPrimaryFg,
                      ),
                      const SizedBox(width: StudioTokens.spaceXs),
                      Flexible(
                        child: Text(
                          l10n.saveCurrentAction,
                          textAlign: TextAlign.center,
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

class _SavedErrorBanner extends StatelessWidget {
  const _SavedErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surfaceControl,
        borderRadius: StudioTokens.radiusMd,
        border: Border.all(color: theme.borderActive),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: StudioTokens.spaceMd,
          vertical: StudioTokens.spaceXs,
        ),
        child: Text(
          message,
          style: TextStyle(color: theme.textPrimary, fontSize: 12),
        ),
      ),
    );
  }
}

class _SavedEmptyOrError extends StatelessWidget {
  const _SavedEmptyOrError({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(
        vertical: StudioTokens.spaceLg,
        horizontal: StudioTokens.spaceMd,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 24, color: theme.textSecondary),
          const SizedBox(height: StudioTokens.spaceXs),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: theme.textSecondary, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _SavedBannerTile extends StatelessWidget {
  const _SavedBannerTile({
    required this.banner,
    required this.onTap,
    required this.onTogglePin,
    required this.onDelete,
  });

  final SavedBanner banner;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);

    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: StudioTokens.radiusMd,
        boxShadow: StudioTokens.cardElevationShadows,
      ),
      child: Material(
        color: banner.isPinned ? theme.accentSurfaceTint : theme.surfaceControl,
        shape: RoundedRectangleBorder(
          borderRadius: StudioTokens.radiusMd,
          side: BorderSide(
            color: banner.isPinned ? theme.borderActive : theme.borderHairline,
            width: banner.isPinned ? 1.5 : 1,
          ),
        ),
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(minHeight: StudioTokens.minTapTarget),
          child: Row(
            children: [
              Expanded(
                child: _BannerTitleButton(title: banner.title, onTap: onTap),
              ),
              IconButton(
                tooltip: banner.isPinned ? l10n.unpinAction : l10n.pinAction,
                constraints: const BoxConstraints(
                  minWidth: StudioTokens.minTapTarget,
                  minHeight: StudioTokens.minTapTarget,
                ),
                icon: Icon(
                  banner.isPinned
                      ? CupertinoIcons.pin_fill
                      : CupertinoIcons.pin,
                  size: 18,
                  color: banner.isPinned
                      ? theme.accentSignal
                      : theme.textSecondary,
                ),
                onPressed: onTogglePin,
              ),
              IconButton(
                tooltip: l10n.deleteAction,
                constraints: const BoxConstraints(
                  minWidth: StudioTokens.minTapTarget,
                  minHeight: StudioTokens.minTapTarget,
                ),
                icon: Icon(
                  CupertinoIcons.trash,
                  size: 18,
                  color: theme.textSecondary,
                ),
                onPressed: onDelete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BannerTitleButton extends StatelessWidget {
  const _BannerTitleButton({required this.title, required this.onTap});

  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return Semantics(
      button: true,
      label: title,
      child: InkWell(
        borderRadius: StudioTokens.radiusMd,
        onTap: onTap,
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(minHeight: StudioTokens.minTapTarget),
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: StudioTokens.spaceMd,
              vertical: StudioTokens.spaceSm,
            ),
            child: ExcludeSemantics(
              child: Text(
                title,
                style: TextStyle(
                  color: theme.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
