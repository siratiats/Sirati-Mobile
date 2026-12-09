import 'dart:ui' show DisplayFeature, DisplayFeatureType;

import 'package:flutter/widgets.dart';

/// Material 3 adaptive window width classes.
///
/// - [compact]: width < 600 (phones in portrait)
/// - [medium]: 600 <= width < 840 (small tablets, unfolded inner screens,
///   landscape phones)
/// - [expanded]: width >= 840 (tablets, desktops, wide split-screen windows)
enum WindowSizeClass {
  compact,
  medium,
  expanded,
}

/// Breakpoint and foldable display-feature helper for responsive layouts.
///
/// Uses [MediaQuery.sizeOf] and [MediaQuery.displayFeaturesOf] so callers
/// rebuild only when window geometry or display features actually change.
@immutable
class AdaptiveLayout {
  /// Creates an [AdaptiveLayout] from explicit window [size] and optional
  /// [displayFeatures].
  const AdaptiveLayout({
    required this.size,
    this.displayFeatures = const <DisplayFeature>[],
  });

  /// Width threshold at which the layout transitions from [WindowSizeClass.compact]
  /// to [WindowSizeClass.medium].
  static const double mediumBreakpoint = 600;

  /// Width threshold at which the layout transitions from [WindowSizeClass.medium]
  /// to [WindowSizeClass.expanded].
  static const double expandedBreakpoint = 840;

  /// Resolves the current [AdaptiveLayout] from the nearest [MediaQuery].
  static AdaptiveLayout of(BuildContext context) {
    return AdaptiveLayout(
      size: MediaQuery.sizeOf(context),
      displayFeatures: MediaQuery.displayFeaturesOf(context),
    );
  }

  /// Current logical viewport size.
  final Size size;

  /// Hardware display features reported by the platform (hinges, folds, cutouts).
  final List<DisplayFeature> displayFeatures;

  /// Current logical viewport width.
  double get width => size.width;

  /// Current logical viewport height.
  double get height => size.height;

  /// Material 3 window size class derived from [width].
  WindowSizeClass get sizeClass {
    if (width >= expandedBreakpoint) {
      return WindowSizeClass.expanded;
    }
    if (width >= mediumBreakpoint) {
      return WindowSizeClass.medium;
    }
    return WindowSizeClass.compact;
  }

  /// Whether the viewport is in the [WindowSizeClass.compact] class (< 600).
  bool get isCompact => sizeClass == WindowSizeClass.compact;

  /// Whether the viewport is in the [WindowSizeClass.medium] class (600..839.99).
  bool get isMedium => sizeClass == WindowSizeClass.medium;

  /// Whether the viewport is in the [WindowSizeClass.expanded] class (>= 840).
  bool get isExpanded => sizeClass == WindowSizeClass.expanded;

  /// Whether top-level navigation should use a side rail instead of a bottom bar.
  bool get useNavigationRail => width >= mediumBreakpoint;

  /// Whether list/detail screens should display a side-by-side master-detail pane.
  bool get useMasterDetail => width >= expandedBreakpoint;

  /// Recommended card grid column count for the current width class.
  int get gridColumns => isExpanded ? 3 : (isMedium ? 2 : 1);

  /// Maximum readable content width for single-column flows.
  double get contentMaxWidth =>
      isExpanded ? 960 : (isMedium ? 680 : double.infinity);

  /// Bounds of the first vertical hinge or fold that splits the viewport
  /// left-to-right, or `null` if none is present.
  Rect? get verticalHingeBounds {
    for (final feature in displayFeatures) {
      final isFoldOrHinge = feature.type == DisplayFeatureType.hinge ||
          feature.type == DisplayFeatureType.fold;
      if (!isFoldOrHinge) {
        continue;
      }
      final bounds = feature.bounds;
      final isVertical = bounds.height > bounds.width;
      final splitsLeftRight =
          size.width <= 0 || (bounds.left > 0 && bounds.right < size.width);
      if (isVertical && splitsLeftRight) {
        return bounds;
      }
    }
    return null;
  }
}

/// Constrains [child] to a single display sub-screen on foldable devices so
/// dialogs, sheets, and single-pane flows are never split across a hinge.
class FoldAwareSubScreen extends StatelessWidget {
  const FoldAwareSubScreen({
    super.key,
    this.anchorPoint,
    required this.child,
  });

  /// Optional anchor point used to choose which sub-screen hosts [child].
  final Offset? anchorPoint;

  /// Content rendered inside the selected sub-screen.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DisplayFeatureSubScreen(
      anchorPoint: anchorPoint,
      child: child,
    );
  }
}

/// Centers and constrains wide content on medium/expanded screens while
/// remaining full-width on compact phones.
class AdaptiveContentWidth extends StatelessWidget {
  const AdaptiveContentWidth({
    super.key,
    required this.child,
    this.maxWidth,
    this.padding,
    this.alignment = Alignment.topCenter,
  });

  /// The content to constrain on wide viewports.
  final Widget child;

  /// Optional override for [AdaptiveLayout.contentMaxWidth].
  final double? maxWidth;

  /// Optional padding applied around [child] inside the width constraint.
  final EdgeInsetsGeometry? padding;

  /// Alignment used when the viewport is wider than the effective max width.
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final layout = AdaptiveLayout.of(context);
    final effectiveMaxWidth = maxWidth ?? layout.contentMaxWidth;

    Widget content = child;
    if (padding != null) {
      content = Padding(
        padding: padding!,
        child: content,
      );
    }

    if (!effectiveMaxWidth.isFinite) {
      return content;
    }

    return Align(
      alignment: alignment,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: effectiveMaxWidth),
        child: content,
      ),
    );
  }
}
