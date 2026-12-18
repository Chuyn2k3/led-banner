import 'dart:async';

import 'package:clock/clock.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/core/clock/clock_provider.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/data/database/app_database.dart';
import 'package:led_banner_studio/data/repositories/entitlement_repository.dart';
import 'package:led_banner_studio/features/monetization/presentation/entitlement_notifier.dart';
import 'package:led_banner_studio/services/monetization/ad_gateway.dart';
import 'package:led_banner_studio/services/monetization/iap_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SystemIapGateway', () {
    const channel = MethodChannel('com.ledstudio.app/iap');

    test(
      'maps MissingPluginException, PlatformException codes, and bool results',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

        final gateway = SystemIapGateway();
        addTearDown(gateway.dispose);

        messenger.setMockMethodCallHandler(
          channel,
          (call) => throw MissingPluginException('missing'),
        );
        expect(
          await gateway.purchaseLifetimePro(),
          const Err<bool, IapFailure>(IapUnavailable()),
        );
        expect(
          await gateway.restorePurchases(),
          const Err<bool, IapFailure>(IapUnavailable()),
        );

        messenger.setMockMethodCallHandler(
          channel,
          (call) => throw PlatformException(code: 'cancelled'),
        );
        expect(
          await gateway.purchaseLifetimePro(),
          const Err<bool, IapFailure>(IapCancelled()),
        );

        messenger.setMockMethodCallHandler(
          channel,
          (call) => throw PlatformException(code: 'unavailable'),
        );
        expect(
          await gateway.restorePurchases(),
          const Err<bool, IapFailure>(IapUnavailable()),
        );

        messenger.setMockMethodCallHandler(
          channel,
          (call) => throw PlatformException(code: 'billing_error'),
        );
        expect(
          await gateway.purchaseLifetimePro(),
          const Err<bool, IapFailure>(IapPurchaseFailed()),
        );

        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'purchaseLifetimePro') return true;
          if (call.method == 'restorePurchases') return false;
          return null;
        });
        expect(
          await gateway.purchaseLifetimePro(),
          const Ok<bool, IapFailure>(true),
        );
        expect(
          await gateway.restorePurchases(),
          const Ok<bool, IapFailure>(false),
        );
      },
    );
  });

  group('SystemAdGateway', () {
    const channel = MethodChannel('com.ledstudio.app/ads');

    test(
      'handles MissingPluginException/PlatformException safely and parses outcomes',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

        final gateway = SystemAdGateway();
        addTearDown(gateway.dispose);

        messenger.setMockMethodCallHandler(
          channel,
          (call) => throw MissingPluginException('missing'),
        );
        await gateway.initialize();
        expect(await gateway.preloadRewardedAd(), isFalse);
        expect(gateway.isRewardedAdLoaded, isFalse);
        expect(await gateway.showRewardedAd(), const RewardedNoFill());

        messenger.setMockMethodCallHandler(
          channel,
          (call) => throw PlatformException(code: 'ad_error'),
        );
        expect(await gateway.preloadRewardedAd(), isFalse);
        expect(await gateway.showRewardedAd(), const RewardedNoFill());

        messenger.setMockMethodCallHandler(channel, (call) async {
          return switch (call.method) {
            'initialize' => null,
            'preloadRewardedAd' => true,
            'showRewardedAd' => 'granted',
            _ => null,
          };
        });
        await gateway.initialize();
        expect(gateway.isInitialized, isTrue);
        expect(await gateway.preloadRewardedAd(), isTrue);
        expect(gateway.isRewardedAdLoaded, isTrue);
        expect(await gateway.showRewardedAd(), const RewardedGranted());
        expect(gateway.isRewardedAdLoaded, isFalse);

        messenger.setMockMethodCallHandler(
          channel,
          (call) async => 'dismissed',
        );
        expect(await gateway.showRewardedAd(), const RewardedDismissed());
      },
    );
  });

  group('EntitlementViewState', () {
    test('supports copyWith clearFailure and value equality', () {
      const a = EntitlementViewState.initial();
      const b = EntitlementViewState(
        isLifetimePro: false,
        rewardedExpiresAtUtcMs: 0,
        isRewardedAdLoaded: false,
        isBusy: false,
      );
      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));

      final withFailure = a.copyWith(
        isBusy: true,
        failure: const IapCancelled(),
      );
      expect(withFailure.isBusy, isTrue);
      expect(withFailure.failure, const IapCancelled());
      expect(withFailure, isNot(equals(a)));

      final cleared = withFailure.copyWith(
        isBusy: false,
        clearFailure: true,
      );
      expect(cleared, equals(a));
    });
  });

  group('EntitlementNotifier', () {
    late AppDatabase db;
    late DateTime nowUtc;
    late Clock clock;
    late EntitlementRepository repo;
    late FakeIapGateway iapGateway;
    late FakeAdGateway adGateway;
    late ProviderContainer container;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      nowUtc = DateTime.utc(2026, 6, 15, 12);
      clock = Clock(() => nowUtc);
      repo = EntitlementRepository(db, clock);
      iapGateway = FakeIapGateway();
      adGateway = FakeAdGateway();
      container = ProviderContainer(
        overrides: [
          entitlementRepositoryProvider.overrideWithValue(repo),
          iapGatewayProvider.overrideWithValue(iapGateway),
          adGatewayProvider.overrideWithValue(adGateway),
          clockProvider.overrideWithValue(clock),
        ],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    test(
      'cached isLifetimePro == true never calls adGateway.initialize() and sets isProEntitledProvider true',
      () async {
        await repo.setLifetimePro(true);
        iapGateway.restoreOutcome = const Ok(false);

        final notifier = container.read(entitlementProvider.notifier);
        await notifier.initializeAndRestore();

        expect(adGateway.initializeCallCount, 0);
        expect(adGateway.preloadCallCount, 0);
        expect(adGateway.isInitialized, isFalse);
        expect(container.read(entitlementProvider).isLifetimePro, isTrue);
        expect(container.read(isProEntitledProvider), isTrue);

        // Even calling preloadRewardedAdIfEligible directly refuses to init ads
        await notifier.preloadRewardedAdIfEligible();
        expect(adGateway.initializeCallCount, 0);
        expect(adGateway.preloadCallCount, 0);
      },
    );

    test(
      'restored isLifetimePro from IAP persists to DB, never initializes ads, and sets isProEntitledProvider true',
      () async {
        iapGateway.restoreOutcome = const Ok(true);

        final notifier = container.read(entitlementProvider.notifier);
        await notifier.initializeAndRestore();

        expect(iapGateway.restoreCallCount, 1);
        expect(adGateway.initializeCallCount, 0);
        expect(adGateway.preloadCallCount, 0);
        expect(adGateway.isInitialized, isFalse);

        final persisted = await repo.readEntitlement();
        expect(persisted.isLifetimePro, isTrue);
        expect(container.read(entitlementProvider).isLifetimePro, isTrue);
        expect(container.read(isProEntitledProvider), isTrue);
      },
    );

    test(
      'non-Pro user initializes and preloads Ad SDK when preloadAd is true',
      () async {
        iapGateway.restoreOutcome = const Ok(false);
        adGateway.preloadResult = true;

        final notifier = container.read(entitlementProvider.notifier);
        await notifier.initializeAndRestore();

        expect(adGateway.initializeCallCount, 1);
        expect(adGateway.preloadCallCount, 1);
        expect(adGateway.isInitialized, isTrue);
        expect(adGateway.isRewardedAdLoaded, isTrue);
        expect(container.read(entitlementProvider).isRewardedAdLoaded, isTrue);
        expect(container.read(isProEntitledProvider), isFalse);
      },
    );

    test(
      'watchRewardedAdFor24h grants Pro for 24h only on RewardedGranted and expires at +24h+1ms',
      () async {
        final notifier = container.read(entitlementProvider.notifier);
        await notifier.initializeAndRestore();

        // Dismissed never grants Pro
        adGateway.showOutcome = const RewardedDismissed();
        expect(
          await notifier.watchRewardedAdFor24h(),
          const RewardedDismissed(),
        );
        expect(container.read(isProEntitledProvider), isFalse);
        expect((await repo.readEntitlement()).rewardedExpiresAtUtcMs, 0);

        // NoFill never grants Pro
        adGateway.showOutcome = const RewardedNoFill();
        expect(
          await notifier.watchRewardedAdFor24h(),
          const RewardedNoFill(),
        );
        expect(container.read(isProEntitledProvider), isFalse);
        expect((await repo.readEntitlement()).rewardedExpiresAtUtcMs, 0);

        // Granted persists 24h expiry via Clock
        adGateway.showOutcome = const RewardedGranted();
        final expectedExpiryMs =
            nowUtc.add(const Duration(hours: 24)).millisecondsSinceEpoch;
        expect(
          await notifier.watchRewardedAdFor24h(),
          const RewardedGranted(),
        );

        final persisted = await repo.readEntitlement();
        expect(persisted.rewardedExpiresAtUtcMs, expectedExpiryMs);
        expect(
          container.read(entitlementProvider).rewardedExpiresAtUtcMs,
          expectedExpiryMs,
        );
        expect(container.read(isProEntitledProvider), isTrue);

        // Still active at +24h - 1ms
        nowUtc = nowUtc
            .add(const Duration(hours: 24) - const Duration(milliseconds: 1));
        container.invalidate(clockProvider);
        expect(container.read(isProEntitledProvider), isTrue);

        // Expired at +24h + 1ms
        nowUtc = nowUtc.add(const Duration(milliseconds: 2));
        container.invalidate(clockProvider);
        expect(container.read(isProEntitledProvider), isFalse);
      },
    );

    test(
      'purchaseLifetimePro commits to EntitlementRepository before publishing isLifetimePro == true',
      () async {
        final statesDuringPurchase = <EntitlementViewState>[];
        container.listen(
          entitlementProvider,
          (_, next) => statesDuringPurchase.add(next),
        );

        final gate = Completer<void>();
        iapGateway
          ..purchaseOutcome = const Ok(true)
          ..gate = gate;

        final notifier = container.read(entitlementProvider.notifier);
        final pendingPurchase = notifier.purchaseLifetimePro();

        // Busy while awaiting store purchase, not yet Pro
        expect(container.read(entitlementProvider).isBusy, isTrue);
        expect(container.read(entitlementProvider).isLifetimePro, isFalse);
        expect((await repo.readEntitlement()).isLifetimePro, isFalse);

        gate.complete();
        final result = await pendingPurchase;

        expect(result, const Ok<void, IapFailure>(null));
        expect(iapGateway.purchaseCallCount, 1);
        expect((await repo.readEntitlement()).isLifetimePro, isTrue);
        expect(container.read(entitlementProvider).isLifetimePro, isTrue);
        expect(container.read(entitlementProvider).isBusy, isFalse);
        expect(container.read(isProEntitledProvider), isTrue);
        expect(statesDuringPurchase.first.isBusy, isTrue);
        expect(statesDuringPurchase.first.isLifetimePro, isFalse);
        expect(statesDuringPurchase.last.isBusy, isFalse);
        expect(statesDuringPurchase.last.isLifetimePro, isTrue);
      },
    );

    test(
      'purchaseLifetimePro handles Ok(false) as IapCancelled and Err as failure without granting Pro',
      () async {
        final notifier = container.read(entitlementProvider.notifier);

        iapGateway.purchaseOutcome = const Ok(false);
        final cancelled = await notifier.purchaseLifetimePro();
        expect(cancelled, const Err<void, IapFailure>(IapCancelled()));
        expect(container.read(entitlementProvider).isLifetimePro, isFalse);
        expect(container.read(entitlementProvider).isBusy, isFalse);
        expect((await repo.readEntitlement()).isLifetimePro, isFalse);

        iapGateway.purchaseOutcome = const Err(IapPurchaseFailed());
        final failed = await notifier.purchaseLifetimePro();
        expect(failed, const Err<void, IapFailure>(IapPurchaseFailed()));
        expect(
          container.read(entitlementProvider).failure,
          const IapPurchaseFailed(),
        );
        expect(container.read(entitlementProvider).isLifetimePro, isFalse);
        expect(container.read(entitlementProvider).isBusy, isFalse);
      },
    );

    test(
      'restorePurchases handles Ok(true), Ok(false), and Err outcomes',
      () async {
        final notifier = container.read(entitlementProvider.notifier);

        iapGateway.restoreOutcome = const Ok(false);
        expect(
          await notifier.restorePurchases(),
          const Ok<bool, IapFailure>(false),
        );
        expect(container.read(entitlementProvider).isLifetimePro, isFalse);

        iapGateway.restoreOutcome = const Err(IapUnavailable());
        expect(
          await notifier.restorePurchases(),
          const Err<bool, IapFailure>(IapUnavailable()),
        );
        expect(
          container.read(entitlementProvider).failure,
          const IapUnavailable(),
        );

        iapGateway.restoreOutcome = const Ok(true);
        expect(
          await notifier.restorePurchases(),
          const Ok<bool, IapFailure>(true),
        );
        expect(container.read(entitlementProvider).isLifetimePro, isTrue);
        expect(container.read(entitlementProvider).failure, isNull);
        expect((await repo.readEntitlement()).isLifetimePro, isTrue);
      },
    );

    test(
      'direct EntitlementRepository writes propagate through watchEntitlement subscription',
      () async {
        // Initialize provider so build() subscribes to watchEntitlement().
        expect(container.read(entitlementProvider).isLifetimePro, isFalse);

        final expiryMs =
            nowUtc.add(const Duration(hours: 24)).millisecondsSinceEpoch;
        await repo.grantRewardedPro(expiryMs);
        await pumpEventQueue();

        expect(
          container.read(entitlementProvider).rewardedExpiresAtUtcMs,
          expiryMs,
        );
        expect(container.read(isProEntitledProvider), isTrue);

        await repo.setLifetimePro(true);
        await pumpEventQueue();

        expect(container.read(entitlementProvider).isLifetimePro, isTrue);
        expect(container.read(isProEntitledProvider), isTrue);
      },
    );

    test(
      'concurrent purchaseLifetimePro while isBusy only invokes IapGateway once',
      () async {
        final gate = Completer<void>();
        iapGateway
          ..purchaseOutcome = const Ok(true)
          ..gate = gate;

        final notifier = container.read(entitlementProvider.notifier);
        final first = notifier.purchaseLifetimePro();
        expect(container.read(entitlementProvider).isBusy, isTrue);

        // Concurrent double-tap while busy returns Err(IapCancelled) without calling IAP
        final second = await notifier.purchaseLifetimePro();
        expect(second, const Err<void, IapFailure>(IapCancelled()));
        expect(iapGateway.purchaseCallCount, 1);

        // Concurrent restore/rewarded calls while busy also short-circuit
        expect(
          await notifier.restorePurchases(),
          const Ok<bool, IapFailure>(false),
        );
        expect(iapGateway.restoreCallCount, 0);
        expect(
          await notifier.watchRewardedAdFor24h(),
          const RewardedNoFill(),
        );
        expect(adGateway.showCallCount, 0);

        gate.complete();
        expect(await first, const Ok<void, IapFailure>(null));
        expect(iapGateway.purchaseCallCount, 1);
      },
    );

    test(
      'concurrent initializeAndRestore and preloadRewardedAdIfEligible coalesce AdGateway calls',
      () async {
        final iapGate = Completer<void>();
        iapGateway
          ..restoreOutcome = const Ok(false)
          ..gate = iapGate;

        final notifier = container.read(entitlementProvider.notifier);
        final init1 = notifier.initializeAndRestore();
        final init2 = notifier.initializeAndRestore();

        iapGate.complete();
        await Future.wait([init1, init2]);

        expect(iapGateway.restoreCallCount, 1);
        expect(adGateway.initializeCallCount, 1);
        expect(adGateway.preloadCallCount, 1);

        // Also test direct concurrent preloadRewardedAdIfEligible calls
        final adGate = Completer<void>();
        adGateway.gate = adGate;
        final preload1 = notifier.preloadRewardedAdIfEligible();
        final preload2 = notifier.preloadRewardedAdIfEligible();

        adGate.complete();
        await Future.wait([preload1, preload2]);

        expect(adGateway.initializeCallCount, 1);
        expect(adGateway.preloadCallCount, 2);
      },
    );

    test(
      'watchRewardedAdFor24h when isLifetimePro == true never calls FakeAdGateway.showRewardedAd',
      () async {
        final notifier = container.read(entitlementProvider.notifier);
        await repo.setLifetimePro(true);
        await pumpEventQueue();

        expect(container.read(entitlementProvider).isLifetimePro, isTrue);

        final outcome = await notifier.watchRewardedAdFor24h();
        expect(outcome, const RewardedNoFill());
        expect(adGateway.showCallCount, 0);
        expect(container.read(entitlementProvider).isRewardedAdLoaded, isFalse);
      },
    );

    test(
      'initializeAndRestore uses monotonic merge and does not revert concurrent rewarded Pro grant',
      () async {
        final iapGate = Completer<void>();
        iapGateway
          ..restoreOutcome = const Ok(false)
          ..gate = iapGate;
        adGateway.showOutcome = const RewardedGranted();

        final notifier = container.read(entitlementProvider.notifier);
        final initFuture = notifier.initializeAndRestore(preloadAd: false);

        // Let initializeAndRestore advance past readEntitlement() and block on restorePurchases()
        await Future<void>.delayed(Duration.zero);

        final grantedOutcome = await notifier.watchRewardedAdFor24h();
        expect(grantedOutcome, const RewardedGranted());
        final expectedExpiryMs =
            nowUtc.add(const Duration(hours: 24)).millisecondsSinceEpoch;
        expect(
          container.read(entitlementProvider).rewardedExpiresAtUtcMs,
          expectedExpiryMs,
        );

        iapGate.complete();
        await initFuture;

        expect(
          container.read(entitlementProvider).rewardedExpiresAtUtcMs,
          expectedExpiryMs,
        );
        expect(container.read(isProEntitledProvider), isTrue);
      },
    );

    test(
      'guards _isDisposed across pending async awaits',
      () async {
        final gate = Completer<void>();
        iapGateway
          ..purchaseOutcome = const Ok(true)
          ..gate = gate;

        final notifier = container.read(entitlementProvider.notifier);
        final pending = notifier.purchaseLifetimePro();

        container.dispose();
        gate.complete();

        final result = await pending;
        expect(result, const Err<void, IapFailure>(IapUnavailable()));
        expect((await repo.readEntitlement()).isLifetimePro, isFalse);
      },
    );

    test(
      'default debugUnlockAllProProvider is false and keeps Free users non-entitled',
      () async {
        expect(container.read(debugUnlockAllProProvider), isFalse);
        final persisted = await repo.readEntitlement();
        expect(persisted.isLifetimePro, isFalse);
        expect(persisted.rewardedExpiresAtUtcMs, 0);
        expect(container.read(isProEntitledProvider), isFalse);
      },
    );

    test(
      'debugUnlockAllProProvider == true unlocks Pro for Free DB row and skips AdGateway preload',
      () async {
        final debugContainer = ProviderContainer(
          overrides: [
            debugUnlockAllProProvider.overrideWithValue(true),
            entitlementRepositoryProvider.overrideWithValue(repo),
            iapGatewayProvider.overrideWithValue(iapGateway),
            adGatewayProvider.overrideWithValue(adGateway),
            clockProvider.overrideWithValue(clock),
          ],
        );
        addTearDown(debugContainer.dispose);

        final persisted = await repo.readEntitlement();
        expect(persisted.isLifetimePro, isFalse);
        expect(persisted.rewardedExpiresAtUtcMs, 0);
        expect(debugContainer.read(debugUnlockAllProProvider), isTrue);
        expect(debugContainer.read(isProEntitledProvider), isTrue);

        final notifier = debugContainer.read(entitlementProvider.notifier);
        await notifier.preloadRewardedAdIfEligible();
        expect(adGateway.initializeCallCount, 0);
        expect(adGateway.preloadCallCount, 0);
        expect(adGateway.isInitialized, isFalse);
      },
    );

    test(
      'isMonetizationEnabledProvider == false unlocks Pro for Free DB row and makes zero IAP or Ad SDK calls',
      () async {
        final freeLaunchContainer = ProviderContainer(
          overrides: [
            isMonetizationEnabledProvider.overrideWithValue(false),
            entitlementRepositoryProvider.overrideWithValue(repo),
            iapGatewayProvider.overrideWithValue(iapGateway),
            adGatewayProvider.overrideWithValue(adGateway),
            clockProvider.overrideWithValue(clock),
          ],
        );
        addTearDown(freeLaunchContainer.dispose);

        final persisted = await repo.readEntitlement();
        expect(persisted.isLifetimePro, isFalse);
        expect(persisted.rewardedExpiresAtUtcMs, 0);
        expect(
          freeLaunchContainer.read(isMonetizationEnabledProvider),
          isFalse,
        );
        expect(freeLaunchContainer.read(isProEntitledProvider), isTrue);

        final notifier = freeLaunchContainer.read(entitlementProvider.notifier);
        await notifier.initializeAndRestore();
        await notifier.preloadRewardedAdIfEligible();

        expect(iapGateway.restoreCallCount, 0);
        expect(adGateway.initializeCallCount, 0);
        expect(adGateway.preloadCallCount, 0);
        expect(adGateway.isInitialized, isFalse);
      },
    );

    test(
      'isFreeOnlyEditionProvider == true forces isProEntitledProvider == false even when monetization is disabled, with zero IAP or Ad SDK calls',
      () async {
        final freeOnlyContainer = ProviderContainer(
          overrides: [
            isFreeOnlyEditionProvider.overrideWithValue(true),
            isMonetizationEnabledProvider.overrideWithValue(false),
            entitlementRepositoryProvider.overrideWithValue(repo),
            iapGatewayProvider.overrideWithValue(iapGateway),
            adGatewayProvider.overrideWithValue(adGateway),
            clockProvider.overrideWithValue(clock),
          ],
        );
        addTearDown(freeOnlyContainer.dispose);

        expect(freeOnlyContainer.read(isFreeOnlyEditionProvider), isTrue);
        expect(freeOnlyContainer.read(isMonetizationEnabledProvider), isFalse);
        expect(freeOnlyContainer.read(isProEntitledProvider), isFalse);

        final notifier = freeOnlyContainer.read(entitlementProvider.notifier);
        await notifier.initializeAndRestore();
        await notifier.preloadRewardedAdIfEligible();

        expect(freeOnlyContainer.read(isProEntitledProvider), isFalse);
        expect(iapGateway.restoreCallCount, 0);
        expect(adGateway.initializeCallCount, 0);
        expect(adGateway.preloadCallCount, 0);
        expect(adGateway.isInitialized, isFalse);
      },
    );
  });
}
