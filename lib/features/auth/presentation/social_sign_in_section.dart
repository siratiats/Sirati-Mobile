import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sirati/core/network/analytics_service.dart';
import 'package:sirati/core/routing/app_router.dart';
import 'package:sirati/core/utils/root_navigation.dart';
import 'package:sirati/features/auth/application/login_controller.dart';
import 'package:sirati/features/auth/application/register_controller.dart';
import 'package:sirati/features/auth/domain/social_sign_in.dart';
import 'package:sirati/features/auth/presentation/email_verification_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/theme/auth_hero_palette.dart';
import 'package:sirati/shared/widgets/app_snack_bar.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Shared by every sign-in method so they route and report alike.
void handleLoginOutcome(
  BuildContext context,
  LoginOutcome outcome, {
  required String method,
  required Future<void> Function() retry,
}) {
  final l10n = AppLocalizations.of(context);
  switch (outcome) {
    case LoginSucceeded(:final email, :final emailVerified):
      unawaited(AnalyticsService.logLoginSuccess(method: method));
      unawaited(HapticFeedback.lightImpact());
      // Unverified accounts must complete email OTP before using the app.
      if (!emailVerified) {
        replaceRoot(context, EmailVerificationScreen(email: email));
        return;
      }
      AppRouter.openAfterAuth(context);
    case LoginRejected(:final error):
      AppSnackBar.fromException(
        context,
        error,
        retryLabel: l10n.authRetry,
        onRetry: () => unawaited(retry()),
      );
    case LoginFailedUnexpectedly():
      AppSnackBar.error(
        context,
        l10n.authLoginUnexpectedError,
      );
    case LoginProviderNotConfigured():
      AppSnackBar.error(
        context,
        l10n.authSocialSignInNotConfigured(
            method == 'google' ? l10n.authSocialGoogle : l10n.authSocialApple),
      );
    case LoginIgnored():
      break;
  }
}

/// "Or continue with" and the Google / Apple Liquid Glass buttons, on Login
/// and Register. Renders nothing when the build offers neither provider.
class SocialSignInSection extends ConsumerStatefulWidget {
  static const googleButtonKey = ValueKey('social-google-button');
  static const appleButtonKey = ValueKey('social-apple-button');

  /// When true, renders the Google / Apple buttons above the divider line
  /// (used at the top of RegisterScreen so one-tap sign-up is immediately
  /// visible). Defaults to false (divider above buttons, used on LoginScreen).
  final bool dividerBelow;

  const SocialSignInSection({super.key, this.dividerBelow = false});

  @override
  ConsumerState<SocialSignInSection> createState() =>
      _SocialSignInSectionState();
}

class _SocialSignInSectionState extends ConsumerState<SocialSignInSection> {
  String? _busyProvider;

