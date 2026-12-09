import 'dart:ui' show SemanticsHitTestBehavior;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart' show SpringSimulation;

import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Corner radius of glass sheets (top corners only).
const appSheetRadius = AppRadius.sheet;

/// How long a sheet takes to rise.
const appSheetDuration = MotionDurations.sheetOpen;

/// How far the screen behind an open sheet shrinks.
const appSheetBackgroundScale = 0.95;

/// Height of a sheet that is not scroll controlled, as a share of the
/// screen, before its close row is added (Flutter's own cap).
const appSheetContentHeightRatio = 9 / 16;

/// Key of a sheet's opaque grouped pane, inside its glass.
const appSheetPaneKey = ValueKey('sheet-pane');

/// Corner radius the screen behind an open sheet takes on as it shrinks.
const appSheetBackgroundRadius = 12.0;

/// Opens a modal bottom sheet on frosted glass. It rises over 400ms on the
/// standard curve while the screen behind shrinks to about 95% with rounded
/// corners and dims; a swipe down, a tap outside or the round close (X)
/// button closes it. Sheets have no grab bar. With reduced motion the sheet
/// simply appears and the screen behind does not shrink. Every sheet in the
/// app goes through here so they all look and move the same.
///
/// [showDragHandle] is kept for existing callers: it now means "draw the
/// standard sheet top", which is the close button at the end side (left in
/// Arabic, right in English). Callers that draw their own top pass false.
/// [showCloseButton], when given, decides on its own.
///
/// A sheet that is not scroll controlled keeps 9/16 of the screen for its
/// content, with the close row on top of that, and scrolls when its content
/// is taller (small phones, large text) instead of overflowing. With the
/// keyboard up it grows by the keyboard's height and scrolls only what is
/// above it, so a focused field shows. A scroll controlled sheet gets the
/// whole screen and handles the keyboard itself.
Future<T?> showGlassBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool showDragHandle = true,
  bool? showCloseButton,
}) {
  final closeButton = showCloseButton ?? showDragHandle;
  final navigator = Navigator.of(context);
  final localizations = MaterialLocalizations.of(context);
  return navigator.push(
    _GlassSheetRoute<T>(
      capturedThemes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
      barrierLabel: localizations.scrimLabel,
      barrierOnTapHint:
          localizations.scrimOnTapHint(localizations.bottomSheetLabel),
      modalBarrierColor:
          Theme.of(context).bottomSheetTheme.modalBarrierColor ??
              Theme.of(context).colorScheme.scrim.withValues(alpha: 0.54),
      reduceMotion: MotionSettings.reduce(context),
      builder: (context) {
        final column = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (closeButton)
              const Padding(
                padding: EdgeInsetsDirectional.only(
                  top: _closeRowTop,
                  start: AppSpacing.md,
                  end: AppSpacing.md,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: SheetCloseButton(),
                ),
              ),
            Flexible(
              child: isScrollControlled
                  ? builder(context)
                  // One scroll for the whole sheet. A vertical list inside
                  // that does not pick its own controller or `primary` gives
                  // the drag to the sheet when it has nothing of its own to
                  // scroll (see _SheetPrimaryScroll); horizontal lists and
                  // text fields keep scrolling on their own. Not primary: the
                  // sheet's lists claim the primary controller below.
                  : SingleChildScrollView(
                      primary: false,
                      physics: const BouncingScrollPhysics(),
                      child: _SheetPrimaryScroll(child: builder(context)),
                    ),
            ),
          ],
        );
        if (isScrollControlled) return _GroupedGlass(child: column);
        // A capped sheet: 9/16 of the screen for content plus the close row.
        // With the keyboard up it grows by the keyboard's height (up to the
        // screen) and keeps its scroll above the keyboard, so a focused
        // field scrolls into view where it can be seen. The glass runs on
        // behind the keyboard.
        final keyboard = MediaQuery.viewInsetsOf(context).bottom;
        final height = MediaQuery.sizeOf(context).height;
        final cap = height * appSheetContentHeightRatio +
            (closeButton ? _closeRowHeight : 0);
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: cap + keyboard),
          child: _GroupedGlass(
            child: Padding(
              padding: EdgeInsets.only(bottom: keyboard),
              child: column,
            ),
          ),
        );
      },
    ),
  );
}

/// Hands the vertical lists inside a capped sheet a primary scroll
/// controller that drops the "always scrollable" physics a [ScrollView] gives
/// itself when it is primary (vertical, no controller, `primary` not set).
/// With it, a shrink-wrapped list has no extent of its own, refuses the drag
/// and the sheet's own scroll takes it (the CV template picker reaches its
/// last design). A list held to a height shorter than its content still
/// scrolls itself. Horizontal lists and text fields never inherit a primary
/// controller, so they keep their own scrolling; a list given its own
/// controller or physics keeps those too.
class _SheetPrimaryScroll extends StatefulWidget {
  const _SheetPrimaryScroll({required this.child});

