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
    this.isPaused = false,
    super.key,
  });

  final BannerConfig config;
  final ShaderBundle? shaderBundle;
  final double beatLevel;
  final SyncScrollTiming? syncTiming;
  final bool isPaused;

  @override
  State<OpticalLedView> createState() => _OpticalLedViewState();
}

final class _ScrollRepaintNotifier extends ChangeNotifier {
  void notify() => notifyListeners();
}

class _OpticalLedViewState extends State<OpticalLedView>
    with SingleTickerProviderStateMixin {
  static const Duration _rasterThrottleWindow = Duration(milliseconds: 40);

  late final Ticker _ticker;
  final _ScrollRepaintNotifier _scrollNotifier = _ScrollRepaintNotifier();
  final Map<LedSurfaceType, ui.FragmentShader> _shaderCache = {};
  late ResolvedMatrixMetrics _metrics;
  RasterizedGlyphStrip? _glyphStrip;
  Timer? _rasterDebounce;
  bool _hasPendingTextRaster = false;
  Duration _lastElapsed = Duration.zero;
  double _scrollDp = 0;
  double _cycleDp = 0;
  int _rasterEpoch = 0;

  bool get _shouldTick =>
      !widget.isPaused &&
      (widget.syncTiming != null ||
          widget.config.scrollDirection != ScrollDirection.staticCenter);

  @override
  void initState() {
    super.initState();
    _metrics = SmartDistanceCalculator.resolve(widget.config);
    _ticker = createTicker(_onTick);
    _syncTicker();
    unawaited(_rerasterizeIfNeeded());
  }

  @override
  void didUpdateWidget(covariant OpticalLedView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shaderBundle != widget.shaderBundle) {
      _clearShaderCache(deferDispose: true);
    }

    final oldMetrics = _metrics;
    final newMetrics = widget.config == oldWidget.config
        ? oldMetrics
        : SmartDistanceCalculator.resolve(widget.config);
    _metrics = newMetrics;

    _syncTicker();

    final styleChanged = oldMetrics.matrixRows != newMetrics.matrixRows ||
        oldMetrics.fontWeight != newMetrics.fontWeight;
    final textChanged = oldWidget.config.activeText != widget.config.activeText;
    if (styleChanged) {
      _rasterDebounce?.cancel();
      _rasterDebounce = null;
      _hasPendingTextRaster = false;
      unawaited(_rerasterizeIfNeeded());
    } else if (textChanged) {
      _scheduleTextRasterize();
    }
  }

  void _syncTicker() {
    if (_shouldTick) {
      if (!_ticker.isActive) {
        _lastElapsed = Duration.zero;
        unawaited(_ticker.start());
      }
    } else if (_ticker.isActive) {
      _ticker.stop();
      _lastElapsed = Duration.zero;
      if (widget.config.scrollDirection == ScrollDirection.staticCenter) {
        _scrollDp = 0;
      }
    }
  }

  void _scheduleTextRasterize() {
    if (_rasterDebounce != null) {
      _hasPendingTextRaster = true;
      return;
    }
    _hasPendingTextRaster = false;
    unawaited(_rerasterizeIfNeeded());
    _rasterDebounce = Timer(_rasterThrottleWindow, _onRasterCooldownEnd);
  }

  void _onRasterCooldownEnd() {
    _rasterDebounce = null;
    if (!mounted) return;
    if (_hasPendingTextRaster) {
      _hasPendingTextRaster = false;
      unawaited(_rerasterizeIfNeeded());
      _rasterDebounce = Timer(_rasterThrottleWindow, _onRasterCooldownEnd);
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
    final metrics = _metrics;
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
    if (dtSec <= 0 || !_shouldTick) {
      return;
    }
    if (widget.syncTiming == null) {
      _scrollDp += _metrics.velocityDpPerSec * dtSec;
      if (_cycleDp > 0 && _scrollDp >= _cycleDp) {
        _scrollDp %= _cycleDp;
      }
    }
    _scrollNotifier.notify();
  }

  @override
  void dispose() {
    _rasterDebounce?.cancel();
    _rasterDebounce = null;
    _hasPendingTextRaster = false;
    _ticker.dispose();
    _scrollNotifier.dispose();
    _clearShaderCache(deferDispose: false);
    _glyphStrip?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final metrics = _metrics;
    final fragmentShader = _resolveShader(widget.config.surfaceType);

    final scene = OpticalLedScene(
      surfaceType: widget.config.surfaceType,
      dotMaskShape: widget.config.dotMaskShape,
      matrixRows: metrics.matrixRows,
      scrollCellX: 0,
      scrollCellY: 0,
      beatLevel: widget.beatLevel,
      isMirrored: widget.config.isMirrored,
      primaryColor: widget.config.primaryColor,
      secondaryColor: widget.config.secondaryColor,
      backgroundColor: metrics.effectiveBackgroundColor,
      flapProgress: 0,
      fallbackText: widget.config.activeText,
    );

    return Semantics(
      label: l10n.ledPreviewSemantics(widget.config.activeText),
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: OpticalLedPainter(
              scene: scene,
              glyphImage: _glyphStrip?.image,
              fragmentShader: fragmentShader,
              repaint: _scrollNotifier,
              resolveScrollCells: _resolveScrollCellsForSize,
            ),
          ),
        ),
      ),
    );
  }

  ({double cellX, double cellY}) _resolveScrollCellsForSize(Size size) {
    final metrics = _metrics;
    final cellDp = size.height > 0 ? size.height / metrics.matrixRows : 8.0;
    final repeatWidthCells =
        (_glyphStrip?.widthCells ?? metrics.matrixRows * 2).toDouble();
    final repeatHeightCells =
        (_glyphStrip?.heightCells ?? metrics.matrixRows).toDouble();
    final repeatCells = switch (widget.config.scrollDirection) {
      ScrollDirection.left || ScrollDirection.right => repeatWidthCells,
      ScrollDirection.up || ScrollDirection.down => repeatHeightCells,
      ScrollDirection.staticCenter => 0.0,
    };
    _cycleDp = cellDp > 0 && repeatCells > 0 ? repeatCells * cellDp : 0;

    final timing = widget.syncTiming;
    if (timing != null) {
      final viewportAspectRatio =
          size.width > 0 && size.height > 0 ? size.width / size.height : null;
      return SyncedScrollMath.computeLocalScrollOffset(
        timing: timing,
        direction: widget.config.scrollDirection,
        velocityCellsPerSec: cellDp > 0 ? metrics.velocityDpPerSec / cellDp : 0,
        repeatWidthCells: repeatWidthCells,
        repeatHeightCells: repeatHeightCells,
        matrixRows: metrics.matrixRows,
        viewportAspectRatio: viewportAspectRatio,
      );
    }
    final deltaCells = cellDp > 0 ? _scrollDp / cellDp : 0.0;
    return switch (widget.config.scrollDirection) {
      ScrollDirection.left => (cellX: deltaCells, cellY: 0.0),
      ScrollDirection.right => (cellX: -deltaCells, cellY: 0.0),
      ScrollDirection.up => (cellX: 0.0, cellY: deltaCells),
      ScrollDirection.down => (cellX: 0.0, cellY: -deltaCells),
      ScrollDirection.staticCenter => (cellX: 0.0, cellY: 0.0),
    };
  }
}
