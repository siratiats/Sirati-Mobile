import 'dart:async';
import 'dart:ui' show FrameTiming, ImageFilter, PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/network/analytics_service.dart';
import 'package:sirati/shared/theme/app_theme.dart';

/// Visual treatment of a [GlassSurface] pane.
enum GlassVariant {
  /// Standard frosted glass pane (cards, sheets, headers).
  regular,

  /// Elevated floating glass capsule or dock with richer blur and deeper
  /// ambient shadow.
  floating,

  /// Edge-to-edge pinned bar (app bars, toolbars).
  bar,
}

/// A frosted-glass pane: whatever is behind it is blurred and tinted with
/// the theme's glass fill, framed by a directional Liquid Glass specular rim,
/// continuous squircle corners, and a soft lift.
///
/// The pane is drawn solid instead, with a firm outline and no blur, when the
/// phone asks for more contrast ([MediaQueryData.highContrast]) or when
/// [GlassQuality] has found this phone too slow for blur.
///
/// Whatever the mode, the widgets inside sit at the same place in the tree,
/// so switching between glass, solid and clear never resets them (typed text,
/// scroll position and focus in a sheet survive).
class GlassSurface extends StatefulWidget {
  const GlassSurface({
    super.key,
    required this.borderRadius,
    required this.child,
    this.elevated = true,
    this.showBorder = true,
    this.strength = 1,
    this.blurSigma,
    this.variant = GlassVariant.regular,
    this.suspendWhenModalOpen = true,
  });

  final BorderRadius borderRadius;
  final Widget child;

  /// Floating panes cast a soft shadow; panes that sit on an edge do not.
  final bool elevated;

  /// Floating panes draw a hairline specular glass rim; edge-to-edge bars omit it.
  final bool showBorder;

  /// 0 (clear, no glass at all) to 1 (full glass). Fading glass in or out
  /// animates this, never an opacity over the pane: blur inside an opacity
  /// layer would have nothing to blur, then pop on at the end.
  final double strength;

  /// Optional explicit blur strength at full [strength]. When `null`, uses
  /// [floatingBlurSigma] for [GlassVariant.floating] and [defaultBlurSigma]
  /// for [GlassVariant.regular] and [GlassVariant.bar].
  final double? blurSigma;

  /// Visual glass treatment (regular, floating, or bar).
  final GlassVariant variant;

  /// Whether this surface suspends its live [BackdropFilter] pass while a
  /// modal sheet ([GlassQuality.modalDepth] > 0) is open above it.
  final bool suspendWhenModalOpen;

  /// At 88% tint more blur is invisible on regular panes, and every extra step costs.
  static const defaultBlurSigma = 12.0;

  /// Richer blur for [GlassVariant.floating] capsules and docks.
  static const floatingBlurSigma = 18.0;

  /// Base blur sigma before [GlassQuality.lite] and [strength] scaling.
  double get effectiveBlurSigma =>
      blurSigma ??
      (variant == GlassVariant.floating
          ? floatingBlurSigma
          : defaultBlurSigma);

  /// Composes Gaussian blur with a subtle Rec. 709 saturation boost so
  /// Liquid Glass refractions look luminous rather than dull grey.
  static ImageFilter _vibrantBlurFilter(double sigma, double strength) {
    final saturation = 1.0 + 0.35 * strength;
    final inv = 1.0 - saturation;
    final sr = inv * 0.2126;
    final sg = inv * 0.7152;
    final sb = inv * 0.0722;
    return ImageFilter.compose(
      outer: ColorFilter.matrix(<double>[
        sr + saturation, sg, sb, 0, 0,
        sr, sg + saturation, sb, 0, 0,
        sr, sg, sb + saturation, 0, 0,
        0, 0, 0, 1, 0,
      ]),
      inner: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
    );
  }

  /// Whether glass is drawn solid for this context. Only [GlassSurface]
  /// itself rebuilds when [GlassQuality.solid] changes; other callers read a
  /// snapshot.
  static bool solid(BuildContext context) =>
      (MediaQuery.maybeHighContrastOf(context) ?? false) ||
      GlassQuality.solid.value;

  @override
  State<GlassSurface> createState() => _GlassSurfaceState();
}

class _GlassSurfaceState extends State<GlassSurface> {
  /// Whether this pane is currently counted as visible blur.
  bool _counted = false;

  /// Whether this pane wanted to blur on its last build but yielded to
  /// [GlassQuality.maxConcurrentBlurs].
  bool _suspendedByBudget = false;