  final Widget child;

  @override
  State<_SheetPrimaryScroll> createState() => _SheetPrimaryScrollState();
}

class _SheetPrimaryScrollState extends State<_SheetPrimaryScroll> {
  final _controller = _NotAlwaysScrollableController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PrimaryScrollController(
        controller: _controller,
        automaticallyInheritForPlatforms: TargetPlatform.values.toSet(),
        child: widget.child,
      );
}

/// A scroll controller for any number of lists whose positions strip any
/// [AlwaysScrollableScrollPhysics] from the physics chain, so a list only
/// takes a drag when it has room to scroll while keeping bouncy physics.
class _NotAlwaysScrollableController extends ScrollController {
  static ScrollPhysics _stripAlwaysScrollable(ScrollPhysics physics) {
    final strippedParent = physics.parent == null
        ? null
        : _stripAlwaysScrollable(physics.parent!);
    if (physics is AlwaysScrollableScrollPhysics) {
      return strippedParent ?? const ScrollPhysics();
    }
    if (physics is BouncingScrollPhysics) {
      return BouncingScrollPhysics(
        decelerationRate: physics.decelerationRate,
        parent: strippedParent,
      );
    }
    if (physics is ClampingScrollPhysics) {
      return ClampingScrollPhysics(parent: strippedParent);
    }
    return strippedParent == null ? physics : physics.applyTo(strippedParent);
  }

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) =>
      super.createScrollPosition(
        _stripAlwaysScrollable(physics),
        context,
        oldPosition,
      );
}

/// The sheet's pane on the grouped page pattern: a translucent grouped tint
/// inside the frosted [GlassSurface] (falling back to opaque theme
/// `groupedBackground` when [GlassSurface.solid] is true), with
/// the content in [GroupedSurface] so its cards, fields and chips fill with
/// the grouped card colour and keep a crisp edge against the translucent pane.
/// The glass edge is drawn over the pane: the firm outline in high contrast or
/// solid mode, the light edge otherwise.
class _GroupedGlass extends StatelessWidget {
  const _GroupedGlass({required this.child});

  final Widget child;

  /// Opacity of the grouped tint layered over the frosted glass backdrop.
  static const _glassTintAlpha = 0.38;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final solid = GlassSurface.solid(context);
    return RepaintBoundary(
      child: GlassSurface(
        borderRadius: AppRadius.sheetTop,
        // Foreground DecoratedBox inside appSheetPaneKey renders the rim/outline.
        showBorder: false,
        suspendWhenModalOpen: false,
        // A Material, so taps on rows inside paint their ink on the pane.
        child: Material(
          key: appSheetPaneKey,
          color: solid
              ? c.groupedBackground
              : c.groupedBackground.withValues(alpha: _glassTintAlpha),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: AppRadius.sheetTop,
              border: Border.all(
                color: solid ? c.outline : c.glassEdge,
              ),
            ),
            child: GroupedSurface(child: child),
          ),
        ),
      ),
    );
  }
}

/// Space above the close button.
const _closeRowTop = AppSpacing.md;

/// The close row: its top space plus the button's 48 tap target.
const _closeRowHeight = _closeRowTop + kMinInteractiveDimension;

/// The bottom sheet route, driven by [MotionSprings.sheet], plus the
/// transition it hands to the screen below: that screen shrinks and rounds
/// its corners while the sheet is up. The shrink follows the sheet's own
/// animation, so it tracks a swipe down too.
class _GlassSheetRoute<T> extends PopupRoute<T> {
  _GlassSheetRoute({
    required this.builder,
    required this.capturedThemes,
    required this.barrierLabel,
    required this.barrierOnTapHint,
    required this.modalBarrierColor,
    required this.reduceMotion,
  });

  final WidgetBuilder builder;
  final CapturedThemes? capturedThemes;
  @override
  final String? barrierLabel;
  final String? barrierOnTapHint;
  final Color modalBarrierColor;
  final bool reduceMotion;

  double _pendingExitVelocity = 0.0;
  bool _holdingModalDepth = false;

  AnimationController? get _sheetController => controller;

  void _acquireModalDepth() {
    if (_holdingModalDepth) return;
    _holdingModalDepth = true;
    GlassQuality.modalDepth.value += 1;
  }

  void _releaseModalDepth() {
    if (!_holdingModalDepth) return;
    _holdingModalDepth = false;
    final next = GlassQuality.modalDepth.value - 1;
    GlassQuality.modalDepth.value = next < 0 ? 0 : next;
  }

