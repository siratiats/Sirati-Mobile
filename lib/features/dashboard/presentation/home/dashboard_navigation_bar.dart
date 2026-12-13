import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart' show SpringDescription, SpringSimulation;
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/navigation/dashboard_tab.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/components/liquid_glass_lens.dart';
import 'package:sirati/shared/widgets/lively_icon.dart';
import 'package:sirati/shared/widgets/motion.dart';

export 'package:sirati/shared/widgets/components/liquid_glass_lens.dart'
    show GlassBackdropTone;

class _NavItem {
  const _NavItem({required this.icon, this.comingSoon = false});

  /// Filled glyph, shown whether or not the tab is selected (iOS tab bars).
  final IconData icon;
  final bool comingSoon;
}

const _items = {
  DashboardTab.home: _NavItem(icon: Icons.home_rounded),
  DashboardTab.myCvs: _NavItem(icon: Icons.description_rounded),
  DashboardTab.education: _NavItem(
    icon: Icons.school_rounded,
    comingSoon: true,
  ),
  DashboardTab.jobNews: _NavItem(icon: Icons.work_rounded),
};

String _label(DashboardTab tab, AppLocalizations l10n) => switch (tab) {
      DashboardTab.home => l10n.dashboardNavHome,
      DashboardTab.myCvs => l10n.dashboardNavMyCvs,
      DashboardTab.education => l10n.dashboardNavEducation,
      DashboardTab.jobNews => l10n.dashboardNavJobNews,
    };

/// Bottom navigation of the authenticated shell: a floating glass capsule
/// above the page. Ambient Directionality places Home at the start (right in
/// Arabic, left in English).
///
/// Every tab shows a filled icon and its label in the primary text colour;
/// the selected one is brand ink on a light grey pill inside the capsule.
/// Switching tabs glides the pill on a critically tuned spring with subtle
/// velocity-coupled horizontal stretch; reduced motion snaps it instantly.
/// While the page scrolls down the bar can go [compact]: labels fold away and
/// the capsule narrows; scrolling back up brings them back.
class DashboardNavigationBar extends StatefulWidget {
  const DashboardNavigationBar({
    super.key,
    required this.current,
    required this.onChanged,
    this.compact = false,
    this.backdropTone = GlassBackdropTone.airy,
  });

  final DashboardTab current;
  final ValueChanged<DashboardTab> onChanged;

  /// Icons only, in a narrower capsule.
  final bool compact;

  /// Adaptive backdrop density driven by vertical scroll depth.
  final GlassBackdropTone backdropTone;

  /// Display order from the approved board: Home, My CVs, Jobs, then
  /// Learning (still "soon") last.
  static const order = [
    DashboardTab.home,
    DashboardTab.myCvs,
    DashboardTab.jobNews,
    DashboardTab.education,
  ];

  /// Gap between the capsule and the screen edges.
  static const margin = 16.0;

  /// Extra side inset of the capsule when [compact].
  static const compactInset = 40.0;

  /// Widest the capsule gets, so it stays a bar on tablets.
  static const maxWidth = 560.0;

  /// Space between the capsule's edge and the pill.
  static const pillInset = 4.0;

  /// Spring physics driving the active liquid selection pill.
  static const SpringDescription pillSpring = MotionSprings.navPill;

  /// Maximum additional horizontal stretch (`scaleX <= 1.08`) during flight
  /// so the liquid glass lens glides fluidly inside the 4dp capsule inset.
  static const double maxPillStretch = 0.08;

  /// Key of the glass capsule, for tests.
  static const capsuleKey = ValueKey('dashboard-nav-capsule');

  /// Key of the grey pill behind the selected tab, for tests.
  static const pillKey = ValueKey('dashboard-nav-pill');

  /// Key of the adaptive backdrop scrim inside the floating capsule, for tests.
  static const backdropScrimKey = ValueKey('dashboard-nav-backdrop-scrim');

  /// Scroll depth (dp) beyond which content sits beneath the floating capsule
  /// and triggers [GlassBackdropTone.dense].
  static const double denseBackdropThreshold = 16.0;

  /// Hysteresis exit depth (dp) below which the capsule returns to
  /// [GlassBackdropTone.airy], avoiding flicker near [denseBackdropThreshold].
  static const double airyBackdropThreshold = 6.0;

  /// Filled icon for [tab], shared by the bottom bar and side rail.
  static IconData iconFor(DashboardTab tab) => _items[tab]!.icon;

  /// Whether [tab] shows the "coming soon" badge pip.
  static bool isComingSoon(DashboardTab tab) => _items[tab]!.comingSoon;

