import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/data/models/saved_banner.dart';
import 'package:led_banner_studio/features/monetization/presentation/entitlement_notifier.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/services/monetization/ad_gateway.dart';
import 'package:led_banner_studio/services/monetization/iap_gateway.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

/// Opens the Locket dark studio modal sheet for Lifetime Pro and 24h Rewarded Pro.
Future<void> showProUnlockSheet(BuildContext context) {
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
    builder: (context) => const ProUnlockSheet(),
  );
}

/// Modal sheet displaying Lifetime Pro purchase, restore, and optional 24h ad.
class ProUnlockSheet extends ConsumerStatefulWidget {
  const ProUnlockSheet({super.key});

  @override
  ConsumerState<ProUnlockSheet> createState() => _ProUnlockSheetState();
}

class _ProUnlockSheetState extends ConsumerState<ProUnlockSheet> {
  String? _transientNotice;

  Future<void> _handlePurchaseLifetime() async {
    setState(() => _transientNotice = null);
    final l10n = AppLocalizations.of(context);
    final result =
        await ref.read(entitlementProvider.notifier).purchaseLifetimePro();
    if (!mounted) return;
    if (result case Err(failure: IapCancelled())) {
      setState(() => _transientNotice = l10n.iapCancelledError);
    }
  }

  Future<void> _handleRestorePurchases() async {
    setState(() => _transientNotice = null);
    final l10n = AppLocalizations.of(context);
    final result =
        await ref.read(entitlementProvider.notifier).restorePurchases();
    if (!mounted) return;
    if (result case Ok(value: false)) {
      setState(() => _transientNotice = l10n.restoreNotFoundNotice);
    }
  }

  Future<void> _handleWatchRewardedAd() async {
    setState(() => _transientNotice = null);
    final outcome =
        await ref.read(entitlementProvider.notifier).watchRewardedAdFor24h();
    if (!mounted) return;
    switch (outcome) {
      case RewardedGranted():
      case RewardedDismissed():
      case RewardedNoFill():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final entitlement = ref.watch(entitlementProvider);
    final isPro = ref.watch(isProEntitledProvider);
    final isDebugPro = ref.watch(debugUnlockAllProProvider);
    final isMonetizationEnabled = ref.watch(isMonetizationEnabledProvider);
    final failure = entitlement.failure;
    final failureText =
        failure != null ? _localizeFailure(l10n, failure) : _transientNotice;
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
            child: _ProSheetBody(
              entitlement: entitlement,
              isPro: isPro,
              isDebugPro: isDebugPro,
              isMonetizationEnabled: isMonetizationEnabled,
              statusMessage: failureText,
              isErrorMessage: failure != null,
              onClose: () => Navigator.of(context).pop(),
              onPurchaseLifetime: () => unawaited(_handlePurchaseLifetime()),
              onRestorePurchases: () => unawaited(_handleRestorePurchases()),
              onWatchRewardedAd: () => unawaited(_handleWatchRewardedAd()),
            ),
          ),
        ),
      ),
    );
  }

  String _localizeFailure(AppLocalizations l10n, Failure failure) {
    return switch (failure) {
      IapCancelled() => l10n.iapCancelledError,
      IapUnavailable() => l10n.iapUnavailableError,
      IapPurchaseFailed() => l10n.iapPurchaseFailedError,
      PersistFailure() => l10n.persistActionFailed,
      _ => l10n.iapPurchaseFailedError,
    };
  }
}

class _ProSheetBody extends StatelessWidget {
  const _ProSheetBody({
    required this.entitlement,
    required this.isPro,
    required this.isDebugPro,
    required this.isMonetizationEnabled,
    required this.statusMessage,
    required this.isErrorMessage,
    required this.onClose,
    required this.onPurchaseLifetime,
    required this.onRestorePurchases,
    required this.onWatchRewardedAd,
  });

  final EntitlementViewState entitlement;
  final bool isPro;
  final bool isDebugPro;
  final bool isMonetizationEnabled;
  final String? statusMessage;
  final bool isErrorMessage;
  final VoidCallback onClose;
  final VoidCallback onPurchaseLifetime;
  final VoidCallback onRestorePurchases;
  final VoidCallback onWatchRewardedAd;