  @override
  bool get barrierDismissible => true;

  @override
  Color get barrierColor => modalBarrierColor;

  @override
  Duration get transitionDuration =>
      reduceMotion ? Duration.zero : appSheetDuration;

  @override
  Duration get reverseTransitionDuration =>
      reduceMotion ? Duration.zero : MotionDurations.sheet;

  @override
  Simulation? createSimulation({required bool forward}) {
    if (reduceMotion) return null;
    final current = controller?.value ?? (forward ? 0.0 : 1.0);
    final target = forward ? 1.0 : 0.0;
    final velocity = forward ? 0.0 : _pendingExitVelocity;
    _pendingExitVelocity = 0.0;
    return _SettlingSpringSimulation(
      SpringSimulation(MotionSprings.sheet, current, target, velocity),
      target: target,
    );
  }

  @override
  TickerFuture didPush() {
    _acquireModalDepth();
    return super.didPush();
  }

  @override
  bool didPop(T? result) {
    final popped = super.didPop(result);
    if (popped) {
      _pendingExitVelocity = 0.0;
      _releaseModalDepth();
    }
    return popped;
  }

  @override
  void dispose() {
    _releaseModalDepth();
    super.dispose();
  }

  @override
  DelegatedTransitionBuilder? get delegatedTransition => _shrinkBehind;

