import 'package:flutter/material.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Scroll-edge frosted glass app bar (iOS 26 Liquid Glass style) for both
/// Android and iOS.
///
/// Uses a [ValueNotifier] inside a [RepaintBoundary] so scrolling updates only
/// the frosted `flexibleSpace` layer without rebuilding [AppBar], its title,
/// or its actions on every frame (keeps 90Hz/120Hz Android under frame budget).
class GlassAppBar extends StatefulWidget implements PreferredSizeWidget {
  const GlassAppBar({
    super.key,
    this.title,
    this.leading,
    this.automaticallyImplyLeading = true,
    this.actions,
    this.bottom,
    this.toolbarHeight,
    this.centerTitle,
    this.notificationPredicate = defaultScrollNotificationPredicate,
    this.scrollController,
    this.scrollRevealExtent = 28.0,
  });

  final Widget? title;
  final Widget? leading;
  final bool automaticallyImplyLeading;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final double? toolbarHeight;
  final bool? centerTitle;
  final ScrollNotificationPredicate notificationPredicate;

  /// Optional controller coupled 1:1 to [GlassSurface.strength] over
  /// [scrollRevealExtent] without rebuilding the parent [AppBar].
  ///
  /// When `null`, falls back to the ambient [ScrollNotificationObserver]
  /// so all existing callers stay identical.
  final ScrollController? scrollController;

  /// Scroll offset (dp) at which [scrollController]-coupled glass reaches
  /// full strength (`1.0`).
  final double scrollRevealExtent;

  /// Key of the internal frosted glass pane, for widget tests.
  static const glassKey = ValueKey('glass-app-bar-surface');

  /// Key of the bottom hairline separator that fades in with scroll strength.
  static const hairlineKey = ValueKey('glass-app-bar-hairline');

  /// Vertical scroll distance (dp) over which the glass reaches full strength.
  static const scrollRamp = 24.0;

  @override
  Size get preferredSize => Size.fromHeight(
        (toolbarHeight ?? kToolbarHeight) +
            (bottom?.preferredSize.height ?? 0.0),
      );

  @override
  State<GlassAppBar> createState() => _GlassAppBarState();
}

class _GlassAppBarState extends State<GlassAppBar> {
  ScrollNotificationObserverState? _scrollObserver;
  final ValueNotifier<double> _strength = ValueNotifier<double>(0.0);

  @override
  void initState() {
    super.initState();
    _attachScrollController(widget.scrollController);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncScrollObserver();
  }

  @override
  void didUpdateWidget(covariant GlassAppBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController?.removeListener(_handleScrollController);
      _attachScrollController(widget.scrollController);
      _syncScrollObserver();
    } else if (oldWidget.scrollRevealExtent != widget.scrollRevealExtent &&
        widget.scrollController != null) {
      _handleScrollController();
    }
  }

  @override
  void dispose() {
    widget.scrollController?.removeListener(_handleScrollController);
    _scrollObserver?.removeListener(_handleScrollNotification);
    _scrollObserver = null;
    _strength.dispose();
    super.dispose();
  }

  void _attachScrollController(ScrollController? controller) {
    if (controller == null) return;
    controller.addListener(_handleScrollController);
    _handleScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.scrollController == controller) {
        _handleScrollController();
      }
    });
  }

  void _syncScrollObserver() {
    _scrollObserver?.removeListener(_handleScrollNotification);
    if (widget.scrollController != null) {
      _scrollObserver = null;
      return;
    }
    _scrollObserver = ScrollNotificationObserver.maybeOf(context);
    _scrollObserver?.addListener(_handleScrollNotification);
  }

  void _handleScrollController() {
    final controller = widget.scrollController;
    if (controller == null) return;
    final offset = _controllerOffset(controller);
    final extent = widget.scrollRevealExtent;
    final next = extent <= 0
        ? (offset > 0 ? 1.0 : 0.0)
        : (offset / extent).clamp(0.0, 1.0);
    if (next != _strength.value) {
      _strength.value = next;
    }
  }

  double _controllerOffset(ScrollController controller) {
    if (!controller.hasClients) return 0.0;
    final positions = controller.positions;
    if (positions.isEmpty) return 0.0;
    final first = positions.first;
    return first.hasPixels ? first.pixels : 0.0;
  }

  void _handleScrollNotification(ScrollNotification notification) {
    if (widget.scrollController != null) return;
    if (notification.metrics.axis != Axis.vertical) return;
    if (!widget.notificationPredicate(notification)) return;
    final extent = notification.metrics.extentBefore < 0
        ? 0.0
        : notification.metrics.extentBefore;
    // Quantize to 8 discrete steps (0.125 increments) to prevent per-frame
    // blur shader/mipmap churn on 90Hz/120Hz Android across the 24dp ramp.
    final raw = (extent / GlassAppBar.scrollRamp).clamp(0.0, 1.0);
    final next = (raw * 8).round() / 8;
    if (next != _strength.value) {
      _strength.value = next;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final reduce = MotionSettings.reduce(context);
    final transparent = c.surface.withValues(alpha: 0);
    return AppBar(
      title: widget.title,
      leading: widget.leading,
      automaticallyImplyLeading: widget.automaticallyImplyLeading,
      actions: widget.actions,
      bottom: widget.bottom,
      toolbarHeight: widget.toolbarHeight,
      centerTitle: widget.centerTitle,
      backgroundColor: transparent,
      scrolledUnderElevation: 0,
      surfaceTintColor: transparent,
      elevation: 0,
      flexibleSpace: IgnorePointer(
        child: RepaintBoundary(
          child: ValueListenableBuilder<double>(
            valueListenable: _strength,
            builder: (context, strength, _) {
              final effective = reduce ? (strength > 0 ? 1.0 : 0.0) : strength;
              final solid = GlassSurface.solid(context);
              final hairlineColor = solid
                  ? c.outline.withValues(alpha: effective)
                  : c.glassBarHairline.withValues(
                      alpha: c.glassBarHairline.a * effective,
                    );
              return GlassSurface(
                key: GlassAppBar.glassKey,
                variant: GlassVariant.bar,
                elevated: false,
                showBorder: false,
                strength: effective,
                borderRadius: BorderRadius.zero,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: DecoratedBox(
                    key: GlassAppBar.hairlineKey,
                    decoration: BoxDecoration(color: hairlineColor),
                    child: SizedBox(
                      width: double.infinity,
                      height: 1.0 / MediaQuery.devicePixelRatioOf(context),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