  @override
  Widget build(BuildContext context) {
    if (!isMonetizationEnabled) {
      return _EarlyAccessSheetBody(onClose: onClose);
    }

    final l10n = AppLocalizations.of(context);
    final activeBadge = (entitlement.isLifetimePro || isDebugPro)
        ? l10n.proActiveBadge
        : (isPro ? l10n.pro24hActiveBadge : null);
    final showRewardedCta =
        !entitlement.isLifetimePro && entitlement.isRewardedAdLoaded;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SheetDragHandle(),
        const SizedBox(height: StudioTokens.spaceSm),
        _ProHeader(title: l10n.proUnlockTitle, onClose: onClose),
        if (activeBadge != null) ...[
          const SizedBox(height: StudioTokens.spaceSm),
          _ProStatusBanner(
            icon: entitlement.isLifetimePro
                ? CupertinoIcons.checkmark_seal_fill
                : CupertinoIcons.clock_fill,
            label: activeBadge,
            isAccent: true,
          ),
        ],
        if (statusMessage != null) ...[
          const SizedBox(height: StudioTokens.spaceSm),
          _ProStatusBanner(
            icon: CupertinoIcons.exclamationmark_circle,
            label: statusMessage ?? '',
            isAccent: !isErrorMessage,
          ),
        ],
        const SizedBox(height: StudioTokens.spaceMd),
        if (!entitlement.isLifetimePro) ...[
          _ProActionButton(
            icon: CupertinoIcons.sparkles,
            label: l10n.proLifetimeAction,
            isPrimary: true,
            isEnabled: !entitlement.isBusy,
            onPressed: onPurchaseLifetime,
          ),
          const SizedBox(height: StudioTokens.spaceSm),
        ],
        if (showRewardedCta) ...[
          _ProActionButton(
            icon: CupertinoIcons.play_rectangle_fill,
            label: l10n.watchVideoFor24hAction,
            isPrimary: false,
            isEnabled: !entitlement.isBusy,
            onPressed: onWatchRewardedAd,
          ),
          const SizedBox(height: StudioTokens.spaceSm),
        ],
        _ProActionButton(
          icon: CupertinoIcons.arrow_clockwise,
          label: l10n.restorePurchasesAction,
          isPrimary: false,
          isEnabled: !entitlement.isBusy,
          onPressed: onRestorePurchases,
        ),
        if (entitlement.isBusy) ...[
          const SizedBox(height: StudioTokens.spaceMd),
          const Center(child: CupertinoActivityIndicator()),
        ],
      ],
    );
  }
}

class _EarlyAccessSheetBody extends StatelessWidget {
  const _EarlyAccessSheetBody({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SheetDragHandle(),
        const SizedBox(height: StudioTokens.spaceSm),
        _ProHeader(title: l10n.proComingSoonTitle, onClose: onClose),
        const SizedBox(height: StudioTokens.spaceSm),
        _ProStatusBanner(
          icon: CupertinoIcons.checkmark_seal_fill,
          label: l10n.earlyAccessBadge,
          isAccent: true,
        ),
        const SizedBox(height: StudioTokens.spaceSm),
        _EarlyAccessBodyCard(body: l10n.proComingSoonBody),
        const SizedBox(height: StudioTokens.spaceMd),
        _EarlyAccessPrimaryButton(
          label: l10n.closeAction,
          onPressed: onClose,
        ),
      ],
    );
  }
}

class _EarlyAccessBodyCard extends StatelessWidget {
  const _EarlyAccessBodyCard({required this.body});

  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surfaceControl,
        borderRadius: StudioTokens.radiusMd,
        border: Border.all(color: theme.borderHairline),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(StudioTokens.spaceMd),
        child: Text(
          body,
          style: TextStyle(
            color: theme.textPrimary,
            fontSize: 14,
            height: 1.45,
          ),
        ),
      ),
    );
  }
}

class _EarlyAccessPrimaryButton extends StatelessWidget {
  const _EarlyAccessPrimaryButton({
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return Semantics(
      button: true,
      label: label,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          borderRadius: StudioTokens.radiusPill,
          boxShadow: StudioTokens.primaryGlowShadows,
        ),
        child: Material(
          color: theme.actionPrimaryBg,
          shape: const RoundedRectangleBorder(
            borderRadius: StudioTokens.radiusPill,
          ),
          child: InkWell(
            borderRadius: StudioTokens.radiusPill,
            onTap: onPressed,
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
                  child: Center(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: theme.actionPrimaryFg,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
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

class _ProHeader extends StatelessWidget {
  const _ProHeader({required this.title, required this.onClose});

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

class _ProStatusBanner extends StatelessWidget {
  const _ProStatusBanner({
    required this.icon,
    required this.label,
    required this.isAccent,
  });

  final IconData icon;
  final String label;
  final bool isAccent;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: isAccent ? theme.accentProTint : theme.surfaceControl,
        borderRadius: StudioTokens.radiusMd,
        border: Border.all(
          color: isAccent ? theme.accentPro : theme.borderActive,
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
              color: isAccent ? theme.accentPro : theme.textPrimary,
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

class _ProActionButton extends StatelessWidget {
  const _ProActionButton({
    required this.icon,
    required this.label,
    required this.isPrimary,
    required this.isEnabled,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool isPrimary;
  final bool isEnabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final bgColor = isPrimary ? theme.accentPro : theme.surfaceControl;
    final fgColor = isPrimary ? theme.accentProFg : theme.textPrimary;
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
                ? StudioTokens.proGlowShadows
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
