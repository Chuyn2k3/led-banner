import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/core/result/result.dart';

@immutable
sealed class IapFailure extends Failure {
  const IapFailure(super.code);
}

final class IapCancelled extends IapFailure {
  const IapCancelled() : super('iap_cancelled');
}

final class IapUnavailable extends IapFailure {
  const IapUnavailable() : super('iap_unavailable');
}

final class IapPurchaseFailed extends IapFailure {
  const IapPurchaseFailed() : super('iap_purchase_failed');
}

abstract interface class IapGateway {
  Future<Result<bool, IapFailure>> purchaseLifetimePro();

  Future<Result<bool, IapFailure>> restorePurchases();

  void dispose();
}

final class SystemIapGateway implements IapGateway {
  static const MethodChannel _channel = MethodChannel('com.ledstudio.app/iap');

  bool _isDisposed = false;

  @override
  Future<Result<bool, IapFailure>> purchaseLifetimePro() {
    return _invokeBoolMethod('purchaseLifetimePro');
  }

  @override
  Future<Result<bool, IapFailure>> restorePurchases() {
    return _invokeBoolMethod('restorePurchases');
  }

  Future<Result<bool, IapFailure>> _invokeBoolMethod(String method) async {
    if (_isDisposed) {
      return const Err(IapUnavailable());
    }
    try {
      final result = await _channel.invokeMethod<bool>(method);
      if (_isDisposed) {
        return const Err(IapUnavailable());
      }
      return Ok(result ?? false);
    } on MissingPluginException {
      return const Err(IapUnavailable());
    } on PlatformException catch (e) {
      return Err(_mapPlatformException(e));
    }
  }

  IapFailure _mapPlatformException(PlatformException error) {
    return switch (error.code) {
      'cancelled' => const IapCancelled(),
      'unavailable' => const IapUnavailable(),
      _ => const IapPurchaseFailed(),
    };
  }

  @override
  void dispose() {
    _isDisposed = true;
  }
}

final class FakeIapGateway implements IapGateway {
  FakeIapGateway({
    this.purchaseOutcome = const Ok<bool, IapFailure>(true),
    this.restoreOutcome = const Ok<bool, IapFailure>(false),
    this.gate,
  });

  Result<bool, IapFailure> purchaseOutcome;
  Result<bool, IapFailure> restoreOutcome;
  Completer<void>? gate;

  int purchaseCallCount = 0;
  int restoreCallCount = 0;
  bool _isDisposed = false;

  @override
  Future<Result<bool, IapFailure>> purchaseLifetimePro() async {
    if (_isDisposed) {
      return const Err(IapUnavailable());
    }
    purchaseCallCount++;
    await _awaitGateIfPending();
    if (_isDisposed) {
      return const Err(IapUnavailable());
    }
    return purchaseOutcome;
  }

  @override
  Future<Result<bool, IapFailure>> restorePurchases() async {
    if (_isDisposed) {
      return const Err(IapUnavailable());
    }
    restoreCallCount++;
    await _awaitGateIfPending();
    if (_isDisposed) {
      return const Err(IapUnavailable());
    }
    return restoreOutcome;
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
  }
}

final iapGatewayProvider = Provider<IapGateway>(
  (ref) => throw UnimplementedError('Override iapGatewayProvider in bootstrap'),
);
