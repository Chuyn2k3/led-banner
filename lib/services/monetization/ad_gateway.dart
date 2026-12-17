import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

@immutable
sealed class RewardedAdOutcome {
  const RewardedAdOutcome();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RewardedAdOutcome && runtimeType == other.runtimeType;

  @override
  int get hashCode => runtimeType.hashCode;
}

final class RewardedGranted extends RewardedAdOutcome {
  const RewardedGranted();
}

final class RewardedDismissed extends RewardedAdOutcome {
  const RewardedDismissed();
}

final class RewardedNoFill extends RewardedAdOutcome {
  const RewardedNoFill();
}

abstract interface class AdGateway {
  bool get isInitialized;

  bool get isRewardedAdLoaded;

  Future<void> initialize();

  Future<bool> preloadRewardedAd();

  Future<RewardedAdOutcome> showRewardedAd();

  void dispose();
}

final class SystemAdGateway implements AdGateway {
  static const MethodChannel _channel = MethodChannel('com.ledstudio.app/ads');

  bool _isInitialized = false;
  bool _isRewardedAdLoaded = false;
  bool _isDisposed = false;

  @override
  bool get isInitialized => _isInitialized;

  @override
  bool get isRewardedAdLoaded => _isRewardedAdLoaded;

  @override
  Future<void> initialize() async {
    if (_isDisposed || _isInitialized) return;
    try {
      await _channel.invokeMethod<void>('initialize');
      if (!_isDisposed) {
        _isInitialized = true;
      }
    } on MissingPluginException {
      // Safe graceful no-op when native ads channel is absent.
    } on PlatformException {
      // Safe graceful no-op when native ad SDK fails to initialize.
    }
  }

  @override
  Future<bool> preloadRewardedAd() async {
    if (_isDisposed) return false;
    try {
      final loaded = await _channel.invokeMethod<bool>('preloadRewardedAd');
      if (_isDisposed) return false;
      return _isRewardedAdLoaded = loaded ?? false;
    } on MissingPluginException {
      _isRewardedAdLoaded = false;
      return false;
    } on PlatformException {
      _isRewardedAdLoaded = false;
      return false;
    }
  }

  @override
  Future<RewardedAdOutcome> showRewardedAd() async {
    if (_isDisposed) return const RewardedNoFill();
    try {
      final raw = await _channel.invokeMethod<Object?>('showRewardedAd');
      _isRewardedAdLoaded = false;
      if (_isDisposed) return const RewardedNoFill();
      return switch (raw) {
        'granted' => const RewardedGranted(),
        'dismissed' => const RewardedDismissed(),
        _ => const RewardedNoFill(),
      };
    } on MissingPluginException {
      _isRewardedAdLoaded = false;
      return const RewardedNoFill();
    } on PlatformException {
      _isRewardedAdLoaded = false;
      return const RewardedNoFill();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _isRewardedAdLoaded = false;
  }
}

final class FakeAdGateway implements AdGateway {
  FakeAdGateway({
    this.preloadResult = true,
    this.showOutcome = const RewardedGranted(),
    this.gate,
  });

  bool preloadResult;
  RewardedAdOutcome showOutcome;
  Completer<void>? gate;

  int initializeCallCount = 0;
  int preloadCallCount = 0;
  int showCallCount = 0;

  bool _isInitialized = false;
  bool _isRewardedAdLoaded = false;
  bool _isDisposed = false;

  @override
  bool get isInitialized => _isInitialized;

  @override
  bool get isRewardedAdLoaded => _isRewardedAdLoaded;

  @override
  Future<void> initialize() async {
    if (_isDisposed) return;
    initializeCallCount++;
    await _awaitGateIfPending();
    if (_isDisposed) return;
    _isInitialized = true;
  }

  @override
  Future<bool> preloadRewardedAd() async {
    if (_isDisposed) return false;
    preloadCallCount++;
    await _awaitGateIfPending();
    if (_isDisposed) {
      _isRewardedAdLoaded = false;
      return false;
    }
    return _isRewardedAdLoaded = preloadResult;
  }

  @override
  Future<RewardedAdOutcome> showRewardedAd() async {
    if (_isDisposed) return const RewardedNoFill();
    showCallCount++;
    await _awaitGateIfPending();
    _isRewardedAdLoaded = false;
    if (_isDisposed) return const RewardedNoFill();
    return showOutcome;
  }

  Future<void> _awaitGateIfPending() async {
    final pendingGate = gate;
    if (pendingGate != null && !pendingGate.isCompleted) {
      await pendingGate.future;
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _isRewardedAdLoaded = false;
  }
}

final adGatewayProvider = Provider<AdGateway>(
  (ref) => throw UnimplementedError('Override adGatewayProvider in bootstrap'),
);