  Future<void> _runProvider(
    String provider,
    Future<LoginOutcome> Function() action,
  ) async {
    if (_busyProvider != null ||
        ref.read(loginControllerProvider) ||
        ref.read(registerControllerProvider)) {
      return;
    }
    unawaited(HapticFeedback.selectionClick());
    setState(() => _busyProvider = provider);
    try {
      final outcome = await action();
      if (!mounted) return;
      handleLoginOutcome(
        context,
        outcome,
        method: provider,
        retry: () => _runProvider(provider, action),
      );
    } finally {
      if (mounted) {
        setState(() => _busyProvider = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final social = ref.watch(socialSignInOptionsProvider);
    // Keeps the auto-dispose controller alive while a provider's picker is
    // open; Register doesn't watch it otherwise.
    final controllerBusy = ref.watch(loginControllerProvider);
    final registerBusy = ref.watch(registerControllerProvider);
    if (!social.any) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final anyBusy = controllerBusy || registerBusy || _busyProvider != null;

    // The label wraps at large text sizes instead of overflowing, and the
    // two rules stay equal so it stays centred.
    final divider = LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          Expanded(child: Divider(color: context.sirati.separator)),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(
                l10n.authOrContinueWith,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 13, color: context.sirati.textSecondary),
              ),
            ),
          ),
          Expanded(child: Divider(color: context.sirati.separator)),
        ],
      ),
    );

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final appleBg = isDark
        ? const Color(0xFFFFFFFF) // ignore: hardcoded_color -- Apple HIG dark-mode white pill
        : const Color(0xFF000000); // ignore: hardcoded_color -- Apple HIG light-mode black pill
    final appleFg = isDark
        ? const Color(0xFF000000) // ignore: hardcoded_color -- Apple HIG dark-mode black ink
        : const Color(0xFFFFFFFF); // ignore: hardcoded_color -- Apple HIG light-mode white ink

    final buttons = Row(
      children: [
        if (social.google)
          Expanded(
            child: MotionReveal(
              order: 0,
              child: _SocialButton(
                key: SocialSignInSection.googleButtonKey,
                mark: const _GoogleMark(size: 20),
                label: l10n.authSocialGoogle,
                loading: _busyProvider == 'google',
                enabled: !anyBusy,
                onTap: () => unawaited(_runProvider(
                  'google',
                  () => ref
                      .read(loginControllerProvider.notifier)
                      .signInWithGoogle(),
                )),
              ),
            ),
          ),
        if (social.google && social.apple) const SizedBox(width: 12),
        if (social.apple)
          Expanded(
            child: MotionReveal(
              order: 1,
              child: _SocialButton(
                key: SocialSignInSection.appleButtonKey,
                mark: Icon(Icons.apple, size: 22, color: appleFg),
                label: l10n.authSocialApple,
                solidBackgroundColor: appleBg,
                solidForegroundColor: appleFg,
                loading: _busyProvider == 'apple',
                enabled: !anyBusy,
                onTap: () => unawaited(_runProvider(
                  'apple',
                  () => ref
                      .read(loginControllerProvider.notifier)
                      .signInWithApple(),
                )),
              ),
            ),
          ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: widget.dividerBelow
          ? [
              buttons,
              const SizedBox(height: AppSpacing.lg),
              divider,
              const SizedBox(height: AppSpacing.lg),
            ]
          : [
              const SizedBox(height: AppSpacing.xl),
              divider,
              const SizedBox(height: AppSpacing.lg),
              buttons,
            ],
    );
  }
}

/// A capsule social sign-in button: either a frosted Liquid Glass pill (Google)
/// or an Apple HIG solid high-contrast stadium pill (Apple), with tactile
/// press scale, one-shot specular sweep, and an animated loading transition.
class _SocialButton extends StatefulWidget {
  final Widget mark;
  final String label;
  final Color? solidBackgroundColor;
  final Color? solidForegroundColor;
  final bool loading;
  final bool enabled;
  final VoidCallback onTap;

  const _SocialButton({
    super.key,
    required this.mark,
    required this.label,
    required this.onTap,
    this.solidBackgroundColor,
    this.solidForegroundColor,
    this.loading = false,
    this.enabled = true,
  });

  @override
  State<_SocialButton> createState() => _SocialButtonState();
}

class _SocialButtonState extends State<_SocialButton>
    with SingleTickerProviderStateMixin {
  static const _sweepDelayMs = 600;
  static const _sweepDurationMs = 700;
  static const _sweepTotalMs = _sweepDelayMs + _sweepDurationMs;

  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _sweepTotalMs),
  );
  late final CurvedAnimation _sweepCurve = CurvedAnimation(
    parent: _sweep,
    curve: const Interval(
      _sweepDelayMs / _sweepTotalMs,
      1.0,
      curve: MotionCurves.expoOut,
    ),
  );
  bool _sweepTriggered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MotionSettings.reduce(context);
    if (reduced) {
      if (_sweep.isAnimating || _sweep.value != 0) {
        _sweep.stop();
        _sweep.value = 0;
      }
      return;
    }
    if (!_sweepTriggered) {
      _sweepTriggered = true;
      unawaited(_sweep.forward());
    }
  }

  @override
  void dispose() {
    _sweepCurve.dispose();
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final reduced = MotionSettings.reduce(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final solidBg = widget.solidBackgroundColor;
    final foregroundColor = widget.solidForegroundColor ?? c.textPrimary;
    final spinnerColor = widget.solidForegroundColor ?? c.primary;
    final pressBase = solidBg ?? c.surface;

    final inner = Stack(
      fit: StackFit.passthrough,
      children: [
        InkWell(
          onTap: widget.enabled && !widget.loading ? widget.onTap : null,
          customBorder: const StadiumBorder(),
          overlayColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.pressed)
                ? c.pressOverlay(pressBase)
                : null,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: AnimatedSwitcher(
                duration: reduced ? Duration.zero : MotionDurations.morph,
                switchInCurve: MotionCurves.expoOut,
                switchOutCurve: MotionCurves.exit,
                child: widget.loading
                    ? SizedBox(
                        key: const ValueKey('social-loading'),
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(spinnerColor),
                        ),
                      )
                    : Row(
                        key: const ValueKey('social-content'),
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          widget.mark,
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              widget.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: foregroundColor,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
        if (!reduced)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                key: const ValueKey('social-specular-sweep'),
                painter: _SpecularSweepPainter(
                  progress: _sweepCurve,
                  isDark: isDark,
                  rtl: rtl,
                ),
              ),
            ),
          ),
      ],
    );

    return PressScale(
      enabled: widget.enabled && !widget.loading,
      child: solidBg != null
          ? Material(
              color: solidBg,
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: inner,
            )
          : GlassSurface(
              borderRadius: BorderRadius.circular(999),
              elevated: true,
              showBorder: true,
              child: inner,
            ),
    );
  }
}

