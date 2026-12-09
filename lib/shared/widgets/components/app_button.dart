import 'package:flutter/material.dart';

import 'package:sirati/core/l10n/remote_l10n.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/directional_icon.dart';
import 'package:sirati/shared/widgets/motion.dart';

enum AppButtonVariant { primary, secondary, text, destructive }

/// Token-driven button (SIRATI-21). Min 48px target, semantic label, RTL-safe.
///
/// iOS 26 (ticket 10): primary and destructive are filled capsules; secondary
/// is a grey filled capsule on the page's fill ([PageSurface.fillOf]).
/// Disabled primary and destructive buttons (not loading) take that same
/// grey page fill with a secondary-ink label (ticket 23).
class AppButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final IconData? icon;
  final bool isLoading;
  final bool expand;

  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.icon,
    this.isLoading = false,
    this.expand = true,
  });

  const AppButton.primary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.expand = true,
  }) : variant = AppButtonVariant.primary;

  const AppButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.expand = true,
  }) : variant = AppButtonVariant.secondary;

  const AppButton.text({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.expand = false,
  }) : variant = AppButtonVariant.text;

  const AppButton.destructive({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.expand = true,
  }) : variant = AppButtonVariant.destructive;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final enabled = onPressed != null && !isLoading;
    final style = AppTypography.of(context, AppTypography.labelLg);
    final l10n =
        Localizations.of<AppLocalizations>(context, AppLocalizations) ??
            RemoteL10n.current;
    final loadingStatus = l10n.sharedLoading;

    final foreground =
        !enabled && !isLoading ? c.textSecondary : _foreground(c);

    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      children: [
        if (isLoading)
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              semanticsLabel: loadingStatus,
              color: variant == AppButtonVariant.primary
                  ? c.onPrimary
                  : variant == AppButtonVariant.destructive
                      ? c.onError
                      : c.primaryInk,
            ),
          )
        else if (icon != null)
          DirectionalIcon.isDirectional(icon!)
              ? DirectionalIcon(icon!, size: 18, color: foreground)
              : Icon(icon, size: 18, color: foreground),
        if (isLoading || icon != null) const SizedBox(width: AppSpacing.xs),
        Flexible(
          child: MotionMorph(
            morphKey: label,
            pop: false,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: style.copyWith(color: foreground),
            ),
          ),
        ),
      ],
    );

    final minSize = Size(
      expand ? double.infinity : AppTouchTarget.min,
      AppTouchTarget.min,
    );

    late final Widget button;
    switch (variant) {
      case AppButtonVariant.primary:
        button = ElevatedButton(
          onPressed: enabled ? onPressed : null,
          style: ElevatedButton.styleFrom(
            minimumSize: minSize,
            backgroundColor: c.primary,
            disabledBackgroundColor:
                isLoading ? c.primary : PageSurface.fillOf(context),
            disabledForegroundColor: isLoading ? c.onPrimary : c.textSecondary,
            foregroundColor: c.onPrimary,
            elevation: 0,
            shape: const StadiumBorder(),
          ),
          child: child,
        );
      case AppButtonVariant.secondary:
        final disabled = !enabled && !isLoading;
        final secondaryButton = OutlinedButton(
          onPressed: enabled ? onPressed : null,
          style: OutlinedButton.styleFrom(
            minimumSize: minSize,
            backgroundColor: disabled
                ? PageSurface.fillOf(context)
                : Colors.transparent, // ignore: hardcoded_color -- transparent fill inside GlassSurface
            disabledBackgroundColor: disabled
                ? PageSurface.fillOf(context)
                : Colors.transparent, // ignore: hardcoded_color -- transparent fill inside GlassSurface
            side: disabled ? BorderSide(color: c.outline) : BorderSide.none,
            shape: const StadiumBorder(),
            foregroundColor: c.primaryInk,
            disabledForegroundColor:
                isLoading ? c.primaryInk : c.textSecondary,
          ),
          child: child,
        );
        // Frosted Liquid Glass capsule with hairline rim and soft lift (iOS 26)
        // when enabled or loading; neutral filled capsule when disabled so it
        // stays visible on light surfaces.
        button = disabled
            ? secondaryButton
            : GlassSurface(
                borderRadius: BorderRadius.circular(999),
                elevated: enabled,
                showBorder: true,
                child: secondaryButton,
              );
      case AppButtonVariant.text:
        button = TextButton(
          onPressed: enabled ? onPressed : null,
          style: TextButton.styleFrom(
            minimumSize: minSize,
            foregroundColor: c.primaryInk,
            disabledForegroundColor: c.textSecondary,
            shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
          ),
          child: child,
        );
      case AppButtonVariant.destructive:
        button = ElevatedButton(
          onPressed: enabled ? onPressed : null,
          style: ElevatedButton.styleFrom(
            minimumSize: minSize,
            backgroundColor: c.error,
            disabledBackgroundColor:
                isLoading ? c.error : PageSurface.fillOf(context),
            disabledForegroundColor: isLoading ? c.onError : c.textSecondary,
            foregroundColor: c.onError,
            elevation: 0,
            shape: const StadiumBorder(),
          ),
          child: child,
        );
    }

    return PressScale(enabled: enabled, child: button);
  }

  Color _foreground(SiratiColors c) {
    switch (variant) {
      case AppButtonVariant.primary:
        return c.onPrimary;
      case AppButtonVariant.destructive:
        return c.onError;
      case AppButtonVariant.secondary:
      case AppButtonVariant.text:
        return c.primaryInk;
    }
  }
}
