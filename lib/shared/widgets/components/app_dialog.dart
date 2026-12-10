import 'package:flutter/material.dart';

import 'package:sirati/core/l10n/remote_l10n.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/app_button.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Shows any dialog the Sirati way: it fades in and grows from 96% over
/// `medium` (leaving over `fast`), and with reduced motion it simply
/// appears. Every dialog in the app goes through here, so they all move
/// alike.
Future<T?> showSiratiDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  return navigator.push<T>(
    SiratiDialogRoute<T>(
      context: context,
      builder: builder,
      barrierDismissible: barrierDismissible,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
    ),
  );
}

/// The dialog route behind [showSiratiDialog].
class SiratiDialogRoute<T> extends DialogRoute<T> {
  SiratiDialogRoute({
    required super.context,
    required super.builder,
    super.themes,
    super.barrierDismissible,
    super.barrierLabel,
  });

  /// Smallest scale as it grows in.
  static const scaleFrom = .96;

  @override
  Duration get transitionDuration => MotionDurations.medium;

  @override
  Duration get reverseTransitionDuration => MotionDurations.fast;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MotionSettings.reduce(context)) return child;
    final a = CurvedAnimation(
      parent: animation,
      curve: MotionCurves.enter,
      reverseCurve: MotionCurves.exit,
    );
    // Use ScaleTransition without an ancestor FadeTransition/Opacity so the
    // dialog's BackdropFilter blur is never starved by a saveLayer during motion.
    return ScaleTransition(
      scale: Tween<double>(begin: scaleFrom, end: 1).animate(a),
      child: child,
    );
  }
}

Future<T?> showAppDialog<T>({
  required BuildContext context,
  required String title,
  required String body,
  String? confirmLabel,
  String? cancelLabel,
  VoidCallback? onConfirm,
  bool destructive = false,
}) {
  return showSiratiDialog<T>(
    context: context,
    builder: (context) {
      final c = context.sirati;
      final resolvedConfirm = confirmLabel ??
          (Localizations.of<AppLocalizations>(
                    context,
                    AppLocalizations,
                  ) ??
                  RemoteL10n.current)
              .sharedOk;
      return Dialog(
        backgroundColor: c.surface.withValues(alpha: 0),
        surfaceTintColor: c.surface.withValues(alpha: 0),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.xlAll),
        child: Semantics(
          scopesRoute: true,
          explicitChildNodes: true,
          namesRoute: true,
          label: MaterialLocalizations.of(context).alertDialogLabel,
          child: GlassSurface(
            variant: GlassVariant.floating,
            borderRadius: AppRadius.xlAll,
            elevated: true,
            showBorder: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.xl,
                AppSpacing.xl,
                AppSpacing.lg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    style: AppTypography.of(context, AppTypography.titleLg),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Text(
                        body,
                        style: AppTypography.of(
                          context,
                          AppTypography.bodyMd,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  OverflowBar(
                    alignment: MainAxisAlignment.end,
                    spacing: AppSpacing.xs,
                    overflowSpacing: AppSpacing.xs,
                    children: [
                      if (cancelLabel != null)
                        AppButton.text(
                          label: cancelLabel,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      AppButton(
                        label: resolvedConfirm,
                        variant: destructive
                            ? AppButtonVariant.destructive
                            : AppButtonVariant.primary,
                        expand: false,
                        onPressed: () {
                          Navigator.of(context).pop();
                          onConfirm?.call();
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

enum SiratiDialogActionTone { neutral, primary, destructive }

class SiratiDialogAction<T> {
  const SiratiDialogAction({
    required this.label,
    required this.value,
    this.tone = SiratiDialogActionTone.neutral,
  });

  final String label;
  final T value;
  final SiratiDialogActionTone tone;
}

/// Shows an iOS 26 squircle alert dialog with centered copy and soft-filled
/// stadium-pill action buttons.
Future<T?> showSiratiSheetDialog<T>({
  required BuildContext context,
  required String title,
  required String body,
  required List<SiratiDialogAction<T>> actions,
  bool stackedActions = false,
  bool barrierDismissible = true,
}) {
  return showSiratiDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (context) {
      final c = context.sirati;
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final radius = BorderRadius.circular(28);
      final textScale = MediaQuery.textScalerOf(context).scale(1);

      return Dialog(
        backgroundColor: c.surface.withValues(alpha: 0),
        surfaceTintColor: c.surface.withValues(alpha: 0),
        elevation: 0,
        shape: ContinuousRectangleBorder(borderRadius: radius),
        child: Semantics(
          scopesRoute: true,
          explicitChildNodes: true,
          namesRoute: true,
          label: MaterialLocalizations.of(context).alertDialogLabel,
          child: GlassSurface(
            variant: GlassVariant.floating,
            borderRadius: radius,
            elevated: true,
            showBorder: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xl,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: AppTypography.of(context, AppTypography.headline),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Text(
                        body,
                        textAlign: TextAlign.center,
                        style: AppTypography.of(
                          context,
                          AppTypography.bodyMd,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final useColumn = stackedActions ||
                          actions.length > 2 ||
                          textScale >= 1.35 ||
                          constraints.maxWidth < 220;

                      if (useColumn) {
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < actions.length; i++) ...[
                              if (i > 0) const SizedBox(height: AppSpacing.xs),
                              _SheetDialogPillButton<T>(
                                action: actions[i],
                                isDark: isDark,
                              ),
                            ],
                          ],
                        );
                      }

                      return Row(
                        children: [
                          for (var i = 0; i < actions.length; i++) ...[
                            if (i > 0) const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: _SheetDialogPillButton<T>(
                                action: actions[i],
                                isDark: isDark,
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _SheetDialogPillButton<T> extends StatelessWidget {
  const _SheetDialogPillButton({
    required this.action,
    required this.isDark,
  });

  final SiratiDialogAction<T> action;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final (bg, fg) = switch (action.tone) {
      SiratiDialogActionTone.neutral => (
          isDark ? c.surfaceContainer : c.cardFill,
          c.textPrimary,
        ),
      SiratiDialogActionTone.primary => (c.primary, c.onPrimary),
      SiratiDialogActionTone.destructive => (c.errorLight, c.onErrorContainer),
    };

    return PressScale(
      child: FilledButton(
        onPressed: () => Navigator.of(context).pop(action.value),
        style: FilledButton.styleFrom(
          minimumSize: const Size(AppTouchTarget.min, AppTouchTarget.min),
          backgroundColor: bg,
          foregroundColor: fg,
          elevation: 0,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          shape: const StadiumBorder(),
        ),
        child: Text(
          action.label,
          textAlign: TextAlign.center,
          style: AppTypography.of(context, AppTypography.labelLg, color: fg),
        ),
      ),
    );
  }
}