  @override
  void initState() {
    super.initState();
    GlassQuality.ensureWatching();
    GlassQuality.solid.addListener(_onQuality);
    GlassQuality.lite.addListener(_onQuality);
    GlassQuality.modalDepth.addListener(_onModalDepthChanged);
    GlassQuality._budgetFreed.addListener(_onBudgetFreed);
  }

  void _onQuality() => setState(() {});

  void _onModalDepthChanged() {
    if (GlassQuality.modalDepth.value > 0 && widget.suspendWhenModalOpen) {
      // Release our blur slot immediately before the modal route builds in the
      // same frame, regardless of tree-depth build order.
      _count(false);
    }
    if (mounted) setState(() {});
  }

  void _onBudgetFreed() {
    if (_suspendedByBudget && mounted) {
      setState(() {});
    }
  }

  void _count(bool blurring) {
    if (blurring == _counted) return;
    _counted = blurring;
    GlassQuality._visibleBlur += blurring ? 1 : -1;
    if (!blurring && GlassQuality._visibleBlur < GlassQuality.maxConcurrentBlurs) {
      GlassQuality._scheduleBudgetFreedNotification();
    }
  }

  @override
  void dispose() {
    _count(false);
    GlassQuality.solid.removeListener(_onQuality);
    GlassQuality.lite.removeListener(_onQuality);
    GlassQuality.modalDepth.removeListener(_onModalDepthChanged);
    GlassQuality._budgetFreed.removeListener(_onBudgetFreed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final t = widget.strength.clamp(0.0, 1.0);
    final solid = GlassSurface.solid(context);
    final tickerEnabled = TickerMode.valuesOf(context).enabled;
    final modalSuspended =
        GlassQuality.modalDepth.value > 0 && widget.suspendWhenModalOpen;
    final othersBlurring = GlassQuality._visibleBlur - (_counted ? 1 : 0);
    final budgetExceeded = othersBlurring >= GlassQuality.maxConcurrentBlurs;
    final wantBlur = t > 0 && !solid && !modalSuspended;
    final blur = wantBlur && !budgetExceeded;
    _suspendedByBudget = wantBlur && budgetExceeded && tickerEnabled;
    _count(blur && tickerEnabled);
    final scale = GlassQuality.lite.value ? GlassQuality.liteBlurScale : 1.0;
    final sigma = widget.effectiveBlurSigma * scale * t;
    final radius = widget.borderRadius;
    final textDirection = Directionality.maybeOf(context);

    // True iOS capsule for pill radii, continuous squircle smoothing for rounded
    // panes, and fast rectangle for full-bleed edge-to-edge bars (`zero`).
    final isCapsule = radius.topLeft.x >= AppRadius.capsule &&
        radius.topRight.x >= AppRadius.capsule &&
        radius.bottomLeft.x >= AppRadius.capsule &&
        radius.bottomRight.x >= AppRadius.capsule;
    final ShapeBorder shape = radius == BorderRadius.zero
        ? const RoundedRectangleBorder()
        : isCapsule
            ? const StadiumBorder()
            : ContinuousRectangleBorder(borderRadius: radius);

    final filter = blur && !GlassQuality.lite.value
        ? GlassSurface._vibrantBlurFilter(sigma, t)
        : ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);

    final Color fill;
    if (t == 0) {
      fill = c.surface.withValues(alpha: 0);
    } else if (solid) {
      fill = c.surface.withValues(alpha: t);
    } else {
      fill = c.glassFill.withValues(alpha: c.glassFill.a * t);
    }

    final baseShadows = widget.variant == GlassVariant.floating
        ? c.glassFloatingShadow
        : c.glassShadow;
    final shadows = widget.elevated && t > 0 && !solid
        ? [
            for (final s in baseShadows)
              s.copyWith(color: s.color.withValues(alpha: s.color.a * t)),
          ]
        : const <BoxShadow>[];

    final specularColors = [
      for (final col in c.glassSpecularRimColors)
        col.withValues(alpha: col.a * t),
    ];

    // One shape for every mode: only values change, never the tree.
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        shadows: shadows,
      ),
      child: ClipPath(
        clipper: ShapeBorderClipper(
          shape: shape,
          textDirection: textDirection,
        ),
        clipBehavior: t == 0 ? Clip.none : Clip.antiAlias,
        child: BackdropFilter(
          enabled: blur,
          filter: filter,
          child: DecoratedBox(
            decoration: BoxDecoration(color: fill),
            child: CustomPaint(
              foregroundPainter: _GlassRimPainter(
                shape: shape,
                textDirection: textDirection,
                showBorder: widget.showBorder && t > 0,
                solid: solid,
                solidColor: c.outline.withValues(alpha: t),
                specularColors: specularColors,
                topHighlightColor: c.glassSpecularTop.withValues(
                  alpha: c.glassSpecularTop.a * t,
                ),
              ),
              // Rows and buttons inside paint their ink on this clear
              // Material, above the tint, so taps stay visible.
              child: Material(
                type: MaterialType.transparency,
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints the directional iOS 26/27 Liquid Glass specular highlight rim along
/// the surface's [shape], falling back to a solid high-contrast outline when
/// [solid] is true.
class _GlassRimPainter extends CustomPainter {
  const _GlassRimPainter({
    required this.shape,
    required this.textDirection,
    required this.showBorder,
    required this.solid,
    required this.solidColor,
    required this.specularColors,
    required this.topHighlightColor,
  });

  final ShapeBorder shape;
  final TextDirection? textDirection;
  final bool showBorder;
  final bool solid;
  final Color solidColor;
  final List<Color> specularColors;
  final Color topHighlightColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (!showBorder || size.isEmpty) return;
    final rect = Offset.zero & size;
    final strokeRect = rect.deflate(0.5);
    if (strokeRect.isEmpty) return;

    final path = shape.getOuterPath(strokeRect, textDirection: textDirection);
    if (solid) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..isAntiAlias = true
        ..color = solidColor;
      canvas.drawPath(path, paint);
      return;
    }

    // Directional top-to-bottom specular rim following the curved bezel.
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..isAntiAlias = true
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: specularColors,
        stops: const [0.0, 0.45, 1.0],
      ).createShader(rect);
    canvas.drawPath(path, rimPaint);

    // Subtle upper-bezel catchlight along the top curve for liquid refraction.
    if (size.height >= 8) {
      final catchlightRect = rect.deflate(1.25);
      if (!catchlightRect.isEmpty) {
        final innerPath = shape.getOuterPath(
          catchlightRect,
          textDirection: textDirection,
        );
        final catchlightPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.75
          ..isAntiAlias = true
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              topHighlightColor.withValues(alpha: topHighlightColor.a * 0.45),
              topHighlightColor.withValues(alpha: 0),
            ],
            stops: const [0.0, 0.28],
          ).createShader(rect);
        canvas.drawPath(innerPath, catchlightPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GlassRimPainter oldDelegate) =>
      shape != oldDelegate.shape ||
      textDirection != oldDelegate.textDirection ||
      showBorder != oldDelegate.showBorder ||
      solid != oldDelegate.solid ||
      solidColor != oldDelegate.solidColor ||
      topHighlightColor != oldDelegate.topHighlightColor ||
      !listEquals(specularColors, oldDelegate.specularColors);
}

/// Decides, per phone, whether glass is affordable.
///
/// While glass is actually blurring on screen it watches how long frames take
/// to draw. When this phone keeps missing its frame budget (at its own
/// refresh rate), the decision "solid" is saved and applied from the next
/// launch, so glass never flips under the user's finger mid-session.
///
/// Only in release and profile builds: debug builds are always slow.
abstract final class GlassQuality {
  /// Hard budget cap on simultaneously active [BackdropFilter] blur passes.
  static const int maxConcurrentBlurs = 2;

  /// Number of currently open modal glass sheets. Background [GlassSurface]s
  /// with [GlassSurface.suspendWhenModalOpen] suspend their blur while `> 0`.
  static final ValueNotifier<int> modalDepth = ValueNotifier<int>(0);

  /// True when glass should be drawn solid on this phone.
  static final solid = ValueNotifier<bool>(false);

  /// True when a high-refresh-rate display (e.g. 90/120Hz Android) steps down
  /// to a lighter blur sigma ([liteBlurScale]) to stay smooth without losing
  /// the frosted glass aesthetic.
  static final lite = ValueNotifier<bool>(false);

  /// Blur multiplier applied in [lite] mode (12 -> 6 sigma).
  static const liteBlurScale = 0.5;

  /// Frames per measured window.
  static const window = 60;

  /// Frames ignored after watching starts (first-launch shader warm-up,
  /// splash to Home).
  static const warmUpFrames = 300;

  /// Slow windows in a row before the phone is judged too slow.
  static const slowWindowsToSwitch = 3;

  /// Moderate-load windows on >60Hz displays before stepping down to [lite].
  static const liteWindowsToSwitch = 2;

  /// A window is slow when its 90th-percentile raster time is above this
  /// share of one frame at the display's refresh rate.
  static const budgetShare = .85;

  /// Moderate-load threshold on >60Hz displays (72% of frame budget).
  static const liteBudgetShare = .72;

  static const _prefsKey = 'glass_quality.solid';
  static const _litePrefsKey = 'glass_quality.lite';

  static bool _watching = false;
  static final _frames = <Duration>[];
  static int _slowWindows = 0;
  static int _liteWindows = 0;
  static int _seen = 0;
  static int _visibleBlur = 0;
  static double _refreshRate = 60;
  static final _BudgetSignal _budgetFreed = _BudgetSignal();
  static bool _budgetNotifyScheduled = false;

  static void _scheduleBudgetFreedNotification() {
    if (_budgetNotifyScheduled) return;
    _budgetNotifyScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _budgetNotifyScheduled = false;
      _budgetFreed.notify();
    });
  }

  /// Whether this session has already judged the phone too slow (saved for
  /// the next launch).
  @visibleForTesting
  static bool tooSlow = false;

  /// Lets tests run the watcher in a debug build.
  @visibleForTesting
  static bool debugWatchInDebug = false;

  /// Raster budget for one frame on this display.
  static Duration get budget => Duration(
        microseconds: (1e6 / _refreshRate * budgetShare).round(),
      );

  /// Starts watching frame times (once), after applying a decision saved by
  /// an earlier launch.
  static void ensureWatching() {
    if (_watching || (kDebugMode && !debugWatchInDebug)) return;
    _watching = true;
    final rate =
        PlatformDispatcher.instance.views.firstOrNull?.display.refreshRate;
    if (rate != null && rate > 0) _refreshRate = rate;
    unawaited(_loadSaved());
    SchedulerBinding.instance.addTimingsCallback(onTimings);
  }

  static Future<void> _loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_prefsKey) ?? false) {
        tooSlow = true;
        // Applied before Home settles on launch, not mid-use.
        solid.value = true;
      } else if (prefs.getBool(_litePrefsKey) ?? false) {
        lite.value = true;
      }
    } catch (_) {
      // No storage: keep glass.
    }
  }

  /// The engine's frame timings callback.
  @visibleForTesting
  static void onTimings(List<FrameTiming> timings) =>
      report([for (final t in timings) t.rasterDuration]);

  /// Feeds raster times in. Frames only count while glass is blurring on
  /// screen and after the warm-up.
  @visibleForTesting
  static void report(List<Duration> rasterTimes) {
    if (tooSlow) return;
    for (final d in rasterTimes) {
      _seen++;
      if (_seen <= warmUpFrames || _visibleBlur <= 0) continue;
      _frames.add(d);
      if (_frames.length < window) continue;
      final sorted = [..._frames]..sort();
      _frames.clear();
      final p90 = sorted[(sorted.length * .9).floor().clamp(0, window - 1)];
      if (!lite.value && _refreshRate > 60) {
        final liteCap = Duration(
          microseconds: (1e6 / _refreshRate * liteBudgetShare).round(),
        );
        _liteWindows = p90 > liteCap ? _liteWindows + 1 : 0;
        if (_liteWindows >= liteWindowsToSwitch) {
          lite.value = true;
          unawaited(_saveLite());
        }
      }
      _slowWindows = p90 > budget ? _slowWindows + 1 : 0;
      if (_slowWindows >= slowWindowsToSwitch) {
        tooSlow = true;
        unawaited(_save(p90));
        return;
      }
    }
  }

  static Future<void> _saveLite() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_litePrefsKey, true);
    } catch (_) {
      // Not saved: the next launch measures again.
    }
  }

  static Future<void> _save(Duration p90) async {
    unawaited(AnalyticsService.logEvent('glass_solid_fallback', {
      'raster_p90_ms': p90.inMicroseconds / 1000,
      'refresh_rate': _refreshRate,
    }));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefsKey, true);
    } catch (_) {
      // Not saved: the next launch measures again.
    }
  }

  /// Back to the starting state, for tests.
  @visibleForTesting
  static void reset({double refreshRate = 60}) {
    solid.value = false;
    lite.value = false;
    modalDepth.value = 0;
    tooSlow = false;
    _frames.clear();
    _slowWindows = 0;
    _liteWindows = 0;
    _seen = 0;
    _refreshRate = refreshRate;
  }

  /// Pretends glass is (or is not) blurring on screen, for tests that feed
  /// [report] without a widget tree.
  @visibleForTesting
  static set debugVisibleBlur(int count) => _visibleBlur = count;

  /// How many glass panes are blurring on screen now, for tests.
  @visibleForTesting
  static int get visibleBlur => _visibleBlur;

  /// Number of simultaneously active [BackdropFilter] passes, for tests.
  @visibleForTesting
  static int get activeBlurCount => _visibleBlur;

  /// Re-reads the saved decision, for tests.
  @visibleForTesting
  static Future<void> debugLoadSaved() => _loadSaved();
}

class _BudgetSignal extends ChangeNotifier {
  void notify() => notifyListeners();
}
