import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/core/utils/latin_digits.dart';
import 'package:sirati/features/settings/application/settings_controllers.dart';
import 'package:sirati/features/settings/domain/profile_update.dart';
import 'package:sirati/features/settings/presentation/avatar_crop_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/auth_session.dart';
import 'package:sirati/shared/models/city.dart';
import 'package:sirati/shared/models/job_title.dart';
import 'package:sirati/shared/services/auth_api_service_provider.dart';
import 'package:sirati/shared/services/cities_provider.dart';
import 'package:sirati/shared/services/job_titles_provider.dart';
import 'package:sirati/shared/services/session_cache.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/app_list_section.dart';
import 'package:sirati/shared/widgets/app_list_tile.dart';
import 'package:sirati/shared/widgets/app_snack_bar.dart';
import 'package:sirati/shared/widgets/city_picker_field.dart';
import 'package:sirati/shared/widgets/components/app_sheet.dart';
import 'package:sirati/shared/widgets/components/glass_app_bar.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/empty_state.dart';
import 'package:sirati/shared/widgets/form_fields.dart';
import 'package:sirati/shared/widgets/form_reveal.dart';
import 'package:sirati/shared/widgets/job_title_picker_field.dart';
import 'package:sirati/shared/widgets/loading/app_skeleton.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/profile_photo.dart';
import 'package:sirati/shared/widgets/submit_button.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  static const completionRingKey = ValueKey('profile-completion-ring');

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _otherCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  bool _submitted = false;

  /// Once the user edits a field, late server data must not overwrite it.
  bool _nameEdited = false;
  bool _jobTitleEdited = false;
  bool _locationEdited = false;
  int? _selectedId;
  String? _selectedCityCode;

  @override
  void initState() {
    super.initState();
    _prefill(SessionCache.instance.user.value);
    ref.listenManual<AsyncValue<AuthUser?>>(
      settingsUserProvider,
      (_, next) {
        final user = next.value;
        if (user != null) setState(() => _prefill(user));
      },
    );
    ref.listenManual<AsyncValue<List<City>>>(
      citiesProvider,
      (_, next) {
        if (!_locationEdited && next.hasValue) {
          final user = ref.read(settingsUserProvider).value ??
              SessionCache.instance.user.value;
          if (user != null) setState(() => _prefill(user));
        }
      },
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _otherCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _locationCtrl.dispose();
    super.dispose();
  }

  void _prefill(AuthUser? user) {
    if (user == null) return;
    _emailCtrl.text = user.email;
    _phoneCtrl.text = user.phone ?? '';
    if (!_nameEdited) _nameCtrl.text = user.name;
    if (!_locationEdited) {
      final explicitCode = user.cityCode?.trim();
      if (explicitCode != null && explicitCode.isNotEmpty) {
        // Always keep the server's city_code verbatim even if the catalogue
        // hasn't finished loading or contains a newly added city.
        _selectedCityCode = explicitCode;
      } else {
        final cities = ref.read(citiesProvider).value ?? City.bundledSaudiCities;
        final matchedCity = City.findByCodeOrText(
          cities,
          location: user.location,
        );
        if (matchedCity != null) {
          _selectedCityCode = matchedCity.code;
        } else if ((user.location?.trim().isNotEmpty ?? false)) {
          _selectedCityCode = 'other';
        } else {
          _selectedCityCode = null;
        }
      }
      _locationCtrl.text = user.location ?? '';
    }
    if (!_jobTitleEdited) {
      _selectedId = user.jobTitleId;
      _otherCtrl.text = user.jobTitleOther ?? '';
    }
  }

  static const photoKey = ValueKey('profile-photo-button');

  bool _photoBusy = false;

  /// Gallery, camera or remove; then crop and upload (Salem review, issue 5).
  Future<void> _changePhoto({required bool hasPhoto}) async {
    if (_photoBusy) return;
    final l10n = AppLocalizations.of(context);
    final choice = await showGlassBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.md),
          child: AppListSection(
            children: [
              AppListTile(
                key: const ValueKey('profile-photo-gallery'),
                leadingIcon: Icons.photo_library_outlined,
                title: l10n.settingsPhotoGallery,
                showChevron: false,
                onTap: () => Navigator.of(context).pop('gallery'),
              ),
              AppListTile(
                key: const ValueKey('profile-photo-camera'),
                leadingIcon: Icons.photo_camera_outlined,
                title: l10n.settingsPhotoCamera,
                showChevron: false,
                onTap: () => Navigator.of(context).pop('camera'),
              ),
              if (hasPhoto)
                AppListTile(
                  key: const ValueKey('profile-photo-remove'),
                  leadingIcon: Icons.delete_outline_rounded,
                  leadingBackground: context.sirati.errorLight,
                  leadingIconColor: context.sirati.onErrorContainer,
                  title: l10n.settingsPhotoRemove,
                  titleColor: context.sirati.onErrorContainer,
                  showChevron: false,
                  onTap: () => Navigator.of(context).pop('remove'),
                ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;

    final auth = ref.read(authApiServiceProvider);
    try {
      if (choice == 'remove') {
        setState(() => _photoBusy = true);
        await auth.deleteAvatar();
      } else {
        final bytes = await ref.read(profilePhotoPickerProvider)(
          choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
        );
        if (bytes == null || !mounted) return;
        final cropped = await Navigator.of(context).push<Uint8List>(
          MaterialPageRoute(
            builder: (_) => AvatarCropScreen(bytes: bytes),
          ),
        );
        if (cropped == null || !mounted) return;
        setState(() => _photoBusy = true);
        await auth.uploadAvatar(cropped);
      }
      ref.invalidate(settingsUserProvider);
      if (mounted) {
        AppSnackBar.success(
          context,
          choice == 'remove'
              ? l10n.settingsPhotoRemoved
              : l10n.settingsPhotoUpdated,
        );
      }
    } on ApiException catch (error) {
      if (mounted) AppSnackBar.fromException(context, error);
    } catch (_) {
      if (mounted) {
        AppSnackBar.error(
          context,
          l10n.settingsPhotoUpdateFailed,
        );
      }
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  double _completionProgress({
    required AuthUser? user,
    required AuthUser? cached,
    required bool isOther,
  }) {
    final hasName = _nameCtrl.text.trim().isNotEmpty;
    final hasPhone = _phoneCtrl.text.trim().isNotEmpty ||
        (cached?.phone ?? user?.phone ?? '').trim().isNotEmpty;
    final hasLocation = _selectedCityCode == 'other'
        ? _locationCtrl.text.trim().isNotEmpty
        : (_selectedCityCode != null || _locationCtrl.text.trim().isNotEmpty);
    final hasJobTitle = isOther
        ? _otherCtrl.text.trim().isNotEmpty
        : (_selectedId != null || _otherCtrl.text.trim().isNotEmpty);
    final url = cached?.avatarUrl ?? user?.avatarUrl;
    final hasAvatar = url != null && url.trim().isNotEmpty;

    var filled = 0;
    if (hasName) filled++;
    if (hasPhone) filled++;
    if (hasLocation) filled++;
    if (hasJobTitle) filled++;
    if (hasAvatar) filled++;
    return filled / 5.0;
  }

  Widget _photo(AuthUser? user, {required bool isOther}) {
    final c = context.sirati;
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        _nameCtrl,
        _otherCtrl,
        _phoneCtrl,
        _locationCtrl,
        SessionCache.instance.user,
      ]),
      builder: (context, _) {
        final cached = SessionCache.instance.user.value;
        final url = cached?.avatarUrl ?? user?.avatarUrl;
        final hasPhoto = url != null && url.isNotEmpty;
        final progress = _completionProgress(
          user: user,
          cached: cached,
          isOther: isOther,
        );
        return Column(
          children: [
            _ProfileCompletionRing(
              key: ProfileScreen.completionRingKey,
              progress: progress,
              child: PressScale(
                enabled: !_photoBusy,
                child: Semantics(
                  button: true,
                  label: l10n.settingsPhotoChange,
                  child: InkResponse(
                    key: photoKey,
                    onTap: () => unawaited(_changePhoto(hasPhoto: hasPhoto)),
                    radius: 56,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ProfilePhoto(
                          url: url,
                          name: _nameCtrl.text,
                          size: 96,
                          premium:
                              (cached ?? user)?.subscriptionStatus.isPremium ??
                                  false,
                        ),
                        if (_photoBusy)
                          const Positioned.fill(
                            child: Center(child: CircularProgressIndicator()),
                          ),
                        PositionedDirectional(
                          bottom: 0,
                          end: 0,
                          child: GlassSurface(
                            borderRadius: BorderRadius.circular(999),
                            elevated: false,
                            child: Padding(
                              padding: const EdgeInsets.all(7),
                              child: Icon(
                                Icons.photo_camera_rounded,
                                size: 16,
                                color: c.primaryInk,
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
            const SizedBox(height: 6),
            Text(
              l10n.settingsPhotoHint,
              textAlign: TextAlign.center,
              style: AppTextStyles.bodySm(c).copyWith(color: c.textSecondary),
            ),
          ],
        );
      },
    );
  }

  JobTitle? _selected(List<JobTitle> titles) {
    for (final t in titles) {
      if (t.id == _selectedId) return t;
    }
    return null;
  }

  City? _selectedCity(List<City> cities, AuthUser? user) {
    final code = _selectedCityCode;
    if (code == null) return null;
    for (final c in cities) {
      if (c.code == code) return c;
    }
    if (user?.city?.code == code) return user!.city;
    final label = _locationCtrl.text.trim();
    if (label.isNotEmpty) {
      return City(
        code: code,
        nameAr: label,
        nameEn: label,
        region: 'central',
      );
    }
    return null;
  }

  Future<void> _save(
    List<JobTitle> titles,
    List<City> cities,
    AuthUser? user,
  ) async {
    if (ref.read(profileSaveProvider)) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _submitted = true);
    if (!validateAndReveal(_formKey)) {
      unawaited(HapticFeedback.selectionClick());
      return;
    }

    final selected = _selected(titles);
    final isOther = selected?.isOther ?? false;
    final JobTitleChange jobTitle = !_jobTitleEdited
        ? const JobTitleUnchanged()
        : selected == null
            ? const JobTitleCleared()
            : JobTitleSelected(
                selected.id,
                otherText: isOther ? _otherCtrl.text : null,
              );

    final selectedCity = _selectedCity(cities, user);
    final bool clearCity = _locationEdited && _selectedCityCode == null;
    final String? cityCodeToSend =
        !_locationEdited || clearCity ? null : _selectedCityCode;
    final String? locationToSend = !_locationEdited
        ? null
        : clearCity
            ? ''
            : _selectedCityCode == 'other'
                ? _locationCtrl.text
                : (selectedCity?.nameAr ?? _locationCtrl.text);

    final outcome =
        await ref.read(profileSaveProvider.notifier).save(ProfileUpdate(
              name: _nameCtrl.text,
              jobTitle: jobTitle,
              location: locationToSend,
              cityCode: cityCodeToSend,
              clearCity: clearCity,
            ));
    if (!mounted) return;
    switch (outcome) {
      case ProfileSaved():
        unawaited(HapticFeedback.lightImpact());
        AppSnackBar.success(
          context,
          l10n.settingsProfileUpdated,
        );
        Navigator.of(context).pop();
      case ProfileRejected(:final error):
        AppSnackBar.fromException(context, error);
      case ProfileSaveFailed():
        AppSnackBar.error(
          context,
          l10n.settingsProfileUpdateFailed,
        );
      case ProfileSaveIgnored():
        break;
    }
  }

  String? _errorText(
    ProfileFieldError? error, {
    required String requiredText,
    required int max,
  }) =>
      switch (error) {
        null => null,
        ProfileFieldError.required => requiredText,
        ProfileFieldError.tooLong =>
          AppLocalizations.of(context).authFieldTooLong(max),
      };

  @override
  Widget build(BuildContext context) {
    final en = AppLocale.isEnglish(context);
    final l10n = AppLocalizations.of(context);
    final userAsync = ref.watch(settingsUserProvider);
    final titlesAsync = ref.watch(jobTitlesProvider);
    final citiesAsync = ref.watch(citiesProvider);
    final cities = citiesAsync.value ?? City.bundledSaudiCities;
    final saving = ref.watch(profileSaveProvider);
    final cached = SessionCache.instance.user.value;
    final topInset = MediaQuery.paddingOf(context).top + kToolbarHeight;

    Widget body;
    if (userAsync.isLoading && !userAsync.hasValue && cached == null) {
      body = Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          topInset + AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: const AppSkeletonScope(
          child: Column(
            children: [
              AppSkeleton(height: 54, radius: 14),
              SizedBox(height: AppSpacing.md),
              AppSkeleton(height: 54, radius: 14),
            ],
          ),
        ),
      );
    } else if (userAsync.hasError && !userAsync.hasValue && cached == null) {
      final error = userAsync.error;
      body = Padding(
        padding: EdgeInsets.only(top: topInset),
        child: AppErrorState(
          english: en,
          message: error is ApiException
              ? error.displayMessage
              : l10n.settingsProfileLoadFailed,
          onRetry: () => ref.invalidate(settingsUserProvider),
          exception: error is ApiException ? error : null,
        ),
      );
    } else {
      final user = userAsync.value ?? cached;
      final titles = titlesAsync.value ?? const <JobTitle>[];
      final selected = _selected(titles);
      final selectedCity = _selectedCity(cities, user);
      final isOther = selected?.isOther ?? false;
      final isCityOther = selectedCity?.isOther ?? (_selectedCityCode == 'other');
      final autovalidate = _submitted
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled;
      final labelStyle = AppTextStyles.titleSm(context.sirati)
          .copyWith(color: context.sirati.textPrimary);
      Widget label(String text) => Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(text, textAlign: TextAlign.start, style: labelStyle),
          );
      // Rows above (the "Other" job title field) appear once titles load, so
      // every field is keyed and controller-backed: an index-matched field
      // must never keep a neighbour's text.
      Widget readOnlyField(
        String id,
        TextEditingController controller,
        IconData icon, {
        bool ltr = false,
      }) =>
          AppTextFormField(
            key: ValueKey('profile-$id'),
            controller: controller,
            enabled: false,
            readOnly: true,
            textDirection: ltr ? TextDirection.ltr : null,
            textAlign: TextAlign.start,
            prefixIcon: Icon(icon),
          );

      body = Form(
        key: _formKey,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(
              AppSpacing.lg, topInset + AppSpacing.md, AppSpacing.lg, AppSpacing.xxl),
          children: [
            _photo(user, isOther: isOther),
            const SizedBox(height: AppSpacing.lg),
            label(l10n.settingsProfileFullNameLabel),
            AppTextFormField(
              controller: _nameCtrl,
              showSuccessWhenValid: true,
              successMessage: l10n.authLooksGood,
              autovalidateMode: autovalidate,
              autofillHints: const [AutofillHints.name],
              textAlign: TextAlign.start,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              onChanged: (_) => _nameEdited = true,
              onFieldSubmitted: (_) => unawaited(_save(titles, cities, user)),
              prefixIcon: const Icon(Icons.person_outline_rounded),
              hintText: l10n.settingsProfileNameHint,
              validator: (v) => _errorText(
                ProfileRules.name(v),
                requiredText: l10n.settingsProfileNameRequired,
                max: ProfileRules.nameMax,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            label(l10n.settingsProfileJobTitleLabel),
            JobTitlePickerField(
              titles: titles,
              value: selected,
              english: en,
              loading: titlesAsync.isLoading && !titlesAsync.hasValue,
              submitted: _submitted,
              onChanged: (title) => setState(() {
                _jobTitleEdited = true;
                _selectedId = title?.id;
                if (title?.isOther != true) _otherCtrl.clear();
              }),
              onManualEntry: (text) => setState(() => _otherCtrl.text = text),
            ),
            if (titlesAsync.hasError && !titlesAsync.hasValue) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.settingsProfileJobTitlesLoadFailed,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: context.sirati.error,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => ref.invalidate(jobTitlesProvider),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      foregroundColor: context.sirati.primaryInk,
                    ),
                    child: Text(l10n.retry),
                  ),
                ],
              ),
            ],
            MotionExpandSlot(
              child: isOther
                  ? Column(
                      key: const ValueKey('profile-job-title-other'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: AppSpacing.md),
                        label(l10n.authJobTitleOtherLabel),
                        AppTextFormField(
                          controller: _otherCtrl,
                          showSuccessWhenValid: true,
                          successMessage: l10n.authLooksGood,
                          autovalidateMode: autovalidate,
                          textAlign: TextAlign.start,
                          maxLength: ProfileRules.jobTitleOtherMax,
                          onChanged: (_) => _jobTitleEdited = true,
                          hintText: l10n.authJobTitleOtherHint,
                          prefixIcon: const Icon(Icons.edit_outlined),
                          validator: (v) => _errorText(
                            ProfileRules.jobTitleOther(v, isOther: isOther),
                            requiredText: l10n.authJobTitleOtherRequired,
                            max: ProfileRules.jobTitleOtherMax,
                          ),
                        ),
                      ],
                    )
                  : const SizedBox.shrink(
                      key: ValueKey('profile-job-title-other-empty'),
                    ),
            ),
            const SizedBox(height: AppSpacing.md),
            label(l10n.emailLabel),
            readOnlyField(
              'email',
              _emailCtrl,
              Icons.mail_outline_rounded,
              ltr: true,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              l10n.settingsProfileEmailReadOnly,
              textAlign: TextAlign.start,
              style: AppTextStyles.bodySm(context.sirati)
                  .copyWith(color: context.sirati.textHint),
            ),
            if ((user?.phone ?? '').isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              label(l10n.settingsProfilePhoneLabel),
              readOnlyField('phone', _phoneCtrl, Icons.phone_iphone_outlined,
                  ltr: true),
            ],
            const SizedBox(height: AppSpacing.md),
            label(l10n.authLocationLabel),
            CityPickerField(
              key: const ValueKey('profile-location'),
              cities: cities,
              value: selectedCity,
              english: en,
              allowClear: true,
              loading: false,
              onChanged: (city) {
                final wasOther = isCityOther;
                setState(() {
                  _locationEdited = true;
                  _selectedCityCode = city?.code;
                  if (city == null) {
                    _locationCtrl.clear();
                  } else if (!city.isOther) {
                    _locationCtrl.text = city.nameAr;
                  } else if (!wasOther) {
                    _locationCtrl.clear();
                  }
                });
              },
              onManualEntry: (text) => setState(() {
                _locationEdited = true;
                _selectedCityCode = 'other';
                _locationCtrl.text = text;
              }),
            ),
            MotionExpandSlot(
              child: isCityOther
                  ? Column(
                      key: const ValueKey('profile-location-other'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: AppSpacing.md),
                        AppTextFormField(
                          controller: _locationCtrl,
                          autovalidateMode: autovalidate,
                          textAlign: TextAlign.start,
                          textInputAction: TextInputAction.done,
                          maxLength: ProfileRules.locationMax,
                          onChanged: (_) => setState(() => _locationEdited = true),
                          onFieldSubmitted: (_) =>
                              unawaited(_save(titles, cities, user)),
                          prefixIcon: const Icon(Icons.edit_outlined),
                          hintText: l10n.sharedCityOtherHint,
                          validator: (v) => _errorText(
                            ProfileRules.location(v, isOther: true),
                            requiredText: l10n.authLocationRequired,
                            max: ProfileRules.locationMax,
                          ),
                        ),
                      ],
                    )
                  : const SizedBox.shrink(
                      key: ValueKey('profile-location-other-empty'),
                    ),
            ),
            const SizedBox(height: AppSpacing.xl),
            SubmitButton(
              label: l10n.settingsProfileSaveChanges,
              loadingLabel: l10n.authSaving,
              isLoading: saving,
              icon: Icons.check_rounded,
              onPressed: () => unawaited(_save(titles, cities, user)),
            ),
          ],
        ),
      );
    }

    // Grouped grey page, like Settings: the white fields read as the
    // inset cards of the design.
    return GroupedSurface(
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: GlassAppBar(
          title: Text(l10n.settingsProfileTitle),
        ),
        body: body,
      ),
    );
  }
}