  static Widget? _shrinkBehind(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    bool allowSnapshotting,
    Widget? child,
  ) {
    if (child == null || MotionSettings.reduce(context)) return child;
    return AnimatedBuilder(
      animation: secondaryAnimation,
      child: child,
      builder: (context, child) {
        // Track secondaryAnimation 1:1 so interactive swipe-down drags stay
        // directly coupled to the finger while spring physics drive open/close.
        final t = secondaryAnimation.value.clamp(0.0, 1.0);
        if (t == 0) return child!;
        return Transform.scale(
          key: const ValueKey('sheet-background-scale'),
          scale: 1 - (1 - appSheetBackgroundScale) * t,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(appSheetBackgroundRadius * t),
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget buildModalBarrier() {
    if (barrierColor.a != 0 && !offstage) {
      final color = animation!.drive(
        ColorTween(
          begin: barrierColor.withValues(alpha: 0.0),
          end: barrierColor,
        ),
      );
      return AnimatedModalBarrier(
        color: color,
        dismissible: barrierDismissible,
        semanticsLabel: barrierLabel,
        barrierSemanticsDismissible: semanticsDismissible,
        semanticsOnTapHint: barrierOnTapHint,
      );
    }
    return ModalBarrier(
      dismissible: barrierDismissible,
      semanticsLabel: barrierLabel,
      barrierSemanticsDismissible: semanticsDismissible,
      semanticsOnTapHint: barrierOnTapHint,
    );
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final sheet = _GlassSheetBody<T>(
      route: this,
      animation: animation,
      builder: builder,
    );
    final safe = SafeArea(bottom: false, child: sheet);
    final sem = Semantics(
      hitTestBehavior: SemanticsHitTestBehavior.opaque,
      child: safe,
    );
    return capturedThemes?.wrap(sem) ?? sem;
  }
}

class _GlassSheetBody<T> extends StatefulWidget {
  const _GlassSheetBody({
    required this.route,
    required this.animation,
    required this.builder,
  });

  final _GlassSheetRoute<T> route;
  final Animation<double> animation;
  final WidgetBuilder builder;

  @override
  State<_GlassSheetBody<T>> createState() => _GlassSheetBodyState<T>();
}

class _GlassSheetBodyState<T> extends State<_GlassSheetBody<T>> {
  static const _minFlingVelocity = 700.0;
  static const _closeProgressThreshold = 0.5;

  final GlobalKey _contentKey = GlobalKey(debugLabel: 'GlassSheet content');
  bool _dragging = false;

  double get _sheetHeight {
    final box = _contentKey.currentContext?.findRenderObject() as RenderBox?;
    return box?.size.height ?? 0.0;
  }

  void _onDragStart(DragStartDetails _) {
    final controller = widget.route._sheetController;
    if (controller == null ||
        !widget.route.isCurrent ||
        widget.animation.status == AnimationStatus.reverse) {
      return;
    }
    controller.stop();
    _dragging = true;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final controller = widget.route._sheetController;
    if (!_dragging ||
        controller == null ||
        !widget.route.isCurrent ||
        widget.animation.status == AnimationStatus.reverse) {
      return;
    }
    final height = _sheetHeight;
    if (height <= 0) return;
    controller.value =
        (controller.value - details.primaryDelta! / height).clamp(0.0, 1.0);
  }

  void _onDragEnd(DragEndDetails details) {
    final controller = widget.route._sheetController;
    if (!_dragging || controller == null) return;
    _dragging = false;
    final height = _sheetHeight;
    final dyVelocity = details.velocity.pixelsPerSecond.dy;
    final logicalVelocity = height > 0 ? -dyVelocity / height : 0.0;
    final isClosing = dyVelocity > _minFlingVelocity ||
        controller.value < _closeProgressThreshold;
    if (isClosing) {
      if (!widget.route.isCurrent) return;
      widget.route._pendingExitVelocity =
          logicalVelocity < 0 ? logicalVelocity : -1.0;
      Navigator.of(context).pop();
      return;
    }
    if (widget.route.reduceMotion) {
      controller.value = 1.0;
    } else {
      controller.animateWith(
        _SettlingSpringSimulation(
          SpringSimulation(
            MotionSprings.sheet,
            controller.value,
            1.0,
            logicalVelocity,
          ),
          target: 1.0,
        ),
      );
    }
  }

  void _onDragCancel() {
    final controller = widget.route._sheetController;
    if (!_dragging || controller == null) return;
    _dragging = false;
    if (widget.route.reduceMotion) {
      controller.value = 1.0;
    } else {
      controller.animateWith(
        _SettlingSpringSimulation(
          SpringSimulation(MotionSprings.sheet, controller.value, 1.0, 0.0),
          target: 1.0,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final routeLabel = switch (defaultTargetPlatform) {
      TargetPlatform.iOS || TargetPlatform.macOS => '',
      TargetPlatform.android ||
      TargetPlatform.fuchsia ||
      TargetPlatform.linux ||
      TargetPlatform.windows =>
        MaterialLocalizations.of(context).dialogLabel,
    };
    return AnimatedBuilder(
      animation: widget.animation,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragStart: _onDragStart,
        onVerticalDragUpdate: _onDragUpdate,
        onVerticalDragEnd: _onDragEnd,
        onVerticalDragCancel: _onDragCancel,
        child: KeyedSubtree(
          key: _contentKey,
          child: BottomSheet(
            enableDrag: false,
            onClosing: () {},
            backgroundColor: context.sirati.surface.withValues(alpha: 0),
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: AppRadius.sheetTop),
            builder: widget.builder,
          ),
        ),
      ),
      builder: (context, child) => Semantics(
        scopesRoute: true,
        namesRoute: true,
        label: routeLabel,
        explicitChildNodes: true,
        onDismiss: () => Navigator.of(context).maybePop(),
        child: ClipRect(
          child: CustomSingleChildLayout(
            delegate: _GlassSheetLayoutDelegate(
              progress: widget.animation.value.clamp(0.0, 1.0),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _GlassSheetLayoutDelegate extends SingleChildLayoutDelegate {
  const _GlassSheetLayoutDelegate({required this.progress});

  final double progress;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        minWidth: constraints.maxWidth,
        maxWidth: constraints.maxWidth,
        maxHeight: constraints.maxHeight,
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) =>
      Offset(0.0, size.height - childSize.height * progress);

  @override
  bool shouldRelayout(_GlassSheetLayoutDelegate oldDelegate) =>
      oldDelegate.progress != progress;
}

class _SettlingSpringSimulation extends Simulation {
  _SettlingSpringSimulation(this._inner, {required this.target});

  final Simulation _inner;
  final double target;

  @override
  double x(double time) => isDone(time) ? target : _inner.x(time);

  @override
  double dx(double time) => isDone(time) ? 0.0 : _inner.dx(time);

  @override
  bool isDone(double time) => _inner.isDone(time);
}

/// The round close (X) button at the top of a sheet. Screen readers hear the
/// platform's localized "Close".
class SheetCloseButton extends StatelessWidget {
  const SheetCloseButton({super.key});

  /// Diameter of the round button.
  static const size = 44.0;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return IconButton(
      key: const ValueKey('sheet-close'),
      onPressed: () => Navigator.of(context).maybePop(),
      style: IconButton.styleFrom(
        // The page fill: the grouped card colour on a sheet's pane.
        backgroundColor: PageSurface.fillOf(context),
        foregroundColor: c.textPrimary,
        fixedSize: const Size.square(size),
        minimumSize: const Size.square(size),
        shape: const CircleBorder(),
      ),
      icon: Icon(
        Icons.close_rounded,
        size: 22,
        semanticLabel: MaterialLocalizations.of(context).closeButtonTooltip,
      ),
    );
  }
}

Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required Widget child,
  String? semanticLabel,
}) {
  return showGlassBottomSheet<T>(
    context: context,
    showCloseButton: true,
    builder: (context) {
      return Semantics(
        namesRoute: true,
        label: semanticLabel,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: child,
          ),
        ),
      );
    },
  );
}
