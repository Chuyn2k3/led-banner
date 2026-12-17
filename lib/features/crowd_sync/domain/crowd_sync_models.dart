import 'package:flutter/foundation.dart';
import 'package:led_banner_studio/core/result/result.dart';

enum CrowdSyncRole { idle, host, joiner }

enum CrowdSyncTransport { ble, opticalQr }

@immutable
sealed class CrowdSyncFailure extends Failure {
  const CrowdSyncFailure(super.code);
}

final class BleUnavailable extends CrowdSyncFailure {
  const BleUnavailable() : super('ble_unavailable');
}

final class CameraPermissionDenied extends CrowdSyncFailure {
  const CameraPermissionDenied() : super('camera_permission_denied');
}

final class InvalidQrPayload extends CrowdSyncFailure {
  const InvalidQrPayload() : super('invalid_qr_payload');
}

final class UnsupportedProtocolVersion extends CrowdSyncFailure {
  const UnsupportedProtocolVersion() : super('unsupported_protocol_version');
}

final class CalibrationTimeout extends CrowdSyncFailure {
  const CalibrationTimeout() : super('calibration_timeout');
}

@immutable
final class BleTimePingSample {
  const BleTimePingSample({
    required this.t1LocalSendMs,
    required this.t2HostRecvMs,
    required this.t3HostSendMs,
    required this.t4LocalRecvMs,
  });

  final int t1LocalSendMs;
  final int t2HostRecvMs;
  final int t3HostSendMs;
  final int t4LocalRecvMs;

  int get rttMs =>
      (t4LocalRecvMs - t1LocalSendMs) - (t3HostSendMs - t2HostRecvMs);

  double get offsetMs =>
      ((t2HostRecvMs - t1LocalSendMs) + (t3HostSendMs - t4LocalRecvMs)) / 2.0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BleTimePingSample &&
          other.t1LocalSendMs == t1LocalSendMs &&
          other.t2HostRecvMs == t2HostRecvMs &&
          other.t3HostSendMs == t3HostSendMs &&
          other.t4LocalRecvMs == t4LocalRecvMs;

  @override
  int get hashCode => Object.hash(
        t1LocalSendMs,
        t2HostRecvMs,
        t3HostSendMs,
        t4LocalRecvMs,
      );
}

@immutable
final class CrowdSyncQrFrame {
  const CrowdSyncQrFrame({
    required this.protocolVersion,
    required this.roomCode,
    required this.text,
    required this.totalSlots,
    required this.sessionStartHostMs,
    required this.hostNowMs,
    required this.velocityDpPerSec,
    required this.matrixRows,
    required this.primaryColorArgb,
  });

  static const int currentVersion = 1;

  final int protocolVersion;
  final String roomCode;
  final String text;
  final int totalSlots;
  final int sessionStartHostMs;
  final int hostNowMs;
  final double velocityDpPerSec;
  final int matrixRows;
  final int primaryColorArgb;

  CrowdSyncQrFrame copyWith({
    int? protocolVersion,
    String? roomCode,
    String? text,
    int? totalSlots,
    int? sessionStartHostMs,
    int? hostNowMs,
    double? velocityDpPerSec,
    int? matrixRows,
    int? primaryColorArgb,
  }) {
    return CrowdSyncQrFrame(
      protocolVersion: protocolVersion ?? this.protocolVersion,
      roomCode: roomCode ?? this.roomCode,
      text: text ?? this.text,
      totalSlots: totalSlots ?? this.totalSlots,
      sessionStartHostMs: sessionStartHostMs ?? this.sessionStartHostMs,
      hostNowMs: hostNowMs ?? this.hostNowMs,
      velocityDpPerSec: velocityDpPerSec ?? this.velocityDpPerSec,
      matrixRows: matrixRows ?? this.matrixRows,
      primaryColorArgb: primaryColorArgb ?? this.primaryColorArgb,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CrowdSyncQrFrame &&
          other.protocolVersion == protocolVersion &&
          other.roomCode == roomCode &&
          other.text == text &&
          other.totalSlots == totalSlots &&
          other.sessionStartHostMs == sessionStartHostMs &&
          other.hostNowMs == hostNowMs &&
          other.velocityDpPerSec == velocityDpPerSec &&
          other.matrixRows == matrixRows &&
          other.primaryColorArgb == primaryColorArgb;

  @override
  int get hashCode => Object.hash(
        protocolVersion,
        roomCode,
        text,
        totalSlots,
        sessionStartHostMs,
        hostNowMs,
        velocityDpPerSec,
        matrixRows,
        primaryColorArgb,
      );
}
