import 'package:flutter/material.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';

/// Pinned top of Home. At rest it is see-through, exactly like the page.
/// Once the page scrolls under it, a frosted glass pane fades in continuously
/// behind [child] so the pill stays readable over the cards below.
///
/// With [collapseAfter], the header also exposes continuous collapse progress
/// (`0.0..1.0`) through [progressOf] (and backward-compatible [collapsedOf])
/// as the large title placed right after this header scrolls under it.
///
/// Driven purely by [ValueNotifier]s inside [RepaintBoundary] so scrolling
/// causes zero full-header rebuilds.
class HomeGlassHeader extends StatefulWidget {
  const HomeGlassHeader({super.key, required this.child, this.collapseAfter});

  final Widget child;

  /// The large title that scrolls in right after this header.
  final GlobalKey? collapseAfter;

  /// Key of the glass pane, for tests.
  static const glassKey = ValueKey('home-header-glass');

  /// Continuous collapse progress (`0.0` at rest -> `1.0` once the large title
  /// has scrolled fully under the header). Returns `0.0` outside a
  /// [HomeGlassHeader].
  static double progressOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_HeaderProgressScope>()
          ?.notifier
          ?.value ??
      0.0;

  /// Whether the large title has scrolled under the header. False outside
  /// a [HomeGlassHeader].
  static bool collapsedOf(BuildContext context) => progressOf(context) >= 1.0;

  @override
  State<HomeGlassHeader> createState() => _HomeGlassHeaderState();
}

class _HomeGlassHeaderState extends State<HomeGlassHeader> {
  ScrollPosition? _position;
  final ValueNotifier<double> _strength = ValueNotifier<double>(0.0);
  final ValueNotifier<double> _collapseProgress = ValueNotifier<double>(0.0);

  /// Scroll distance over which the glass header reaches full strength.
  static const _scrollRamp = 24.0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (position == _position) return;
    _position?.removeListener(_onScroll);
    _position = position?..addListener(_onScroll);
    _onScroll();
  }

  void _onScroll() {
    final p = _position;
    final nextStrength = (p == null || !p.hasPixels || !p.hasContentDimensions)
        ? 0.0
        : ((p.pixels - p.minScrollExtent) / _scrollRamp).clamp(0.0, 1.0);
    final nextCollapse = _computeCollapseProgress(p);
    if ((nextStrength - _strength.value).abs() > 0.001 ||
        (nextStrength == 0.0 && _strength.value != 0.0) ||
        (nextStrength == 1.0 && _strength.value != 1.0)) {
      _strength.value = nextStrength;
    }
    if ((nextCollapse - _collapseProgress.value).abs() > 0.001 ||
        (nextCollapse == 0.0 && _collapseProgress.value != 0.0) ||
        (nextCollapse == 1.0 && _collapseProgress.value != 1.0)) {
      _collapseProgress.value = nextCollapse;
    }
  }

  /// The title follows this pinned header in the scroll view; continuous
  /// collapse ramps from 0.0 -> 1.0 across the second half of its height so
  /// the compact title settles smoothly as the large title slides beneath.
  double _computeCollapseProgress(ScrollPosition? p) {
    final title = widget.collapseAfter?.currentContext?.findRenderObject();
    if (p == null ||
        !p.hasPixels ||
        title is! RenderBox ||
        !title.hasSize ||
        title.size.height <= 0) {
      return 0.0;
    }
    final scrolled = p.pixels - p.minScrollExtent;
    final height = title.size.height;
    final start = height * 0.5;
    final span = height - start;
    if (span <= 0) return scrolled >= height ? 1.0 : 0.0;
    return ((scrolled - start) / span).clamp(0.0, 1.0);
  }

  @override
  void dispose() {
    _position?.removeListener(_onScroll);
    _strength.dispose();
    _collapseProgress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              // The glass itself fades in (tint and blur together); an opacity
              // over a blur would show tint first and pop the blur on at the end.
              child: ValueListenableBuilder<double>(
                valueListenable: _strength,
                builder: (context, strength, _) => DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(AppSpacing.xl),
                    ),
                    boxShadow: strength > 0
                        ? [
                            BoxShadow(
                              color: c.glassShadow.first.color.withValues(
                                  alpha: c.glassShadow.first.color.a * strength),
                              blurRadius:
                                  c.glassShadow.first.blurRadius * strength,
                              offset: c.glassShadow.first.offset * strength,
                            ),
                          ]
                        : null,
                  ),
                  child: GlassSurface(
                    key: HomeGlassHeader.glassKey,
                    strength: strength,
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(AppSpacing.xl),
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: _HeaderProgressScope(
            notifier: _collapseProgress,
            child: widget.child,
          ),
        ),
      ],
    );
  }
}

class _HeaderProgressScope extends InheritedNotifier<ValueNotifier<double>> {
  const _HeaderProgressScope({
    required ValueNotifier<double> super.notifier,
    required super.child,
  });
}
