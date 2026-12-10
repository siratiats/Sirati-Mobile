import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sirati/core/network/analytics_service.dart';
import 'package:sirati/core/routing/app_router.dart';
import 'package:sirati/core/routing/app_routes.dart';
import 'package:sirati/core/routing/fade_through_page_route.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/core/utils/root_navigation.dart';
import 'package:sirati/features/auth/application/login_controller.dart';
import 'package:sirati/features/auth/application/register_controller.dart';
import 'package:sirati/features/auth/domain/registration_rules.dart';
import 'package:sirati/features/auth/presentation/email_verification_screen.dart';
import 'package:sirati/features/auth/presentation/login_screen.dart';
import 'package:sirati/features/auth/presentation/register/register_widgets.dart';
import 'package:sirati/features/auth/presentation/social_sign_in_section.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/city.dart';
import 'package:sirati/shared/models/job_title.dart';
import 'package:sirati/shared/services/cities_provider.dart';
import 'package:sirati/shared/services/job_titles_provider.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/app_snack_bar.dart';
import 'package:sirati/shared/widgets/auth_hero_page.dart';
import 'package:sirati/shared/widgets/city_picker_field.dart';
import 'package:sirati/shared/widgets/form_fields.dart';
import 'package:sirati/shared/widgets/form_reveal.dart';
import 'package:sirati/shared/widgets/job_title_picker_field.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/password_strength_meter.dart';
import 'package:sirati/shared/widgets/password_visibility_toggle.dart';
import 'package:sirati/shared/widgets/submit_button.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  /// Key for the living form progress rail at the top of the registration form.
  static const progressRailKey = ValueKey('register-progress-rail');

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _locationController = TextEditingController();
  final _passwordController = TextEditingController();
  final _jobTitleOtherController = TextEditingController();

  bool _obscurePassword = true;
  bool _agreedToTerms = false;
  bool _submitted = false;
  bool _showFormBanner = false;
  int _bannerShakeCount = 0;
  int _lastValidRequiredCount = 0;
  City? _selectedCity;
  JobTitle? _selectedJobTitle;

  bool get _isCityOther => _selectedCity?.isOther == true;
  bool get _isOther => _selectedJobTitle?.isOther == true;

  bool get _hasValidCity =>
      _selectedCity != null &&
      (!_isCityOther || RegistrationRules.location(_locationController.text) == null);

  int get _validRequiredCount {
    var count = 0;
    if (RegistrationRules.name(_nameController.text) == null) count++;
    if (RegistrationRules.email(_emailController.text) == null) count++;
    if (RegistrationRules.phone(_phoneController.text) == null) count++;
    if (_hasValidCity) count++;
    if (RegistrationRules.password(_passwordController.text) == null) count++;
    if (_agreedToTerms) count++;
    return count;
  }

  double get _formProgress => _validRequiredCount / 6.0;

  void _onRequiredFieldChanged() {
    final next = _validRequiredCount;
    if (next != _lastValidRequiredCount) {
      _lastValidRequiredCount = next;
      if (mounted) setState(() {});
    }
  }

  @override
  void initState() {
    super.initState();
    _nameController.addListener(_onRequiredFieldChanged);
    _emailController.addListener(_onRequiredFieldChanged);
    _phoneController.addListener(_onRequiredFieldChanged);
    _locationController.addListener(_onRequiredFieldChanged);
    _passwordController.addListener(_onRequiredFieldChanged);
    if (!kIsWeb && Firebase.apps.isNotEmpty) {
      unawaited(FirebaseCrashlytics.instance.log('RegisterScreen opened'));
    }
  }

  @override
  void dispose() {
    _nameController.removeListener(_onRequiredFieldChanged);
    _emailController.removeListener(_onRequiredFieldChanged);
    _phoneController.removeListener(_onRequiredFieldChanged);
    _locationController.removeListener(_onRequiredFieldChanged);
    _passwordController.removeListener(_onRequiredFieldChanged);
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _locationController.dispose();
    _passwordController.dispose();
    _jobTitleOtherController.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (ref.read(registerControllerProvider) ||
        ref.read(loginControllerProvider)) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    setState(() {
      _submitted = true;
      _showFormBanner = false;
    });

    final valid = validateAndReveal(_formKey);
    final cityValid = _hasValidCity;
    final otherError = RegistrationRules.jobTitleOther(
      _jobTitleOtherController.text,
      isOther: _isOther,
    );
    if (!valid || !cityValid || !_agreedToTerms || otherError != null) {
      setState(() {
        _showFormBanner = true;
        _bannerShakeCount++;
      });
      unawaited(HapticFeedback.selectionClick());
      if (!_agreedToTerms) {
        AppSnackBar.warning(
          context,
          l10n.authAgreeTermsRequired,
        );
      }
      return;
    }

    final resolvedLocation = _isCityOther
        ? _locationController.text
        : (_selectedCity?.nameAr ?? _locationController.text);

    final outcome = await ref.read(registerControllerProvider.notifier).submit(
          RegistrationInput(
            name: _nameController.text,
            email: _emailController.text,
            password: _passwordController.text,
            phone: _phoneController.text,
            location: resolvedLocation,
            cityCode: _selectedCity?.code,
            jobTitleId: _selectedJobTitle?.id,
            jobTitleIsOther: _isOther,
            jobTitleOther: _jobTitleOtherController.text,
          ),
        );
    if (!mounted) return;

    switch (outcome) {
      case RegisterSucceeded(:final email):
        unawaited(AnalyticsService.logRegisterSuccess());
        unawaited(HapticFeedback.lightImpact());
        replaceRoot(context, EmailVerificationScreen(email: email));
      case RegisterRejected(:final error):
        AppSnackBar.fromException(
          context,
          error,
          retryLabel: l10n.authRetry,
          onRetry: _register,
        );
      case RegisterFailedUnexpectedly():
        AppSnackBar.error(
          context,
          l10n.authRegisterUnexpectedError,
        );
      case RegisterIgnored():
        break;
    }
  }

  void _handleBack() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      unawaited(navigator.pushNamedAndRemoveUntil(
        AppRoutes.splash,
        (route) => false,
      ));
    }
  }

  void _goToLogin() {
    // A peer, not a step deeper: fade through.
    unawaited(Navigator.of(context).pushReplacement(
      FadeThroughPageRoute<void>(builder: (_) => const LoginScreen()),
    ));
  }

  AutovalidateMode get _autovalidate => _submitted
      ? AutovalidateMode.onUserInteraction
      : AutovalidateMode.disabled;

  String? Function(String?) _validator(
    FieldError? Function(String?) rule, {
    required String requiredText,
    int? max,
  }) {
    return (value) {
      final error = rule(value);
      if (error == null) return null;
      return fieldErrorText(
        error,
        l10n: AppLocalizations.of(context),
        requiredText: requiredText,
        max: max,
      );
    };
  }

  @override
  Widget build(BuildContext context) {
    final en = AppLocale.isEnglish(context);
    final l10n = AppLocalizations.of(context);
    final isLoading = ref.watch(registerControllerProvider);
    final isSocialSigningIn = ref.watch(loginControllerProvider);
    final citiesAsync = ref.watch(citiesProvider);
    final cities = citiesAsync.value ?? City.bundledSaudiCities;
    final jobTitles = ref.watch(jobTitlesProvider);
    final looksGood = l10n.authLooksGood;
    void next(String _) => FocusScope.of(context).nextFocus();

    final cityError =
        _submitted && _selectedCity == null ? l10n.authCityRequired : null;
    final otherError = _submitted
        ? RegistrationRules.jobTitleOther(
            _jobTitleOtherController.text,
            isOther: _isOther,
          )
        : null;
    final otherRequired = l10n.authJobTitleOtherRequired;

    return Scaffold(
      backgroundColor: context.sirati.background,
      body: AuthHeroPage(
        size: AuthHeroSize.compact,
        title: l10n.authRegisterHeroTitle,
        subtitle: l10n.authRegisterHeroSubtitle,
        markHeroTag: 'sirati-brand-mark',
        onBack: _handleBack,
        card: MotionReveal(
          order: 0,
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _RegisterProgressRail(progress: _formProgress),
                const SizedBox(height: AppSpacing.md),
                MotionExpandSlot(
                  child: _showFormBanner
                      ? _RegisterBannerShake(
                          key: const ValueKey('register-form-error-slot'),
                          trigger: _bannerShakeCount,
                          child: AppFormErrorBanner(
                            key: const ValueKey('register-form-error'),
                            message: l10n.authFixHighlightedFields,
                            onDismiss: () =>
                                setState(() => _showFormBanner = false),
                          ),
                        )
                      : const SizedBox.shrink(
                          key: ValueKey('register-form-error-empty'),
                        ),
                ),
                const SocialSignInSection(dividerBelow: true),
                FieldLabel(text: l10n.authFullNameLabel),
                AppTextFormField(
                  controller: _nameController,
                  showSuccessWhenValid: true,
                  successMessage: looksGood,
                  autovalidateMode: _autovalidate,
                  textAlign: TextAlign.start,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  onFieldSubmitted: next,
                  hintText: l10n.authFullNameHint,
                  prefixIcon: const Icon(Icons.person_outline_rounded),
                  validator: _validator(
                    RegistrationRules.name,
                    requiredText: l10n.authNameRequired,
                    max: RegistrationRules.nameMax,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                FieldLabel(text: l10n.authEmailAddressLabel),
                AppTextFormField(
                  controller: _emailController,
                  showSuccessWhenValid: true,
                  successMessage: looksGood,
                  autovalidateMode: _autovalidate,
                  keyboardType: TextInputType.emailAddress,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.start,
                  textInputAction: TextInputAction.next,
                  onFieldSubmitted: next,
                  hintText: l10n.authRegisterEmailHint,
                  prefixIcon: const Icon(Icons.mail_outline_rounded),
                  validator: _validator(
                    RegistrationRules.email,
                    requiredText: l10n.authEmailRequired,
                    max: RegistrationRules.emailMax,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                FieldLabel(text: l10n.authPhoneLabel),
                AppTextFormField(
                  controller: _phoneController,
                  showSuccessWhenValid: true,
                  successMessage: looksGood,
                  autovalidateMode: _autovalidate,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.start,
                  textInputAction: TextInputAction.next,
                  onFieldSubmitted: next,
                  hintText: l10n.authPhoneHint,
                  prefixIcon: const Icon(Icons.phone_iphone_outlined),
                  validator: _validator(
                    RegistrationRules.phone,
                    requiredText: l10n.authPhoneRequired,
                    max: RegistrationRules.phoneMax,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                FieldLabel(text: l10n.authLocationLabel),
                CityPickerField(
                  key: const ValueKey('register-city-picker'),
                  cities: cities,
                  value: _selectedCity,
                  english: en,
                  allowClear: false,
                  loading: false,
                  errorText: cityError,
                  onChanged: (city) {
                    final wasOther = _isCityOther;
                    setState(() {
                      _selectedCity = city;
                      if (city == null) {
                        _locationController.clear();
                      } else if (!city.isOther) {
                        _locationController.text = city.nameAr;
                      } else if (!wasOther) {
                        _locationController.clear();
                      }
                    });
                    _onRequiredFieldChanged();
                  },
                  onManualEntry: (text) {
                    setState(() {
                      _locationController.text = text;
                    });
                    _onRequiredFieldChanged();
                  },
                ),
                MotionExpandSlot(
                  child: _isCityOther
                      ? Column(
                          key: const ValueKey('register-city-other'),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: AppSpacing.md),
                            AppTextFormField(
                              controller: _locationController,
                              showSuccessWhenValid: true,
                              successMessage: looksGood,
                              autovalidateMode: _autovalidate,
                              textAlign: TextAlign.start,
                              textInputAction: TextInputAction.next,
                              onFieldSubmitted: next,
                              maxLength: RegistrationRules.locationMax,
                              hintText: l10n.sharedCityOtherHint,
                              prefixIcon: const Icon(Icons.edit_outlined),
                              validator: _validator(
                                RegistrationRules.location,
                                requiredText: l10n.authLocationRequired,
                                max: RegistrationRules.locationMax,
                              ),
                            ),
                          ],
                        )
                      : const SizedBox.shrink(
                          key: ValueKey('register-city-other-empty'),
                        ),
                ),
                const SizedBox(height: AppSpacing.md),
                FieldLabel(
                  text: l10n.authJobTitleOptionalLabel,
                ),
                JobTitlePickerField(
                  titles: jobTitles.value ?? const [],
                  value: _selectedJobTitle,
                  english: en,
                  loading: jobTitles.isLoading && !jobTitles.hasValue,
                  submitted: _submitted,
                  errorText: otherError == null
                      ? null
                      : fieldErrorText(
                          otherError,
                          l10n: l10n,
                          requiredText: otherRequired,
                          max: RegistrationRules.jobTitleOtherMax,
                        ),
                  onChanged: (title) => setState(() {
                    _selectedJobTitle = title;
                    if (title?.isOther != true) {
                      _jobTitleOtherController.clear();
                    }
                  }),
                  onManualEntry: (text) => setState(() {
                    _jobTitleOtherController.text = text;
                  }),
                ),
                MotionExpandSlot(
                  child: _isOther
                      ? Column(
                          key: const ValueKey('register-job-title-other'),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: AppSpacing.md),
                            FieldLabel(
                              text: l10n.authJobTitleOtherLabel,
                            ),
                            AppTextFormField(
                              controller: _jobTitleOtherController,
                              showSuccessWhenValid: true,
                              successMessage: looksGood,
                              autovalidateMode: _autovalidate,
                              textAlign: TextAlign.start,
                              textInputAction: TextInputAction.next,
                              onFieldSubmitted: next,
                              maxLength: RegistrationRules.jobTitleOtherMax,
                              hintText: l10n.authJobTitleOtherHint,
                              prefixIcon: const Icon(Icons.edit_outlined),
                              validator: _validator(
                                (v) => RegistrationRules.jobTitleOther(
                                  v,
                                  isOther: _isOther,
                                ),
                                requiredText: otherRequired,
                                max: RegistrationRules.jobTitleOtherMax,
                              ),
                            ),
                          ],
                        )
                      : const SizedBox.shrink(
                          key: ValueKey('register-job-title-other-empty'),
                        ),
                ),
                const SizedBox(height: AppSpacing.md),
                FieldLabel(text: l10n.authPasswordLabel),
                AppTextFormField(
                  controller: _passwordController,
                  showSuccessWhenValid: true,
                  autovalidateMode: _autovalidate,
                  obscureText: _obscurePassword,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.start,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => unawaited(_register()),
                  hintText: '••••••••',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: PasswordVisibilityToggle(
                    obscured: _obscurePassword,
                    onToggle: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                  onChanged: (_) => setState(() {}),
                  validator: _validator(
                    RegistrationRules.password,
                    requiredText: l10n.authPasswordRequired,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                PasswordStrengthMeter(
                  password: _passwordController.text,
                  english: en,
                ),
                const SizedBox(height: 14),
                TermsAgreement(
                  agreed: _agreedToTerms,
                  onChanged: (value) => setState(() {
                    _agreedToTerms = value;
                    _lastValidRequiredCount = _validRequiredCount;
                  }),
                ),
                const SizedBox(height: AppSpacing.xs),
                MotionReveal(
                  order: 1,
                  child: SubmitButton(
                    label: l10n.authCreateAccountButton,
                    loadingLabel: l10n.authCreatingAccount,
                    isLoading: isLoading,
                    onPressed:
                        isSocialSigningIn ? null : () => unawaited(_register()),
                  ),
                ),
              ],
            ),
          ),
        ),
        below: [
          const SizedBox(height: AppSpacing.md),
          MotionReveal(
            order: 3,
            child: SignInPrompt(onTap: _goToLogin),
          ),
          const SizedBox(height: AppSpacing.xxs),
          MotionReveal(
            order: 3,
            child: TextButton(
              // Preview mode: Home becomes the root route so Back
              // doesn't return to the auth screens.
              onPressed: () => AppRouter.openAfterAuth(context),
              child: Text(
                l10n.authContinueWithoutAccount,
                style: TextStyle(
                  fontSize: 12.5,
                  color: context.sirati.textHint,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RegisterProgressRail extends StatelessWidget {
  const _RegisterProgressRail({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final reduce = MotionSettings.reduce(context);
    final clamped = progress.clamp(0.0, 1.0);
    return ExcludeSemantics(
      child: Container(
        key: RegisterScreen.progressRailKey,
        height: 3,
        decoration: BoxDecoration(
          color: c.separator,
          borderRadius: BorderRadius.circular(999),
        ),
        clipBehavior: Clip.antiAlias,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: clamped),
            duration: reduce ? Duration.zero : MotionDurations.slow,
            curve: MotionCurves.expoOut,
            builder: (context, value, _) => FractionallySizedBox(
              widthFactor: value,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.primary,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RegisterBannerShake extends StatelessWidget {
  const _RegisterBannerShake({
    super.key,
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
      key: ValueKey('register-banner-shake-$trigger'),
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
