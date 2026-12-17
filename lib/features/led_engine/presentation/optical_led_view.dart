import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/domain/smart_distance_calculator.dart';
import 'package:led_banner_studio/features/led_engine/presentation/optical_led_painter.dart';
import 'package:led_banner_studio/features/led_engine/rendering/glyph_matrix_rasterizer.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';

class OpticalLedView extends StatefulWidget {
  const OpticalLedView({
    required this.config,
    this.shaderBundle,
    this.beatLevel = 0.0,
    super.key,
  });

  final BannerConfig config;
  final ShaderBundle? shaderBundle;
  final double beatLevel;

  @override
  State<OpticalLedView> createState() => _OpticalLedViewState();
}

class _OpticalLedViewState extends State<OpticalLedView>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  RasterizedGlyphStrip? _glyphStrip;
  Duration _lastElapsed = Duration.zero;
  double _scrollDp = 0;
  int _rasterEpoch = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    if (widget.config.scrollDirection != ScrollDirection.staticCenter) {
      unawaited(_ticker.start());
    }
    unawaited(_rerasterizeIfNeeded());
  }

  @override
  void didUpdateWidget(covariant OpticalLedView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.config.scrollDirection == ScrollDirection.staticCenter) {
      if (_ticker.isActive) {
        _ticker.stop();
        _lastElapsed = Duration.zero;
        _scrollDp = 0;
      }
    } else if (!_ticker.isActive) {
      _lastElapsed = Duration.zero;
      unawaited(_ticker.start());
    }

    final oldMetrics = SmartDistanceCalculator.resolve(oldWidget.config);
    final newMetrics = SmartDistanceCalculator.resolve(widget.config);
    if (oldWidget.config.activeText != widget.config.activeText ||
        oldMetrics.matrixRows != newMetrics.matrixRows ||
        oldMetrics.fontWeight != newMetrics.fontWeight) {
      unawaited(_rerasterizeIfNeeded());
    }
  }

  Future<void> _rerasterizeIfNeeded() async {
    final epoch = ++_rasterEpoch;
    final metrics = SmartDistanceCalculator.resolve(widget.config);
    final nextStrip = await GlyphMatrixRasterizer.rasterize(
      text: widget.config.activeText,
      matrixRows: metrics.matrixRows,
      fontWeight: metrics.fontWeight,
    );
    if (!mounted || epoch != _rasterEpoch) {
      nextStrip.dispose();
      return;
    }
    final previous = _glyphStrip;
    setState(() {
      _glyphStrip = nextStrip;
    });
    previous?.dispose();
  }

  void _onTick(Duration elapsed) {
    final dtSec = _lastElapsed == Duration.zero
        ? 0.0
        : (elapsed - _lastElapsed).inMicroseconds / 1e6;
    _lastElapsed = elapsed;
    if (dtSec <= 0 ||
        widget.config.scrollDirection == ScrollDirection.staticCenter) {
      return;
    }
    final metrics = SmartDistanceCalculator.resolve(widget.config);
    setState(() {
      _scrollDp = (_scrollDp + metrics.velocityDpPerSec * dtSec) % 100000.0;
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    _glyphStrip?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final metrics = SmartDistanceCalculator.resolve(widget.config);

    return Semantics(
      label: l10n.ledPreviewSemantics(widget.config.activeText),
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final cellDp = constraints.maxHeight > 0
                ? constraints.maxHeight / metrics.matrixRows
                : 8.0;
            final deltaCells = cellDp > 0 ? _scrollDp / cellDp : 0.0;
            final (cellX, cellY) = switch (widget.config.scrollDirection) {
              ScrollDirection.left => (deltaCells, 0.0),
              ScrollDirection.right => (-deltaCells, 0.0),
              ScrollDirection.up => (0.0, deltaCells),
              ScrollDirection.down => (0.0, -deltaCells),
              ScrollDirection.staticCenter => (0.0, 0.0),
            };

            final scene = OpticalLedScene(
              surfaceType: widget.config.surfaceType,
              dotMaskShape: widget.config.dotMaskShape,
              matrixRows: metrics.matrixRows,
              scrollCellX: cellX,
              scrollCellY: cellY,
              beatLevel: widget.beatLevel,
              isMirrored: widget.config.isMirrored,
              primaryColor: widget.config.primaryColor,
              secondaryColor: widget.config.secondaryColor,
              backgroundColor: metrics.effectiveBackgroundColor,
              flapProgress: 0,
              fallbackText: widget.config.activeText,
            );

            return RepaintBoundary(
              child: CustomPaint(
                size: Size.infinite,
                painter: OpticalLedPainter(
                  scene: scene,
                  glyphImage: _glyphStrip?.image,
                  shaderBundle: widget.shaderBundle,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