/// Paints a single subtle translucent specular highlight gliding once across
/// the Liquid Glass pill surface. Paints nothing before start or after end.
class _SpecularSweepPainter extends CustomPainter {
  final Animation<double> progress;
  final bool isDark;
  final bool rtl;

  _SpecularSweepPainter({
    required this.progress,
    required this.isDark,
    required this.rtl,
  }) : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t <= 0.0 || t >= 1.0 || size.isEmpty) return;

    final edgeFade = t < 0.15
        ? t / 0.15
        : (t > 0.85 ? (1.0 - t) / 0.15 : 1.0);
    final peakAlpha = (isDark ? 0.16 : 0.34) * edgeFade;
    final bandWidth = size.width * 0.42;
    final travel = size.width + bandWidth * 2;
    final centerX = rtl
        ? (size.width + bandWidth) - travel * t
        : -bandWidth + travel * t;

    final rect = Offset.zero & size;
    final slant = size.height * 0.35;
    final shader = LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [
        Colors.white.withValues(alpha: 0), // ignore: hardcoded_color -- optical specular sheen gradient
        Colors.white.withValues(alpha: peakAlpha), // ignore: hardcoded_color -- optical specular sheen gradient
        Colors.white.withValues(alpha: 0), // ignore: hardcoded_color -- optical specular sheen gradient
      ],
      stops: const [0.0, 0.5, 1.0],
    ).createShader(
      Rect.fromLTRB(
        centerX - bandWidth / 2 - slant,
        0,
        centerX + bandWidth / 2 + slant,
        size.height,
      ),
    );

    canvas.drawRect(rect, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_SpecularSweepPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.isDark != isDark ||
      oldDelegate.rtl != rtl;
}

/// Google's four-colour "G", drawn so the button needs no image asset.
class _GoogleMark extends StatelessWidget {
  final double size;

  const _GoogleMark({required this.size});

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: const CustomPaint(painter: _GoogleMarkPainter()),
    );
  }
}

class _GoogleMarkPainter extends CustomPainter {
  const _GoogleMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.2;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    Paint arc(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    // Radians clockwise from 3 o'clock; the opening faces right.
    canvas
      ..drawArc(rect, -0.80, -1.55, false, arc(AuthHeroPalette.googleRed))
      ..drawArc(rect, -2.35, -1.60, false, arc(AuthHeroPalette.googleYellow))
      ..drawArc(rect, 2.33, -1.60, false, arc(AuthHeroPalette.googleGreen))
      ..drawArc(rect, 0.73, -0.73, false, arc(AuthHeroPalette.googleBlue))
      ..drawLine(
        Offset(size.width / 2, size.height / 2),
        Offset(size.width - stroke / 2, size.height / 2),
        arc(AuthHeroPalette.googleBlue),
      );
  }

  @override
  bool shouldRepaint(_GoogleMarkPainter oldDelegate) => false;
}