/// Live animated progress ring framing the profile photo with a Latin-digits
/// percentage pill underneath. Snaps immediately under [MotionSettings.reduce].
class _ProfileCompletionRing extends StatelessWidget {
  const _ProfileCompletionRing({
    super.key,
    required this.progress,
    required this.child,
  });

  final double progress;
  final Widget child;

  static const _ringSize = 114.0;
  static const _strokeWidth = 4.5;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final reduce = MotionSettings.reduce(context);
    final clamped = progress.clamp(0.0, 1.0);
    final isComplete = clamped >= 1.0;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: clamped),
      duration: reduce ? Duration.zero : MotionDurations.scoreBar,
      curve: MotionCurves.expoOut,
      builder: (context, value, avatarChild) {
        final percent = (value * 100).round().clamp(0, 100);
        final pillFill = isComplete ? c.successLight : c.primaryLight;
        final pillInk = isComplete ? c.onSuccessContainer : c.primaryInk;

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: _ringSize,
              child: CustomPaint(
                painter: _CompletionRingPainter(
                  progress: value,
                  trackColor: c.borderStrong,
                  progressColor: isComplete ? c.success : c.primary,
                  strokeWidth: _strokeWidth,
                ),
                child: Center(child: avatarChild),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            DecoratedBox(
              decoration: BoxDecoration(
                color: pillFill,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xxs,
                ),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    '${latinDigits('$percent')}%',
                    style: AppTypography.of(
                      context,
                      AppTypography.labelMd,
                      color: pillInk,
                    ).copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
      child: child,
    );
  }
}

class _CompletionRingPainter extends CustomPainter {
  const _CompletionRingPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color trackColor;
  final Color progressColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    final sweep = 2 * math.pi * progress.clamp(0.0, 1.0);
    if (sweep <= 0.001) return;

    final progressPaint = Paint()
      ..color = progressColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, -math.pi / 2, sweep, false, progressPaint);
  }

  @override
  bool shouldRepaint(_CompletionRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.progressColor != progressColor ||
      oldDelegate.strokeWidth != strokeWidth;
}
