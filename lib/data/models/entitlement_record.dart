import 'package:flutter/foundation.dart';

@immutable
final class EntitlementRecord {
  const EntitlementRecord({
    required this.isLifetimePro,
    required this.rewardedExpiresAtUtcMs,
    required this.updatedAtUtcMs,
  });

  const EntitlementRecord.free()
      : isLifetimePro = false,
        rewardedExpiresAtUtcMs = 0,
        updatedAtUtcMs = 0;

  final bool isLifetimePro;
  final int rewardedExpiresAtUtcMs;
  final int updatedAtUtcMs;

  bool isProAt(int utcNowMs) =>
      isLifetimePro || rewardedExpiresAtUtcMs > utcNowMs;

  EntitlementRecord copyWith({
    bool? isLifetimePro,
    int? rewardedExpiresAtUtcMs,
    int? updatedAtUtcMs,
  }) {
    return EntitlementRecord(
      isLifetimePro: isLifetimePro ?? this.isLifetimePro,
      rewardedExpiresAtUtcMs:
          rewardedExpiresAtUtcMs ?? this.rewardedExpiresAtUtcMs,
      updatedAtUtcMs: updatedAtUtcMs ?? this.updatedAtUtcMs,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EntitlementRecord &&
          other.isLifetimePro == isLifetimePro &&
          other.rewardedExpiresAtUtcMs == rewardedExpiresAtUtcMs &&
          other.updatedAtUtcMs == updatedAtUtcMs;

  @override
  int get hashCode => Object.hash(
        isLifetimePro,
        rewardedExpiresAtUtcMs,
        updatedAtUtcMs,
      );
}
