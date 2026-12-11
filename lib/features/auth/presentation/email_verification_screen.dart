import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/routing/app_router.dart';
import 'package:sirati/core/utils/latin_digits.dart';
import 'package:sirati/core/utils/root_navigation.dart';
import 'package:sirati/features/auth/data/auth_session_guard.dart';
import 'package:sirati/features/auth/presentation/login_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/services/auth_api_service_provider.dart';
import 'package:sirati/shared/services/local_session_cleanup.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/app_snack_bar.dart';
import 'package:sirati/shared/widgets/auth_form_constraint.dart';
import 'package:sirati/shared/widgets/auth_hero_page.dart';
import 'package:sirati/shared/widgets/form_fields.dart';
import 'package:sirati/shared/widgets/form_reveal.dart';
import 'package:sirati/shared/widgets/lively_icon.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/submit_button.dart';
import 'package:sirati/shared/widgets/success_beat.dart';

/// 6-digit OTP email verification after register / unverified login.
///
/// Always shown as the root route: leaving (on-screen or system Back) signs
/// out and returns to Login, so an unverified session never lingers.
class EmailVerificationScreen extends ConsumerStatefulWidget {
  const EmailVerificationScreen({
    super.key,
    required this.email,
    this.guardToken,
  });

  final Object? guardToken;

  static const resendMorphKey = ValueKey('otp-resend-morph');
  static const otpBoxesKey = ValueKey('otp-boxes-row');

  static ValueKey<String> otpBoxKey(int index) => ValueKey('otp-box-$index');

  static ValueKey<String> errorShakeKey(int trigger) =>
      ValueKey('otp-error-shake-$trigger');

  final String email;

  @override
  ConsumerState<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState
    extends ConsumerState<EmailVerificationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeFieldKey = GlobalKey<FormFieldState<String>>();
  final _codeController = TextEditingController();
  final _codeFocusNode = FocusNode(debugLabel: 'OtpCodeInput');
  final _codeErrorNotifier = ValueNotifier<String?>(null);
  bool _leaving = false;
  late String _email;

