import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/core/clock/clock_provider.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/data/models/entitlement_record.dart';
import 'package:led_banner_studio/data/repositories/entitlement_repository.dart';
import 'package:led_banner_studio/services/monetization/ad_gateway.dart';
import 'package:led_banner_studio/services/monetization/iap_gateway.dart';

@immutable
final class EntitlementViewState {
  const EntitlementViewState({
    required this.isLifetimePro,
    required this.rewardedExpiresAtUtcMs,
    required this.isRewardedAdLoaded,
    required this.isBusy,
    this.failure,
  });

  const EntitlementViewState.initial()
      : isLifetimePro = false,
        rewardedExpiresAtUtcMs = 0,
        isRewardedAdLoaded = false,
        isBusy = false,
        failure = null;

  final bool isLifetimePro;
  final int rewardedExpiresAtUtcMs;
  final bool isRewardedAdLoaded;
  final bool isBusy;
  final Failure? failure;

  EntitlementViewState copyWith({
    bool? isLifetimePro,
    int? rewardedExpiresAtUtcMs,
    bool? isRewardedAdLoaded,
    bool? isBusy,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return EntitlementViewState(
      isLifetimePro: isLifetimePro ?? this.isLifetimePro,
      rewardedExpiresAtUtcMs:
          rewardedExpiresAtUtcMs ?? this.rewardedExpiresAtUtcMs,
      isRewardedAdLoaded: isRewardedAdLoaded ?? this.isRewardedAdLoaded,
      isBusy: isBusy ?? this.isBusy,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EntitlementViewState &&
          runtimeType == other.runtimeType &&
          isLifetimePro == other.isLifetimePro &&
          rewardedExpiresAtUtcMs == other.rewardedExpiresAtUtcMs &&
          isRewardedAdLoaded == other.isRewardedAdLoaded &&
          isBusy == other.isBusy &&
          failure == other.failure;

  @override
  int get hashCode => Object.hash(
        runtimeType,
        isLifetimePro,
        rewardedExpiresAtUtcMs,
        isRewardedAdLoaded,
        isBusy,
        failure,
      );
}

class EntitlementNotifier extends Notifier<EntitlementViewState> {
  static const Duration _rewardedPassDuration = Duration(hours: 24);

  EntitlementRepository get _repo => ref.read(entitlementRepositoryProvider);
  IapGateway get _iap => ref.read(iapGatewayProvider);
  AdGateway get _ads => ref.read(adGatewayProvider);
  Clock get _clock => ref.read(clockProvider);

  StreamSubscription<EntitlementRecord>? _entitlementSub;
  Future<void>? _pendingInit;
  Future<void>? _pendingAdPreload;
  bool _isDisposed = false;

  @override
  EntitlementViewState build() {
    _isDisposed = false;
    _pendingInit = null;
    _pendingAdPreload = null;

    unawaited(_entitlementSub?.cancel());
    _entitlementSub = _repo.watchEntitlement().listen((record) {
      if (_isDisposed) return;
      state = state.copyWith(
        isLifetimePro: record.isLifetimePro,
        rewardedExpiresAtUtcMs: record.rewardedExpiresAtUtcMs,
        isRewardedAdLoaded: !record.isLifetimePro && state.isRewardedAdLoaded,
      );
    });

    ref.onDispose(() {
      _isDisposed = true;
      _pendingInit = null;
      _pendingAdPreload = null;
      unawaited(_entitlementSub?.cancel());
      _entitlementSub = null;
    });

    return const EntitlementViewState.initial();
  }

  Future<void> initializeAndRestore({bool preloadAd = true}) async {
    if (_isDisposed ||
        !ref.read(isMonetizationEnabledProvider) ||
        ref.read(isFreeOnlyEditionProvider)) {
      return;
    }

    final inFlight = _pendingInit;
    if (inFlight != null) {
      await inFlight;
      return;
    }

    final future = _runInitializeAndRestore(preloadAd: preloadAd);
    _pendingInit = future;
    try {
      await future;
    } finally {
      if (identical(_pendingInit, future)) {
        _pendingInit = null;
      }
    }
  }

  Future<void> _runInitializeAndRestore({required bool preloadAd}) async {
    final cached = await _repo.readEntitlement();
    if (_isDisposed) return;

    final mergedLifetime = state.isLifetimePro || cached.isLifetimePro;
    final mergedExpiresAt = math.max(
      state.rewardedExpiresAtUtcMs,
      cached.rewardedExpiresAtUtcMs,
    );
    state = state.copyWith(
      isLifetimePro: mergedLifetime,
      rewardedExpiresAtUtcMs: mergedExpiresAt,
      isRewardedAdLoaded: !mergedLifetime && state.isRewardedAdLoaded,
    );

    final restored = await _iap.restorePurchases();
    if (_isDisposed) return;

    final restoredPro = restored is Ok<bool, IapFailure> && restored.value;
    if (restoredPro && !cached.isLifetimePro) {
      final persisted = await _repo.setLifetimePro(true);
      if (_isDisposed) return;
      if (persisted case Ok(:final value)) {
        final nextLifetime = state.isLifetimePro || value.isLifetimePro;
        state = state.copyWith(
          isLifetimePro: nextLifetime,
          rewardedExpiresAtUtcMs: math.max(
            state.rewardedExpiresAtUtcMs,
            value.rewardedExpiresAtUtcMs,
          ),
          isRewardedAdLoaded: !nextLifetime && state.isRewardedAdLoaded,
        );
      }
    }

    final hasLifetime =
        state.isLifetimePro || cached.isLifetimePro || restoredPro;
    if (hasLifetime) {
      // Zero-ad Pro contract: never initialize or preload Ad SDK for Pro users.
      return;
    }

    if (preloadAd) {
      await preloadRewardedAdIfEligible();
    }
  }

  Future<void> preloadRewardedAdIfEligible() async {
    if (_isDisposed ||
        !ref.read(isMonetizationEnabledProvider) ||
        ref.read(isFreeOnlyEditionProvider) ||
        state.isLifetimePro ||
        ref.read(debugUnlockAllProProvider)) {
      return;
    }

    final inFlight = _pendingAdPreload;
    if (inFlight != null) {
      await inFlight;
      return;
    }

    final future = _runPreloadRewardedAdIfEligible();
    _pendingAdPreload = future;
    try {
      await future;
    } finally {
      if (identical(_pendingAdPreload, future)) {
        _pendingAdPreload = null;
      }
    }
  }

  Future<void> _runPreloadRewardedAdIfEligible() async {
    EntitlementRecord? latest;
    try {
      latest = await _repo.readEntitlement();
    } on Object catch (error, stackTrace) {
      debugPrint(
        'Entitlement read failed before ad preload: $error\n$stackTrace',
      );
    }
    if (_isDisposed ||
        state.isLifetimePro ||
        (latest?.isLifetimePro ?? false)) {
      return;
    }

    if (!_ads.isInitialized) {
      await _ads.initialize();
      if (_isDisposed || state.isLifetimePro) return;
    }

    final loaded = await _ads.preloadRewardedAd();
    if (_isDisposed || state.isLifetimePro) return;
    state = state.copyWith(
      isRewardedAdLoaded: !state.isLifetimePro && loaded,
    );
  }

  Future<Result<void, IapFailure>> purchaseLifetimePro() async {
    if (_isDisposed) {
      return const Err(IapUnavailable());
    }
    if (state.isBusy) {
      return const Err(IapCancelled());
    }

    state = state.copyWith(isBusy: true, clearFailure: true);
    final result = await _iap.purchaseLifetimePro();
    if (_isDisposed) {
      return const Err(IapUnavailable());
    }

    switch (result) {
      case Ok(value: true):
        final persistResult = await _persistLifetimePro();
        return switch (persistResult) {
          Ok() => const Ok(null),
          Err(:final failure) => Err(failure),
        };
      case Ok(value: false):
        state = state.copyWith(isBusy: false);
        return const Err(IapCancelled());
      case Err(:final failure):
        state = state.copyWith(isBusy: false, failure: failure);
        return Err(failure);
    }
  }

  Future<Result<bool, IapFailure>> restorePurchases() async {
    if (_isDisposed) {
      return const Err(IapUnavailable());
    }
    if (state.isBusy) {
      return Ok(state.isLifetimePro);
    }

    state = state.copyWith(isBusy: true, clearFailure: true);
    final result = await _iap.restorePurchases();
    if (_isDisposed) {
      return const Err(IapUnavailable());
    }

    switch (result) {
      case Ok(value: true):
        return _persistLifetimePro();
      case Ok(value: false):
        state = state.copyWith(isBusy: false);
        return const Ok(false);
      case Err(:final failure):
        state = state.copyWith(isBusy: false, failure: failure);
        return Err(failure);
    }
  }

  Future<Result<bool, IapFailure>> _persistLifetimePro() async {
    final persisted = await _repo.setLifetimePro(true);
    if (_isDisposed) {
      return const Err(IapUnavailable());
    }
    switch (persisted) {
      case Ok(:final value):
        state = state.copyWith(
          isLifetimePro: value.isLifetimePro,
          rewardedExpiresAtUtcMs: value.rewardedExpiresAtUtcMs,
          isRewardedAdLoaded: false,
          isBusy: false,
          clearFailure: true,
        );
        return const Ok(true);
      case Err(:final failure):
        state = state.copyWith(isBusy: false, failure: failure);
        return const Err(IapPurchaseFailed());
    }
  }

  Future<RewardedAdOutcome> watchRewardedAdFor24h() async {
    if (_isDisposed || state.isLifetimePro || state.isBusy) {
      return const RewardedNoFill();
    }

    state = state.copyWith(isBusy: true, clearFailure: true);
    final outcome = await _ads.showRewardedAd();
    if (_isDisposed) {
      return const RewardedNoFill();
    }

    switch (outcome) {
      case RewardedGranted():
        final expiresAt = _clock
            .now()
            .toUtc()
            .add(_rewardedPassDuration)
            .millisecondsSinceEpoch;
        final persisted = await _repo.grantRewardedPro(expiresAt);
        if (_isDisposed) {
          return const RewardedNoFill();
        }
        switch (persisted) {
          case Ok(:final value):
            final nextLifetime = state.isLifetimePro || value.isLifetimePro;
            state = state.copyWith(
              isLifetimePro: nextLifetime,
              rewardedExpiresAtUtcMs: math.max(
                state.rewardedExpiresAtUtcMs,
                value.rewardedExpiresAtUtcMs,
              ),
              isRewardedAdLoaded: !nextLifetime && _ads.isRewardedAdLoaded,
              isBusy: false,
              clearFailure: true,
            );
          case Err(:final failure):
            state = state.copyWith(
              isRewardedAdLoaded:
                  !state.isLifetimePro && _ads.isRewardedAdLoaded,
              isBusy: false,
              failure: failure,
            );
        }
      case RewardedDismissed():
      case RewardedNoFill():
        state = state.copyWith(
          isRewardedAdLoaded: !state.isLifetimePro && _ads.isRewardedAdLoaded,
          isBusy: false,
        );
    }

    return outcome;
  }
}

/// Whether this build ships as a Free-Only edition with Pro UI hidden.
///
/// Defaults to `false` so unit/widget tests verify Pro/paywall flows unless
/// overridden; `bootstrap()` defaults it to `true` on iOS when monetization
/// is disabled (`LED_STUDIO_ENABLE_MONETIZATION=false`).
final isFreeOnlyEditionProvider = Provider<bool>((ref) => false);

/// Whether paid monetization (IAP paywalls & rewarded ads) is enabled.
///
/// Defaults to `true` so unit/widget tests verify paywall/IAP gates unless
/// overridden; `bootstrap()` sets it from `LED_STUDIO_ENABLE_MONETIZATION`.
final isMonetizationEnabledProvider = Provider<bool>((ref) => true);

/// Whether debug mode automatically unlocks all Pro features for testing.
///
/// Defaults to `false` so unit/widget tests remain deterministic unless
/// overridden; `bootstrap()` sets it to
/// `kDebugMode && !forceFreeGates && !isFreeOnlyEdition`.
final debugUnlockAllProProvider = Provider<bool>((ref) => false);

final entitlementProvider =
    NotifierProvider<EntitlementNotifier, EntitlementViewState>(
  EntitlementNotifier.new,
);

final isProEntitledProvider = Provider<bool>((ref) {
  if (ref.watch(isFreeOnlyEditionProvider)) {
    return false;
  }
  if (!ref.watch(isMonetizationEnabledProvider) ||
      ref.watch(debugUnlockAllProProvider)) {
    return true;
  }
  final state = ref.watch(entitlementProvider);
  final nowMs = ref.watch(clockProvider).now().toUtc().millisecondsSinceEpoch;
  return state.isLifetimePro || state.rewardedExpiresAtUtcMs > nowMs;
});
