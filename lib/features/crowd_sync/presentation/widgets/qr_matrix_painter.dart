import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';
import 'package:qr/qr.dart';

@immutable
final class DynamicQrCard extends StatelessWidget {
  const DynamicQrCard({
    required this.data,
    super.key,
    this.size = 180,
    this.semanticLabel,
  });

  final String data;
  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final safeSize = size.isFinite && size > 0 ? size : 180.0;
    final qrImage = _buildQrImageOrNull(data);

    return Semantics(
      image: true,
      label: semanticLabel,
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: SizedBox.square(
            dimension: safeSize,
            child: qrImage == null
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      color: StudioTokens.surfaceControl,
                      border: Border.all(color: StudioTokens.borderHairline),
                      borderRadius: StudioTokens.radiusMd,
                    ),
                    child: Center(
                      child: Icon(
                        CupertinoIcons.qrcode,
                        color: StudioTokens.textSecondary,
                        size: safeSize * 0.4,
                      ),
                    ),
                  )
                : CustomPaint(
                    painter: _QrMatrixPainter(
                      data: data,
                      qrImage: qrImage,
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  static QrImage? _buildQrImageOrNull(String rawData) {
    if (rawData.trim().isEmpty) {
      return null;
    }
    try {
      final qrCode = QrCode.fromData(
        data: rawData,
        errorCorrectLevel: QrErrorCorrectLevel.L,
      );
      return QrImage(qrCode);
    } on InputTooLongException {
      return null;
    }
  }
}

final class _QrMatrixPainter extends CustomPainter {
  const _QrMatrixPainter({
    required this.data,
    required this.qrImage,
  });

  static const int _quietZoneModules = 2;
  static final Paint _backgroundPaint = Paint()
    ..color = StudioTokens.glyphMaskWhite;
  static final Paint _darkPaint = Paint()
    ..color = StudioTokens.canvasPureBlack
    ..isAntiAlias = false;

  final String data;
  final QrImage qrImage;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, _backgroundPaint);

    final moduleCount = qrImage.moduleCount;
    if (moduleCount <= 0) return;

    final totalModules = moduleCount + (_quietZoneModules * 2);
    final side = math.min(size.width, size.height);
    if (side <= 0) return;

    final moduleSize = side / totalModules;
    final originX = (size.width - side) / 2;
    final originY = (size.height - side) / 2;

    final path = Path();
    for (var row = 0; row < moduleCount; row++) {
      final top = originY + (row + _quietZoneModules) * moduleSize;
      final bottom = originY + (row + _quietZoneModules + 1) * moduleSize;
      for (var col = 0; col < moduleCount; col++) {
        if (!qrImage.isDark(row, col)) continue;
        final left = originX + (col + _quietZoneModules) * moduleSize;
        final right = originX + (col + _quietZoneModules + 1) * moduleSize;
        path.addRect(Rect.fromLTRB(left, top, right, bottom));
      }
    }
    canvas.drawPath(path, _darkPaint);
  }

  @override
  bool shouldRepaint(covariant _QrMatrixPainter oldDelegate) {
    return oldDelegate.data != data;
  }
}
