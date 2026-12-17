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

/// Opens the iOS dark studio modal sheet for Lifetime Pro and 24h Rewarded Pro.
Future<void> showProUnlockSheet(BuildContext context) {
  final theme = StudioThemeExtension.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: theme.surfaceElevated,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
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
    required this.statusMessage,
    required this.isErrorMessage,
    required this.onClose,
    required this.onPurchaseLifetime,
    required this.onRestorePurchases,
    required this.onWatchRewardedAd,
  });

  final EntitlementViewState entitlement;
  final bool isPro;
  final String? statusMessage;
  final bool isErrorMessage;
  final VoidCallback onClose;
  final VoidCallback onPurchaseLifetime;
  final VoidCallback onRestorePurchases;
  final VoidCallback onWatchRewardedAd;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final activeBadge = entitlement.isLifetimePro
        ? l10n.proActiveBadge
        : (isPro ? l10n.pro24hActiveBadge : null);
    final showRewardedCta =
        !entitlement.isLifetimePro && entitlement.isRewardedAdLoaded;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
        color: theme.surfaceControl,
        borderRadius: StudioTokens.radiusMd,
        border: Border.all(
          color: isAccent ? theme.accentSignal : theme.borderActive,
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
              color: isAccent ? theme.accentSignal : theme.textPrimary,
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
    final bgColor = isPrimary ? theme.actionPrimaryBg : theme.surfaceControl;
    final fgColor = isPrimary ? theme.actionPrimaryFg : theme.textPrimary;

    return Semantics(
      button: true,
      enabled: isEnabled,
      label: label,
      child: Opacity(
        opacity: isEnabled ? 1.0 : 0.5,
        child: Material(
          color: bgColor,
          shape: RoundedRectangleBorder(
            borderRadius: StudioTokens.radiusMd,
            side: isPrimary
                ? BorderSide.none
                : BorderSide(color: theme.borderHairline),
          ),
          child: InkWell(
            borderRadius: StudioTokens.radiusMd,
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
                            fontWeight: FontWeight.w700,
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
