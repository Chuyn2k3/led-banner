import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/domain/smart_distance_calculator.dart';
import 'package:led_banner_studio/features/led_engine/domain/synced_scroll_math.dart';
import 'package:led_banner_studio/features/led_engine/presentation/optical_led_painter.dart';
import 'package:led_banner_studio/features/led_engine/rendering/glyph_matrix_rasterizer.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';

class OpticalLedView extends StatefulWidget {
  const OpticalLedView({
    required this.config,
    this.shaderBundle,
    this.beatLevel = 0.0,
    this.syncTiming,
    super.key,
  });

  final BannerConfig config;
  final ShaderBundle? shaderBundle;
  final double beatLevel;
  final SyncScrollTiming? syncTiming;

  @override
  State<OpticalLedView> createState() => _OpticalLedViewState();
}

class _OpticalLedViewState extends State<OpticalLedView>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final Map<LedSurfaceType, ui.FragmentShader> _shaderCache = {};
  RasterizedGlyphStrip? _glyphStrip;
  Duration _lastElapsed = Duration.zero;
  double _scrollDp = 0;
  double _cycleDp = 0;
  int _rasterEpoch = 0;
  int _syncTick = 0;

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
    if (oldWidget.shaderBundle != widget.shaderBundle) {
      _clearShaderCache(deferDispose: true);
    }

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

  ui.FragmentShader? _resolveShader(LedSurfaceType type) {
    final bundle = widget.shaderBundle;
    if (bundle == null) return null;
    return _shaderCache.putIfAbsent(type, () => bundle.shaderFor(type));
  }

  void _clearShaderCache({required bool deferDispose}) {
    if (_shaderCache.isEmpty) return;
    final oldShaders = _shaderCache.values.toList(growable: false);
    _shaderCache.clear();
    if (deferDispose) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final shader in oldShaders) {
          shader.dispose();
        }
      });
    } else {
      for (final shader in oldShaders) {
        shader.dispose();
      }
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
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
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
      if (widget.syncTiming != null) {
        _syncTick = (_syncTick + 1) & 0x3FFFFFFF;
      } else {
        _scrollDp += metrics.velocityDpPerSec * dtSec;
        if (_cycleDp > 0 && _scrollDp >= _cycleDp) {
          _scrollDp %= _cycleDp;
        }
      }
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clearShaderCache(deferDispose: false);
    _glyphStrip?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final metrics = SmartDistanceCalculator.resolve(widget.config);
    final fragmentShader = _resolveShader(widget.config.surfaceType);

    return Semantics(
      label: l10n.ledPreviewSemantics(widget.config.activeText),
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final cellDp = constraints.maxHeight > 0
                ? constraints.maxHeight / metrics.matrixRows
                : 8.0;
            final repeatCells = switch (widget.config.scrollDirection) {
              ScrollDirection.left ||
              ScrollDirection.right =>
                (_glyphStrip?.widthCells ?? metrics.matrixRows * 2).toDouble(),
              ScrollDirection.up ||
              ScrollDirection.down =>
                (_glyphStrip?.heightCells ?? metrics.matrixRows).toDouble(),
              ScrollDirection.staticCenter => 0.0,
            };
            _cycleDp = cellDp > 0 && repeatCells > 0 ? repeatCells * cellDp : 0;

            final viewportAspectRatio = (constraints.maxWidth.isFinite &&
                    constraints.maxHeight.isFinite &&
                    constraints.maxWidth > 0 &&
                    constraints.maxHeight > 0)
                ? constraints.maxWidth / constraints.maxHeight
                : null;
            final (cellX, cellY) = _resolveScrollCells(
              cellDp: cellDp,
              metrics: metrics,
              viewportAspectRatio: viewportAspectRatio,
            );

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
                  fragmentShader: fragmentShader,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  (double, double) _resolveScrollCells({
    required double cellDp,
    required ResolvedMatrixMetrics metrics,
    double? viewportAspectRatio,
  }) {
    final timing = widget.syncTiming;
    if (timing != null) {
      final offset = SyncedScrollMath.computeLocalScrollOffset(
        timing: timing,
        direction: widget.config.scrollDirection,
        velocityCellsPerSec: cellDp > 0 ? metrics.velocityDpPerSec / cellDp : 0,
        repeatWidthCells:
            (_glyphStrip?.widthCells ?? metrics.matrixRows * 2).toDouble(),
        repeatHeightCells:
            (_glyphStrip?.heightCells ?? metrics.matrixRows).toDouble(),
        matrixRows: metrics.matrixRows,
        viewportAspectRatio: viewportAspectRatio,
      );
      return (offset.cellX, offset.cellY);
    }
    final deltaCells = cellDp > 0 ? _scrollDp / cellDp : 0.0;
    return switch (widget.config.scrollDirection) {
      ScrollDirection.left => (deltaCells, 0.0),
      ScrollDirection.right => (-deltaCells, 0.0),
      ScrollDirection.up => (0.0, deltaCells),
      ScrollDirection.down => (0.0, -deltaCells),
      ScrollDirection.staticCenter => (0.0, 0.0),
    };
  }
}
