import 'dart:convert';

import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_models.dart';

abstract final class CrowdSyncPayloadCodec {
  static String encode(CrowdSyncQrFrame frame) {
    final safeVelocity =
        frame.velocityDpPerSec.isFinite && frame.velocityDpPerSec > 0
            ? frame.velocityDpPerSec
            : 220.0;

    return jsonEncode(<String, Object?>{
      'v': frame.protocolVersion,
      'r': frame.roomCode.trim(),
      'txt': frame.text,
      'n': frame.totalSlots,
      't0': frame.sessionStartHostMs,
      'now': frame.hostNowMs,
      'spd': safeVelocity,
      'rows': frame.matrixRows,
      'col': frame.primaryColorArgb,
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
    final roomCode = rawRoom.trim();
    if (roomCode.isEmpty || roomCode.length > 12) {
      return const Err(InvalidQrPayload());
    }

    final text = decoded['txt'];
    if (text is! String) {
      return const Err(InvalidQrPayload());
    }

    final totalSlots = decoded['n'];
    if (totalSlots is! int || totalSlots < 2 || totalSlots > 8) {
      return const Err(InvalidQrPayload());
    }

    final sessionStartHostMs = decoded['t0'];
    if (sessionStartHostMs is! int) {
      return const Err(InvalidQrPayload());
    }

    final hostNowMs = decoded['now'];
    if (hostNowMs is! int) {
      return const Err(InvalidQrPayload());
    }

    final rawSpeed = decoded['spd'];
    if (rawSpeed is! num) {
      return const Err(InvalidQrPayload());
    }
    final velocityDpPerSec = rawSpeed.toDouble();
    if (!velocityDpPerSec.isFinite || velocityDpPerSec <= 0) {
      return const Err(InvalidQrPayload());
    }

    final matrixRows = decoded['rows'];
    if (matrixRows is! int || matrixRows < 8 || matrixRows > 64) {
      return const Err(InvalidQrPayload());
    }

    final primaryColorArgb = decoded['col'];
    if (primaryColorArgb is! int) {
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