  /// Localized label for [tab], shared by the bottom bar and side rail.
  static String labelFor(DashboardTab tab, AppLocalizations l10n) =>
      _label(tab, l10n);

  /// Fill of the pill behind the selected tab: the theme's pressed state of
  /// the surface, deepening slightly when [tone] is [GlassBackdropTone.dense].
  static Color pillFill(
    SiratiColors c, {
    GlassBackdropTone tone = GlassBackdropTone.airy,
  }) =>
      LiquidGlassLens.resolveFill(c.pressed(c.surface), tone: tone);

  /// Adaptive translucent scrim layered inside the glass capsule when [tone]
  /// is [GlassBackdropTone.dense] so icons and labels stay sharp over
  /// scrolled content (zero GPU pixel readbacks).
  static Color capsuleScrim(
    SiratiColors c, {
    GlassBackdropTone tone = GlassBackdropTone.airy,
  }) {
    if (tone == GlassBackdropTone.airy) {
      return c.surface.withValues(alpha: 0);
    }
    final isDark = c.surface.computeLuminance() <= 0.5;
    return isDark
        ? c.background.withValues(alpha: 0.42)
        : c.surface.withValues(alpha: 0.42);
  }

  /// Derives [GlassBackdropTone] from vertical scroll metrics without GPU
  /// pixel readbacks. Horizontal lists never change it.
  static GlassBackdropTone backdropToneAfter(
    ScrollNotification n,
    GlassBackdropTone current,
  ) {
    if (n.metrics.axis != Axis.vertical) return current;
    final depth = n.metrics.pixels - n.metrics.minScrollExtent;
    if (current == GlassBackdropTone.airy) {
      return depth > denseBackdropThreshold
          ? GlassBackdropTone.dense
          : GlassBackdropTone.airy;
    }
    return depth < airyBackdropThreshold
        ? GlassBackdropTone.airy
        : GlassBackdropTone.dense;
  }

  /// Whether the bar should be [compact] after scroll event [n], given it is
  /// [current] now: it folds while the user scrolls a page down, opens when
  /// they scroll back up, and is always open at the top of a page. Sideways
  /// lists (chips, carousels) never change it.
  static bool compactAfter(ScrollNotification n, bool current) {
    if (n.metrics.axis != Axis.vertical) return current;
    return switch (n) {
      // Starting to scroll down folds it, even from the very top.
      UserScrollNotification(direction: ScrollDirection.reverse) => true,
      UserScrollNotification(direction: ScrollDirection.forward) => false,
      _ when n.metrics.pixels <= n.metrics.minScrollExtent => false,
      _ => current,
    };
  }

  @override
  State<DashboardNavigationBar> createState() => _DashboardNavigationBarState();
}