  bool _isLoading = false;
  bool _isResending = false;
  bool _submitted = false;
  bool _verified = false;
  int _resendCooldown = 0;
  int _previousCodeLength = 0;
  int _errorShakeTrigger = 0;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    _email = widget.email.trim();
    _startCooldown(60);
    if (_email.isEmpty) {
      unawaited(_resolveEmail());
    }
  }

  Future<void> _resolveEmail() async {
    try {
      final user = await ref.read(authApiServiceProvider).me();
      final resolved = user?.email.trim() ?? '';
      if (mounted && resolved.isNotEmpty) {
        setState(() => _email = resolved);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    AuthSessionGuard.clearVerifyPrompt(widget.guardToken);
    _cooldownTimer?.cancel();
    _codeController.dispose();
    _codeFocusNode.dispose();
    _codeErrorNotifier.dispose();
    super.dispose();
  }

  void _focusOtpInput() {
    if (!_codeFocusNode.hasFocus) {
      _codeFocusNode.requestFocus();
    }
  }

  void _syncValidationError(String? error) {
    if (_codeErrorNotifier.value == error) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _codeErrorNotifier.value = error;
      });
    } else {
      _codeErrorNotifier.value = error;
    }
  }

  void _startCooldown(int seconds) {
    _cooldownTimer?.cancel();
    setState(() => _resendCooldown = seconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCooldown <= 1) {
        timer.cancel();
        setState(() => _resendCooldown = 0);
      } else {
        setState(() => _resendCooldown -= 1);
      }
    });
  }

  Future<void> _verify() async {
    // One request at a time: auto-submit, keyboard Done, the button and the
    // snackbar Retry can all fire.
    // A snackbar Retry can outlive this screen.
    if (_isLoading || !mounted) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _submitted = true);
    if (!validateAndReveal(_formKey)) {
      setState(() => _errorShakeTrigger++);
      unawaited(HapticFeedback.selectionClick());
      return;
    }

    setState(() => _isLoading = true);
    try {
      await ref
          .read(authApiServiceProvider)
          .verifyEmail(code: _codeController.text.trim());
      if (!mounted) return;
      setState(() => _verified = true);
      unawaited(SuccessBeat.celebrate(context));
      AppSnackBar.success(
        context,
        l10n.authVerifySuccess,
      );
      AppRouter.openAfterAuth(context);
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() => _errorShakeTrigger++);
        unawaited(HapticFeedback.selectionClick());
        AppSnackBar.fromException(
          context,
          exception,
          retryLabel: l10n.authRetry,
          onRetry: () => unawaited(_verify()),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _errorShakeTrigger++);
        unawaited(HapticFeedback.selectionClick());
        AppSnackBar.error(
          context,
          l10n.authVerifyUnexpectedError,
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _resend() async {
    if (_resendCooldown > 0 || _isResending) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _isResending = true);
    try {
      await ref.read(authApiServiceProvider).resendVerification();
      if (!mounted) return;
      _startCooldown(60);
      AppSnackBar.success(context, l10n.authVerifyCodeResent);
    } on ApiException catch (exception) {
      if (mounted) {
        AppSnackBar.fromException(context, exception);
      }
    } catch (_) {
      if (mounted) {
        AppSnackBar.error(
          context,
          l10n.authVerifyResendFailed,
        );
      }
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  Future<void> _leave() async {
    if (_leaving) return;
    _leaving = true;
    try {
      await ref.read(authApiServiceProvider).logout();
    } catch (error) {
      if (!mounted) return;
      if (error is LocalSessionCleanupException && error.tokenCleared) {
        AppSnackBar.error(
          context,
          AppLocalizations.of(context).logOutPartial,
        );
      } else {
        // Keep a session whose token could not be removed on this screen.
        _leaving = false;
        AppSnackBar.error(
          context,
          AppLocalizations.of(context).logOutFailed,
        );
        return;
      }
    }
    if (!mounted) return;
    replaceRoot(context, const LoginScreen());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        backgroundColor: context.sirati.background,
        body: SafeArea(
          child: AuthFormConstraint(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: AuthTopBar(
                    onBack: () => unawaited(_leave()),
                    backTooltip: l10n.authVerifyBackToSignIn,
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          MotionReveal(
                            order: 0,
                            child: Center(
                              child: AnimatedContainer(
                                duration: MotionSettings.reduce(context)
                                    ? Duration.zero
                                    : MotionDurations.medium,
                                curve: MotionCurves.state,
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  color: _verified
                                      ? context.sirati.successLight
                                      : context.sirati.primaryLight,
                                  shape: BoxShape.circle,
                                ),
                                child: MotionMorph(
                                  morphKey: _verified,
                                  child: LivelyIcon(
                                    _verified
                                        ? Icons.verified_rounded
                                        : Icons.mark_email_unread_outlined,
                                    size: 32,
                                    color: _verified
                                        ? context.sirati.onSuccessContainer
                                        : context.sirati.primaryInk,
                                    life: _verified
                                        ? IconLife.none
                                        : IconLife.float,
                                    plays: 1,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Semantics(
                            header: true,
                            child: Text(
                              l10n.authVerifyTitle,
                              textAlign: TextAlign.center,
                              style: AppTypography.of(
                                context,
                                AppTypography.largeTitle,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            l10n.authVerifyCodeSentTo,
                            textAlign: TextAlign.center,
                            style: AppTypography.of(
                              context,
                              AppTypography.bodyLg,
                              color: context.sirati.textSecondary,
                            ),
                          ),
                          if (_email.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Center(
                              child: Text(
                                _email,
                                textDirection: TextDirection.ltr,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: context.sirati.primaryInk,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 28),
                          MotionReveal(
                            order: 1,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  l10n.authVerificationCodeLabel,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: context.sirati.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                _OtpErrorShake(
                                  trigger: _errorShakeTrigger,
                                  child: _OtpCodeInput(
                                    fieldKey: _codeFieldKey,
                                    controller: _codeController,
                                    focusNode: _codeFocusNode,
                                    errorNotifier: _codeErrorNotifier,
                                    submitted: _submitted,
                                    label: l10n.authVerificationCodeLabel,
                                    requiredMessage: l10n.authCodeRequired,
                                    onTapFocus: _focusOtpInput,
                                    onChanged: (value) {
                                      final length = value.trim().length;
                                      if (_codeErrorNotifier.value != null &&
                                          length == 6) {
                                        _codeFieldKey.currentState?.validate();
                                      }
                                      if (length > _previousCodeLength &&
                                          !MotionSettings.reduce(context)) {
                                        unawaited(
                                          HapticFeedback.selectionClick(),
                                        );
                                      }
                                      _previousCodeLength = length;
                                      if (length == 6) {
                                        unawaited(_verify());
                                      }
                                    },
                                    onSubmitted: () => unawaited(_verify()),
                                    onSyncError: _syncValidationError,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          MotionReveal(
                            order: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SubmitButton(
                                  label: l10n.authVerifyButton,
                                  loadingLabel: l10n.authVerifying,
                                  isLoading: _isLoading,
                                  icon: Icons.verified_outlined,
                                  onPressed: () => unawaited(_verify()),
                                ),
                                const SizedBox(height: AppSpacing.md),
                                Center(
                                  child: TextButton(
                                    // The countdown is information, not a dead control: keep it readable
                                    // while the button is disabled.
                                    style: TextButton.styleFrom(
                                      disabledForegroundColor:
                                          context.sirati.textSecondary,
                                    ),
                                    onPressed:
                                        (_resendCooldown > 0 || _isResending)
                                            ? null
                                            : () => unawaited(_resend()),
                                    child: MotionMorph(
                                      key: EmailVerificationScreen
                                          .resendMorphKey,
                                      morphKey: _isResending
                                          ? 'sending'
                                          : _resendCooldown > 0
                                              ? 'cooldown'
                                              : 'ready',
                                      pop: false,
                                      child: Text(
                                        _isResending
                                            ? l10n.authSending
                                            : _resendCooldown > 0
                                                ? l10n.authResendCodeIn(
                                                    _resendCooldown)
                                                : l10n.authResendCode,
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  l10n.authVerifyCheckSpam,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: context.sirati.textHint,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Backed 6-box OTP input combining a real [TextFormField] (for native
/// autofill, paste, Arabic-digit normalization, and form validation) with the
/// 6 visual iOS 26 boxes and [AppFieldError].
class _OtpCodeInput extends StatelessWidget {
  const _OtpCodeInput({
    required this.fieldKey,
    required this.controller,
    required this.focusNode,
    required this.errorNotifier,
    required this.submitted,
    required this.label,
    required this.requiredMessage,
    required this.onTapFocus,
    required this.onChanged,
    required this.onSubmitted,
    required this.onSyncError,
  });

  final GlobalKey<FormFieldState<String>> fieldKey;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueNotifier<String?> errorNotifier;
  final bool submitted;
  final String label;
  final String requiredMessage;
  final VoidCallback onTapFocus;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted;
  final ValueChanged<String?> onSyncError;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: errorNotifier,
      builder: (context, errorText, _) {
        final hasError = errorText != null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTapFocus,
              child: Semantics(
                label: label,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    ListenableBuilder(
                      listenable: Listenable.merge([controller, focusNode]),
                      builder: (context, _) => _OtpCodeBoxes(
                        code: controller.text.trim(),
                        hasFocus: focusNode.hasFocus,
                        hasError: hasError,
                      ),
                    ),
                    Positioned.fill(
                      child: ClipRect(
                        child: Opacity(
                          opacity: 0,
                          child: TextFormField(
                            key: fieldKey,
                            controller: controller,
                            focusNode: focusNode,
                            autovalidateMode: submitted
                                ? AutovalidateMode.onUserInteraction
                                : AutovalidateMode.disabled,
                            keyboardType: TextInputType.number,
                            textDirection: TextDirection.ltr,
                            textAlign: TextAlign.center,
                            textInputAction: TextInputAction.done,
                            maxLength: 6,
                            showCursor: false,
                            style: const TextStyle(
                              fontSize: 14,
                              height: 1.0,
                              color: Colors.transparent, // ignore: hardcoded_color -- transparent backing input inside 6-box Stack
                            ),
                            autofillHints: const [AutofillHints.oneTimeCode],
                            // Accepts codes typed on Arabic keyboards (٠-٩), unlike digitsOnly.
                            inputFormatters: const [
                              LatinDigitsInputFormatter(maxLength: 6),
                            ],
                            decoration: const InputDecoration(
                              isCollapsed: true,
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              errorBorder: InputBorder.none,
                              focusedErrorBorder: InputBorder.none,
                              disabledBorder: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                              counterText: '',
                              errorStyle: TextStyle(
                                fontSize: 0,
                                height: 0.01,
                                color: Colors.transparent, // ignore: hardcoded_color -- hidden backing error; rendered via AppFieldError
                              ),
                            ),
                            onFieldSubmitted: (_) => onSubmitted(),
                            onChanged: onChanged,
                            validator: (value) {
                              final code = value?.trim() ?? '';
                              final error =
                                  code.length != 6 ? requiredMessage : null;
                              onSyncError(error);
                              return error;
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (errorText != null) AppFieldError(message: errorText),
          ],
        );
      },
    );
  }
}

/// 6-box iOS 26 OTP input visual layer, always left-to-right.
class _OtpCodeBoxes extends StatelessWidget {
  const _OtpCodeBoxes({
    required this.code,
    required this.hasFocus,
    required this.hasError,
  });

  final String code;
  final bool hasFocus;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reduce = MotionSettings.reduce(context);
    final duration = reduce ? Duration.zero : MotionDurations.fast;
    final boxFill = isDark ? c.surfaceLow : c.cardFill;
    final count = code.length.clamp(0, 6);
    final activeIndex = count < 6 ? count : 5;

    return ExcludeSemantics(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          key: EmailVerificationScreen.otpBoxesKey,
          children: [
            for (var i = 0; i < 6; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: _OtpDigitBox(
                  key: EmailVerificationScreen.otpBoxKey(i),
                  digit: i < count ? code[i] : null,
                  active: (hasFocus || count == 0) && i == activeIndex,
                  hasError: hasError,
                  fill: boxFill,
                  duration: duration,
                  reduce: reduce,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OtpDigitBox extends StatelessWidget {
  const _OtpDigitBox({
    super.key,
    required this.digit,
    required this.active,
    required this.hasError,
    required this.fill,
    required this.duration,
    required this.reduce,
  });

  final String? digit;
  final bool active;
  final bool hasError;
  final Color fill;
  final Duration duration;
  final bool reduce;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final Border? ringBorder;
    if (hasError) {
      ringBorder = Border.all(color: c.error, width: 2.0);
    } else if (active) {
      ringBorder = Border.all(color: c.primaryInk, width: 2.0);
    } else {
      ringBorder = null;
    }

    return AnimatedScale(
      scale: reduce ? 1.0 : (digit != null || active ? 1.0 : 0.96),
      duration: duration,
      curve: MotionCurves.pop,
      child: AnimatedContainer(
        duration: duration,
        curve: MotionCurves.state,
        height: 56,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(16),
          border: ringBorder,
        ),
        alignment: Alignment.center,
        child: digit != null
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  digit!,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                    color: c.textPrimary,
                  ),
                ),
              )
            : active
                ? Container(
                    width: 2,
                    height: 24,
                    decoration: BoxDecoration(
                      color: c.primaryInk,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  )
                : null,
      ),
    );
  }
}

/// Gentle horizontal shake on invalid OTP code errors; snaps cleanly under
/// [MotionSettings.reduce].
class _OtpErrorShake extends StatelessWidget {
  const _OtpErrorShake({
    required this.trigger,
    required this.child,
  });

  final int trigger;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MotionSettings.reduce(context) || trigger == 0) {
      return child;
    }
    return TweenAnimationBuilder<double>(
      key: EmailVerificationScreen.errorShakeKey(trigger),
      tween: Tween<double>(begin: 0, end: 1),
      duration: MotionDurations.shake,
      builder: (context, t, child) {
        final dx = (t == 0 || t == 1)
            ? 0.0
            : ErrorShake.amplitude * math.sin(2 * 2 * math.pi * t) * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: child,
    );
  }
}
