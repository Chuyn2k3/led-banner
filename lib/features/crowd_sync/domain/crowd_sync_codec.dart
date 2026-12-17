import 'dart:convert';

import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_models.dart';

abstract final class CrowdSyncPayloadCodec {
  static const int minTotalSlots = 2;
  static const int maxTotalSlots = 8;
  static const int minMatrixRows = 10;
  static const int maxMatrixRows = 48;
  static const double minVelocityDpPerSec = 40;
  static const double maxVelocityDpPerSec = 500;
  static const int maxTextLength = 512;
  static const int maxColorArgb = 0xFFFFFFFF;
  static const int roomCodeLength = 4;
  static final RegExp _roomCodePattern = RegExp(r'^[A-Z0-9]{4}$');

  static String encode(CrowdSyncQrFrame frame) {
    final safeVelocity = frame.velocityDpPerSec.isFinite &&
            frame.velocityDpPerSec > 0
        ? frame.velocityDpPerSec.clamp(minVelocityDpPerSec, maxVelocityDpPerSec)
        : 220.0;
    final safeText = frame.text.length > maxTextLength
        ? frame.text.substring(0, maxTextLength)
        : frame.text;
    final safeRows = frame.matrixRows.clamp(minMatrixRows, maxMatrixRows);
    final safeColor = frame.primaryColorArgb.clamp(0, maxColorArgb);

    return jsonEncode(<String, Object?>{
      'v': frame.protocolVersion,
      'r': frame.roomCode.trim().toUpperCase(),
      'txt': safeText,
      'n': frame.totalSlots.clamp(minTotalSlots, maxTotalSlots),
      't0': frame.sessionStartHostMs < 0 ? 0 : frame.sessionStartHostMs,
      'now': frame.hostNowMs < 0 ? 0 : frame.hostNowMs,
      'spd': safeVelocity,
      'rows': safeRows,
      'col': safeColor,
    });
  }

  static Result<CrowdSyncQrFrame, CrowdSyncFailure> decode(String raw) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return const Err(InvalidQrPayload());
    }

    if (decoded is! Map<String, Object?>) {
      return const Err(InvalidQrPayload());
    }

    final version = decoded['v'];
    if (version is! int) {
      return const Err(InvalidQrPayload());
    }
    if (version != CrowdSyncQrFrame.currentVersion) {
      return const Err(UnsupportedProtocolVersion());
    }

    final rawRoom = decoded['r'];
    if (rawRoom is! String) {
      return const Err(InvalidQrPayload());
    }
    final roomCode = rawRoom.trim().toUpperCase();
    if (!_roomCodePattern.hasMatch(roomCode)) {
      return const Err(InvalidQrPayload());
    }

    final text = decoded['txt'];
    if (text is! String || text.length > maxTextLength) {
      return const Err(InvalidQrPayload());
    }

    final totalSlots = decoded['n'];
    if (totalSlots is! int ||
        totalSlots < minTotalSlots ||
        totalSlots > maxTotalSlots) {
      return const Err(InvalidQrPayload());
    }

    final sessionStartHostMs = decoded['t0'];
    if (sessionStartHostMs is! int || sessionStartHostMs < 0) {
      return const Err(InvalidQrPayload());
    }

    final hostNowMs = decoded['now'];
    if (hostNowMs is! int || hostNowMs < 0) {
      return const Err(InvalidQrPayload());
    }

    final rawSpeed = decoded['spd'];
    if (rawSpeed is! num) {
      return const Err(InvalidQrPayload());
    }
    final velocityDpPerSec = rawSpeed.toDouble();
    if (!velocityDpPerSec.isFinite ||
        velocityDpPerSec < minVelocityDpPerSec ||
        velocityDpPerSec > maxVelocityDpPerSec) {
      return const Err(InvalidQrPayload());
    }

    final matrixRows = decoded['rows'];
    if (matrixRows is! int ||
        matrixRows < minMatrixRows ||
        matrixRows > maxMatrixRows) {
      return const Err(InvalidQrPayload());
    }

    final primaryColorArgb = decoded['col'];
    if (primaryColorArgb is! int ||
        primaryColorArgb < 0 ||
        primaryColorArgb > maxColorArgb) {
      return const Err(InvalidQrPayload());
    }

    return Ok(
      CrowdSyncQrFrame(
        protocolVersion: version,
        roomCode: roomCode,
        text: text,
        totalSlots: totalSlots,
        sessionStartHostMs: sessionStartHostMs,
        hostNowMs: hostNowMs,
        velocityDpPerSec: velocityDpPerSec,
        matrixRows: matrixRows,
        primaryColorArgb: primaryColorArgb,
      ),
    );
  }
}