class _DashboardNavigationBarState extends State<DashboardNavigationBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pillController;
  bool _dragging = false;
  int? _lastScrubIndex;
  int? _animatingToIndex;

  int _indexOf(DashboardTab tab) {
    final index = DashboardNavigationBar.order.indexOf(tab);
    return index < 0 ? 0 : index;
  }

  double _logicalPosForDx(
    double dx,
    double innerWidth,
    int count,
    bool isRtl,
  ) {
    if (innerWidth <= 0 || count <= 1) return 0.0;
    final tabWidth = innerWidth / count;
    final visualPos =
        ((dx / tabWidth) - 0.5).clamp(0.0, (count - 1).toDouble());
    return isRtl ? (count - 1 - visualPos) : visualPos;
  }

  void _snapPillTo(
    double target, {
    double velocity = 0.0,
    required bool reduce,
  }) {
    final targetIndex = target.round();
    if (reduce) {
      _animatingToIndex = null;
      _pillController.stop();
      _pillController.value = target;
      return;
    }
    _animatingToIndex = targetIndex;
    final simulation = SpringSimulation(
      DashboardNavigationBar.pillSpring,
      _pillController.value,
      target,
      velocity,
    );
    _pillController.animateWith(simulation).whenCompleteOrCancel(() {
      if (mounted && _animatingToIndex == targetIndex) {
        _animatingToIndex = null;
      }
    });
  }

  void _handleScrubStart(
    DragStartDetails details, {
    required double innerWidth,
    required int count,
    required bool isRtl,
    required bool reduce,
  }) {
    if (innerWidth <= 0) return;
    _animatingToIndex = null;
    _pillController.stop();
    final pos = _logicalPosForDx(
      details.localPosition.dx,
      innerWidth,
      count,
      isRtl,
    );
    _lastScrubIndex = _indexOf(widget.current);
    final hovered = pos.round().clamp(0, count - 1);
    if (hovered != _lastScrubIndex) {
      _lastScrubIndex = hovered;
      AppHaptics.selection(context);
    }
    _pillController.value = reduce ? hovered.toDouble() : pos;
    setState(() => _dragging = true);
  }

  void _handleScrubUpdate(
    DragUpdateDetails details, {
    required double innerWidth,
    required int count,
    required bool isRtl,
    required bool reduce,
  }) {
    if (!_dragging || innerWidth <= 0) return;
    final pos = _logicalPosForDx(
      details.localPosition.dx,
      innerWidth,
      count,
      isRtl,
    );
    final hovered = pos.round().clamp(0, count - 1);
    if (hovered != _lastScrubIndex) {
      _lastScrubIndex = hovered;
      AppHaptics.selection(context);
    }
    _pillController.value = reduce ? hovered.toDouble() : pos;
  }

  void _handleScrubEnd(
    DragEndDetails details, {
    required double innerWidth,
    required int count,
    required bool isRtl,
    required bool reduce,
  }) {
    if (!_dragging) return;
    final targetIndex = _pillController.value.round().clamp(0, count - 1);
    final targetTab = DashboardNavigationBar.order[targetIndex];
    final tabWidth = innerWidth > 0 ? innerWidth / count : 1.0;
    final pxVelocity = details.primaryVelocity ?? 0.0;
    final logicalVelocity =
        ((isRtl ? -pxVelocity : pxVelocity) / tabWidth).clamp(-12.0, 12.0);
    setState(() {
      _dragging = false;
      _lastScrubIndex = null;
    });
    _snapPillTo(
      targetIndex.toDouble(),
      velocity: logicalVelocity,
      reduce: reduce,
    );
    if (targetTab != widget.current) {
      widget.onChanged(targetTab);
    }
  }

  void _handleScrubCancel({required bool reduce}) {
    if (!_dragging) return;
    setState(() {
      _dragging = false;
      _lastScrubIndex = null;
    });
    _animatingToIndex = null;
    _snapPillTo(_indexOf(widget.current).toDouble(), reduce: reduce);
  }

  @override
  void initState() {
    super.initState();
    _pillController = AnimationController.unbounded(
      vsync: this,
      value: _indexOf(widget.current).toDouble(),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MotionSettings.reduce(context) && _pillController.isAnimating) {
      _pillController.stop();
      _pillController.value = _indexOf(widget.current).toDouble();
    }
  }

  @override
  void didUpdateWidget(covariant DashboardNavigationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.current != widget.current) {
      final targetIndex = _indexOf(widget.current);
      if (_animatingToIndex == targetIndex && _pillController.isAnimating) {
        // Scrub release already launched the velocity-seeded spring to this tab.
        return;
      }
      _snapPillTo(
        targetIndex.toDouble(),
        velocity: _pillController.velocity,
        reduce: MotionSettings.reduce(context),
      );
    }
  }

  @override
  void dispose() {
    _pillController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.sirati;
    final reduce = MotionSettings.reduce(context);
    final duration = reduce ? Duration.zero : MotionDurations.medium;
    final width = MediaQuery.sizeOf(context).width;
    final side = DashboardNavigationBar.margin +
        math.max(0.0, (width - DashboardNavigationBar.maxWidth) / 2) +
        (widget.compact ? DashboardNavigationBar.compactInset : 0);
    final count = DashboardNavigationBar.order.length;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pillFill = DashboardNavigationBar.pillFill(colors);
    final solid = GlassSurface.solid(context);
    final scrimColor = solid
        ? colors.surface.withValues(alpha: 0)
        : DashboardNavigationBar.capsuleScrim(
            colors,
            tone: widget.backdropTone,
          );
    final lensBorder =
        colors.glassEdge.withValues(alpha: isDark ? 0.30 : 0.70);

    return SafeArea(
      top: false,
      child: AnimatedPadding(
        duration: duration,
        curve: MotionCurves.expoOut,
        padding: EdgeInsets.fromLTRB(side, 0, side, AppSpacing.sm),
        child: RepaintBoundary(
          child: GlassSurface(
            key: DashboardNavigationBar.capsuleKey,
            variant: GlassVariant.floating,
            borderRadius: AppRadius.capsuleAll,
            child: AnimatedContainer(
              key: DashboardNavigationBar.backdropScrimKey,
              duration: duration,
              curve: MotionCurves.expoOut,
              decoration: BoxDecoration(color: scrimColor),
              child: Padding(
                padding: const EdgeInsets.all(DashboardNavigationBar.pillInset),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final innerWidth = constraints.maxWidth;
                    final tabWidth = innerWidth / count;
                    final maxLeft = math.max(0.0, innerWidth - tabWidth);
                    final pillBox = LiquidGlassLens(
                      surfaceKey: DashboardNavigationBar.pillKey,
                      fill: pillFill,
                      borderRadius: AppRadius.capsuleAll,
                      borderColor: lensBorder,
                      backdropTone: widget.backdropTone,
                      pressed: _dragging,
                    );

                  return GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragStart: (d) => _handleScrubStart(
                      d,
                      innerWidth: innerWidth,
                      count: count,
                      isRtl: isRtl,
                      reduce: reduce,
                    ),
                    onHorizontalDragUpdate: (d) => _handleScrubUpdate(
                      d,
                      innerWidth: innerWidth,
                      count: count,
                      isRtl: isRtl,
                      reduce: reduce,
                    ),
                    onHorizontalDragEnd: (d) => _handleScrubEnd(
                      d,
                      innerWidth: innerWidth,
                      count: count,
                      isRtl: isRtl,
                      reduce: reduce,
                    ),
                    onHorizontalDragCancel: () =>
                        _handleScrubCancel(reduce: reduce),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: RepaintBoundary(
                            child: AnimatedBuilder(
                              animation: _pillController,
                              child: pillBox,
                              builder: (context, child) {
                                final pos = (_pillController.isAnimating ||
                                        _dragging)
                                    ? _pillController.value
                                    : _indexOf(widget.current).toDouble();
                                final visualIndex =
                                    isRtl ? (count - 1 - pos) : pos;
                                final left = (visualIndex * tabWidth)
                                    .clamp(0.0, maxLeft);
                                final double stretch;
                                if (reduce || _dragging) {
                                  // During drag, LiquidGlassLens(pressed: true)
                                  // owns the single optical lift scale so two
                                  // transforms never compound and clip.
                                  stretch = 1.0;
                                } else if (_pillController.isAnimating) {
                                  stretch = 1.0 +
                                      (_pillController.velocity.abs() * 0.006)
                                          .clamp(
                                        0.0,
                                        DashboardNavigationBar.maxPillStretch,
                                      );
                                } else {
                                  stretch = 1.0;
                                }
                                return Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Positioned(
                                      left: left,
                                      top: 0,
                                      bottom: 0,
                                      width: tabWidth,
                                      child: stretch == 1.0
                                          ? child!
                                          : Transform.scale(
                                              scaleX: stretch,
                                              scaleY: 1.0,
                                              alignment: Alignment.center,
                                              child: child,
                                            ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (final (i, tab)
                                in DashboardNavigationBar.order.indexed)
                              Expanded(
                                child: _NavButton(
                                  label: _label(tab, l10n),
                                  tabLabel:
                                      MaterialLocalizations.of(context)
                                          .tabLabel(
                                    tabIndex: i + 1,
                                    tabCount: count,
                                  ),
                                  selected: widget.current == tab,
                                  compact: widget.compact,
                                  duration: duration,
                                  onTap: () {
                                    if (tab != widget.current) {
                                      AppHaptics.selection(context);
                                    }
                                    widget.onChanged(tab);
                                  },
                                  icon: _NavIconWithBadge(
                                    showBadge: _items[tab]!.comingSoon,
                                    badgeColor: colors.primary,
                                    child: SizedBox(
                                      width: 44,
                                      height: 28,
                                      child: Center(
                                        child: LivelyIcon(_items[tab]!.icon),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One tab of the bar. No ripple or highlight on press: the icon squishes
/// under the finger and the pill marks the selected tab, as on iOS tab bars.
class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.label,
    required this.tabLabel,
    required this.selected,
    required this.compact,
    required this.duration,
    required this.onTap,
    required this.icon,
  });

  final String label;

  /// "Tab 2 of 4", read after the label by screen readers.
  final String tabLabel;
  final bool selected;
  final bool compact;
  final Duration duration;
  final VoidCallback onTap;
  final Widget icon;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    // Brand ink is the teal meant for neutral surfaces: it keeps AA on the
    // pill in both themes (dashboard_tab_bar_test).
    final ink = selected ? c.primaryInk : c.textPrimary;
    // Merged onto the inherited style so the app font stays. One size for
    // both states, so picking a tab never moves the labels.
    final style = DefaultTextStyle.of(context).style.merge(TextStyle(
          color: ink,
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          height: 1.2,
        ));
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      // One choice out of the group of tabs.
      inMutuallyExclusiveGroup: true,
      label: '$label\n$tabLabel',
      // excludeSemantics drops the child's tap action; declare it here so
      // assistive tech can activate the tab.
      onTap: onTap,
      excludeSemantics: true,
      // Its icon squishes under the finger and bounces back.
      child: IconPressListener(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppTouchTarget.min),
            child: AnimatedPadding(
              duration: duration,
              curve: MotionCurves.expoOut,
              padding: EdgeInsets.symmetric(vertical: compact ? 4 : 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconTheme.merge(
                    data: IconThemeData(color: ink, size: 24),
                    child: icon,
                  ),
                  // Labels fold away in the compact bar.
                  ClipRect(
                    child: AnimatedAlign(
                      duration: duration,
                      curve: MotionCurves.expoOut,
                      alignment: Alignment.topCenter,
                      heightFactor: compact ? 0 : 1,
                      child: AnimatedOpacity(
                        duration: duration,
                        curve: MotionCurves.expoOut,
                        opacity: compact ? 0 : 1,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: style,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Adaptive side navigation rail for medium (`>= 600dp`) and expanded
/// (`>= 840dp`) screens. Shares tab order, icons, badges, labels, and WCAG AA
/// ink/pill tokens with [DashboardNavigationBar].
class DashboardNavigationRail extends StatelessWidget {
  const DashboardNavigationRail({
    super.key,
    required this.railKey,
    required this.current,
    required this.onChanged,
    required this.extended,
  });

  final Key railKey;
  final DashboardTab current;
  final ValueChanged<DashboardTab> onChanged;
  final bool extended;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.sirati;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final baseStyle = DefaultTextStyle.of(context).style;
    final selectedIndex = DashboardNavigationBar.order.indexOf(current);

    return GlassSurface(
      borderRadius: BorderRadius.zero,
      elevated: false,
      showBorder: false,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(
            right: isRtl
                ? BorderSide.none
                : BorderSide(color: colors.glassEdge, width: 0.5),
            left: isRtl
                ? BorderSide(color: colors.glassEdge, width: 0.5)
                : BorderSide.none,
          ),
        ),
        child: SafeArea(
          left: !isRtl,
          right: isRtl,
          child: NavigationRail(
            key: railKey,
            extended: extended,
            minExtendedWidth: 200,
            backgroundColor: Colors.transparent, // ignore: hardcoded_color -- transparent Material over GlassSurface
          selectedIndex: selectedIndex < 0 ? 0 : selectedIndex,
          onDestinationSelected: (index) {
            final tab = DashboardNavigationBar.order[index];
            if (tab != current) {
              AppHaptics.selection(context);
            }
            onChanged(tab);
          },
          labelType: extended
              ? NavigationRailLabelType.none
              : NavigationRailLabelType.all,
          useIndicator: true,
          indicatorColor: DashboardNavigationBar.pillFill(colors),
          indicatorShape: const StadiumBorder(),
          selectedIconTheme: IconThemeData(color: colors.primaryInk, size: 24),
          unselectedIconTheme:
              IconThemeData(color: colors.textPrimary, size: 24),
          selectedLabelTextStyle: baseStyle.merge(
            TextStyle(
              color: colors.primaryInk,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
          ),
          unselectedLabelTextStyle: baseStyle.merge(
            TextStyle(
              color: colors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
          destinations: [
            for (final tab in DashboardNavigationBar.order)
              NavigationRailDestination(
                icon: _NavIconWithBadge(
                  showBadge: _items[tab]!.comingSoon,
                  badgeColor: colors.primary,
                  child: Icon(_items[tab]!.icon),
                ),
                selectedIcon: _NavIconWithBadge(
                  showBadge: _items[tab]!.comingSoon,
                  badgeColor: colors.primary,
                  child: Icon(_items[tab]!.icon),
                ),
                label: Text(
                  _label(tab, l10n),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nav icon with an optional top-corner dot for "coming soon". A Stack
/// rather than a Material `Badge` so the pip has no text or semantics.
class _NavIconWithBadge extends StatelessWidget {
  const _NavIconWithBadge({
    required this.child,
    required this.showBadge,
    required this.badgeColor,
  });

  final Widget child;
  final bool showBadge;
  final Color badgeColor;

  @override
  Widget build(BuildContext context) {
    if (!showBadge) return child;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        PositionedDirectional(
          top: 0,
          end: 4,
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: badgeColor,
              shape: BoxShape.circle,
              border: Border.all(color: context.sirati.surface, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}
