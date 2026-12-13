import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sirati/core/network/analytics_service.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/routing/fade_through_page_route.dart';
import 'package:sirati/core/utils/ai_error_message.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/cv_builder/application/cv_draft_store.dart';
import 'package:sirati/features/cv_builder/application/cv_enhancement_controller.dart';
import 'package:sirati/features/cv_builder/application/cv_generation_controller.dart';
import 'package:sirati/features/cv_builder/domain/cv_entries.dart';
import 'package:sirati/features/cv_builder/domain/cv_form_data.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/cv_form_controllers.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/draft_restore_banner.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/exit_dialogs.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/steps/education_step.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/steps/experience_step.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/steps/personal_step.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/steps/skills_step.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/wizard_footer.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/wizard_header.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/wizard_widgets.dart';
import 'package:sirati/features/cv_builder/presentation/generated_cv_screen.dart';
import 'package:sirati/features/cv_builder/presentation/widgets/achievement_builder_sheet.dart';
import 'package:sirati/features/cv_builder/presentation/widgets/skill_chips_selector.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/city.dart';
import 'package:sirati/shared/models/cv_target_job.dart';
import 'package:sirati/shared/models/generated_cv.dart';
import 'package:sirati/shared/models/job_title.dart';
import 'package:sirati/shared/premium/premium_feature.dart';
import 'package:sirati/shared/premium/premium_ui.dart';
import 'package:sirati/shared/services/cities_provider.dart';
import 'package:sirati/shared/services/in_app_review_service.dart';
import 'package:sirati/shared/services/mobile_content_service_provider.dart';
import 'package:sirati/shared/services/notification_engagement_service.dart';
import 'package:sirati/shared/services/session_cache.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/ai_cv_field.dart';
import 'package:sirati/shared/widgets/app_snack_bar.dart';
import 'package:sirati/shared/widgets/components/app_dialog.dart';
import 'package:sirati/shared/widgets/components/glass_app_bar.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/form_reveal.dart';
import 'package:sirati/shared/widgets/language_toggle.dart';
import 'package:sirati/shared/widgets/loading/ai_progress_overlay.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/success_beat.dart';
import 'package:sirati/shared/widgets/word_write_in.dart';

/// Four-step CV wizard. Creates a CV, or edits [initialCv] when given.
///
/// This widget owns form/UI state (text controllers, step, validation,
/// dirty tracking, local draft). Network work lives in Riverpod controllers:
/// [CvGenerationController], [CvFieldEnhancer], [JobDescriptionEnhancer].
class CvGeneratorScreen extends ConsumerStatefulWidget {
  const CvGeneratorScreen({super.key, this.initialCv, this.targetJob});

  final GeneratedCv? initialCv;

  /// Job to tailor a new CV for (from a job post). Ignored when editing.
  final CvTargetJob? targetJob;

  /// Key of the floating frosted-glass auto-save confirmation pill.
  static const autoSavePillKey = ValueKey('cv-autosave-pill');

  /// How long the auto-save pill remains visible before fading out quietly.
  static const autoSavePillDuration = Duration(milliseconds: 1800);

  @override
  ConsumerState<CvGeneratorScreen> createState() => _CvGeneratorScreenState();
}

class _CvGeneratorScreenState extends ConsumerState<CvGeneratorScreen>
    with WidgetsBindingObserver {
  static const _stepCount = 4;

  final _fields = CvFormControllers();
  final _skillChipsKey = GlobalKey<SkillChipsSelectorState>();
  final _stepFormKeys =
      List.generate(_stepCount, (_) => GlobalKey<FormState>());

  /// Whether the user tried to leave each step (drives live validation).
  final _stepSubmitted = List<bool>.filled(_stepCount, false);
  final _stepShowBanner = List<bool>.filled(_stepCount, false);

  /// Review panel data from the last successful enhancement, per field.
  final Map<String, Map<String, dynamic>> _fieldResults = {};

  /// Pending AI suggestions held for explicit review instead of overwriting
  /// structured experience cards or unverified claims in-place.
  final Map<String, String> _pendingAiPreviews = {};
  final Map<String, Map<String, dynamic>> _pendingAiDetails = {};

  /// Pre-rewrite text snapshots enabling persistent Undo per field.
  final Map<String, String> _undoFieldSnapshots = {};

  /// AI text being written into a field, word by word, per field.
  final Map<String, WordWriteIn> _writeIns = {};

  /// UI-only completion pulse counters per field after AI enhancement.
  final Map<String, int> _enhanceBeats = {};

  // Captured in initState: ref cannot be used from dispose().
  late final CvDraftStore _draftStore;

  int _step = 0;

  /// +1 when advancing, -1 when going back (drives the slide direction).
  int _stepDirection = 1;
  String _language = 'ar';
  bool _isFreshGraduate = false;
  bool _isAppPaused = false;
  List<JobTitle> _jobTitles = const [];
  City? _selectedCity;

  /// True after any user edit since the last save/generate/restore.
  bool _isDirty = false;

  /// Suppresses dirty tracking while the form is filled programmatically.
  bool _suppressDirtyTracking = false;
  Timer? _autosaveTimer;
  Timer? _autoSavePillTimer;
  bool _showAutoSaveIndicator = false;

  /// Create-mode draft offered by the restore banner, if any.
  SavedCvDraft? _pendingDraft;

  /// Snapshot of initial form values when editing a saved CV (`H3` diffing).
  CvFormData? _initialEditData;

  /// Latest server-persisted CV during edit mode when a save completed on the
  /// server (e.g. `aiFailed` or `timedOut`) before the user backed out.
  GeneratedCv? _savedEditCv;

  bool get _isEditMode => widget.initialCv != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _draftStore = ref.read(cvDraftStoreProvider);

    final cv = widget.initialCv;
    if (cv != null) {
      final data = CvFormData.fromGeneratedCv(cv);
      _initialEditData = data;
      _fillSilently(data);
      _language = data.language;
      _isFreshGraduate = data.isFreshGraduate;
      _selectedCity = _resolveCity(
        City.bundledSaudiCities,
        rawLocation: data.location,
      );
    } else {
      if (widget.targetJob case final job?) {
        // Prefill only: a pre-filled form is not a user edit, so it must not
        // mark the draft dirty on its own.
        _suppressDirtyTracking = true;
        _fields.jobTitle.text = job.title;
        _fields.jobDescription.text = job.description;
        final inferredEn = BidiText.looksLatin(job.title) ||
            BidiText.looksLatin(job.description);
        _language = inferredEn ? 'en' : 'ar';
        _suppressDirtyTracking = false;
      }
      _prefillRegisteredCity(City.bundledSaudiCities);
    }

    _lastTexts = [for (final c in _fields.all) c.text];
    _fields.addListener(_onAnyFieldChanged);

    unawaited(
      AnalyticsService.logWizardStarted(mode: _isEditMode ? 'edit' : 'create'),
    );
    // Drafts are create-mode only; never offer one while editing a saved CV.
    if (!_isEditMode) unawaited(_loadDraftOffer());
    unawaited(_loadJobTitles());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isAppPaused = state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stepTimer?.cancel();
    for (final writer in _writeIns.values) {
      writer.cancel();
    }
    _autosaveTimer?.cancel();
    _autoSavePillTimer?.cancel();
    // Flush a pending create-mode draft so pop / background kill keeps data.
    // Never overwrite a preserved restore banner that the user has not answered.
    if (!_isEditMode && _isDirty && _pendingDraft == null) {
      unawaited(
        _draftStore.save(
          _fields.read(
            language: _language,
            isFreshGraduate: _isFreshGraduate,
          ),
          step: _step,
        ),
      );
    }
    _fields.removeListener(_onAnyFieldChanged);
    _fields.dispose();
    super.dispose();
  }

  // ── Form state ────────────────────────────────────────────────────────────

  void _fillSilently(CvFormData data) {
    _suppressDirtyTracking = true;
    _fields.fill(data);
    _isFreshGraduate = data.isFreshGraduate;
    _suppressDirtyTracking = false;
  }

  void _setTextSilently(TextEditingController controller, String text) {
    _suppressDirtyTracking = true;
    controller.text = text;
    controller.selection = TextSelection.collapsed(offset: text.length);
    _suppressDirtyTracking = false;
  }

  /// Field texts at the last notification; controllers also notify on
  /// caret/selection moves (e.g. just focusing a field), which are not edits.
  List<String> _lastTexts = const [];

  void _onAnyFieldChanged() {
    final texts = [for (final c in _fields.all) c.text];
    final changed = !listEquals(texts, _lastTexts);
    _lastTexts = texts;
    if (changed && !_suppressDirtyTracking) _markDirty();
  }

  void _markDirty() {
    if (_suppressDirtyTracking) return;
    if (!_isDirty) {
      setState(() => _isDirty = true);
    }
    // Never overwrite a previously saved draft while the restore banner is still
    // waiting for an explicit Restore / Start Fresh decision.
    if (!_isEditMode && _pendingDraft == null) _scheduleAutosave();
  }

  void _scheduleAutosave() {
    _autosaveTimer?.cancel();
    _autosaveTimer = Timer(const Duration(seconds: 2), () {
      unawaited(_saveDraft());
    });
  }

  Future<void> _saveDraft({bool showIndicator = true}) async {
    if (_isEditMode || _pendingDraft != null) return;
    await _draftStore.save(
      _fields.read(language: _language, isFreshGraduate: _isFreshGraduate),
      step: _step,
    );
    if (showIndicator && mounted) {
      _showAutoSavePill();
    }
  }

  void _showAutoSavePill() {
    _autoSavePillTimer?.cancel();
    if (!_showAutoSaveIndicator) {
      setState(() => _showAutoSaveIndicator = true);
    }
    _autoSavePillTimer = Timer(CvGeneratorScreen.autoSavePillDuration, () {
      if (mounted) {
        setState(() => _showAutoSaveIndicator = false);
      }
    });
  }

  void _setLanguage(String code) {
    if (_language == code) return;
    setState(() => _language = code);
    final city = _selectedCity;
    if (city != null && !city.isOther) {
      _fields.location.text = city.label(english: code == 'en');
    }
    _markDirty();
  }

  City _otherCity(List<City> cities) {
    for (final c in cities) {
      if (c.isOther) return c;
    }
    return City.bundledSaudiCities.last;
  }

  City? _resolveCity(
    List<City> cities, {
    String? cityCode,
    String? rawLocation,
    City? fallbackCity,
  }) {
    final matched = City.findByCodeOrText(
      cities,
      cityCode: cityCode,
      location: rawLocation,
    );
    if (matched != null) return matched;
    if (fallbackCity != null && fallbackCity.code.isNotEmpty) {
      return fallbackCity;
    }
    final trimmed = rawLocation?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      return _otherCity(cities);
    }
    return null;
  }

  void _prefillRegisteredCity(List<City> cities) {
    final user = SessionCache.instance.user.value;
    if (user == null) return;
    final resolved = _resolveCity(
      cities,
      cityCode: user.cityCode,
      rawLocation: user.location,
      fallbackCity: user.city,
    );
    if (resolved == null) return;
    _selectedCity = resolved;
    final text = resolved.isOther
        ? (user.location?.trim() ?? '')
        : resolved.label(english: _language == 'en');
    if (text.isNotEmpty) {
      _setTextSilently(_fields.location, text);
    }
  }

  void _onCityChanged(City? city) {
    final wasOther = _selectedCity?.isOther == true;
    setState(() {
      _selectedCity = city;
      if (city == null) {
        _fields.location.clear();
      } else if (!city.isOther) {
        _fields.location.text = city.label(english: _language == 'en');
      } else if (!wasOther) {
        _fields.location.clear();
      }
    });
    _markDirty();
  }

  void _onCityManualEntry(String query) {
    _fields.location.text = query.trim();
    _markDirty();
  }

  Future<void> _loadJobTitles() async {
    try {
      final titles = await ref.read(mobileContentServiceProvider).jobTitles();
      if (mounted) setState(() => _jobTitles = titles);
    } catch (_) {
      // Chip suggestions are optional; the free-text field still works.
    }
  }

  // ── Drafts ────────────────────────────────────────────────────────────────

  Future<void> _loadDraftOffer() async {
    final draft = await _draftStore.read(stepCount: _stepCount);
    if (!mounted || _isEditMode || draft == null) return;
    setState(() => _pendingDraft = draft);
  }

  void _restoreDraft() {
    final draft = _pendingDraft;
    if (draft == null) return;
    unawaited(AnalyticsService.logDraftRestored());
    _fillSilently(draft.data);
    var restoredLanguage = draft.data.language;
    // Preserve incoming targetJob tailoring context when launched from Job Match.
    if (widget.targetJob case final job?) {
      _suppressDirtyTracking = true;
      _fields.jobTitle.text = job.title;
      _fields.jobDescription.text = job.description;
      if (BidiText.looksLatin(job.title) ||
          BidiText.looksLatin(job.description)) {
        restoredLanguage = 'en';
      }
      _suppressDirtyTracking = false;
    }
    final cities = ref.read(citiesProvider).value ?? City.bundledSaudiCities;
    setState(() {
      _language = restoredLanguage;
      _isFreshGraduate = draft.data.isFreshGraduate;
      _selectedCity = _resolveCity(cities, rawLocation: draft.data.location);
      _stepDirection = 1;
      _step = draft.step;
      _isDirty = false;
      _pendingDraft = null;
    });
  }

  Future<void> _startFresh() async {
    await _draftStore.clear();
    if (mounted) setState(() => _pendingDraft = null);
  }

  // ── Navigation ────────────────────────────────────────────────────────────

  /// Waits for the keyboard to close before a step changes.
  Timer? _stepTimer;

  /// How long the keyboard gets to close before the step slides.
  static const keyboardCloseWait = Duration(milliseconds: 160);

  void _goToStep(int target) {
    if (target == _step || target < 0 || target >= _stepCount) return;
    if (_step == 1) _skillChipsKey.currentState?.flushPending();
    // One movement at a time: if the keyboard is open, close it first and
    // let it go down, then slide the step (no three things moving at once).
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    FocusManager.instance.primaryFocus?.unfocus();
    _stepTimer?.cancel();
    if (keyboardOpen && !MotionSettings.reduce(context)) {
      _stepTimer = Timer(keyboardCloseWait, () {
        if (mounted) _showStep(target);
      });
    } else {
      _showStep(target);
    }
  }

  void _showStep(int target) {
    if (target == _step) return;
    setState(() {
      _stepDirection = target < _step ? -1 : 1;
      _step = target;
    });
    // Persist the step position immediately (create mode only).
    unawaited(_saveDraft());
  }

  bool _validateCurrentStep() {
    if (_step == 1) _skillChipsKey.currentState?.flushPending();
    setState(() {
      _stepSubmitted[_step] = true;
      _stepShowBanner[_step] = false;
    });
    // Takes the user to the first field to fix (scroll + focus).
    final ok = validateAndReveal(_stepFormKeys[_step]);
    if (!ok) {
      setState(() => _stepShowBanner[_step] = true);
      unawaited(HapticFeedback.selectionClick());
    }
    return ok;
  }

  /// Footer Next/Generate, and keyboard Done on a step's last field.
  void _onPrimaryAction() {
    if (!_validateCurrentStep()) return;
    unawaited(AnalyticsService.logWizardStepCompleted(step: _step));
    if (_step < _stepCount - 1) {
      if (!MotionSettings.reduce(context)) {
        unawaited(HapticFeedback.selectionClick());
      }
      _goToStep(_step + 1);
    } else {
      unawaited(_submit());
    }
  }

  Future<void> _handleExitAttempt() async {
    if (!_isDirty) {
      if (mounted) Navigator.of(context).pop<GeneratedCv>(_savedEditCv);
      return;
    }

    if (_isEditMode) {
      final discard = await confirmDiscardEdits(context);
      if (discard && mounted) {
        unawaited(
          AnalyticsService.logWizardAbandoned(step: _step, dirty: _isDirty),
        );
        Navigator.of(context).pop<GeneratedCv>(_savedEditCv);
      }
      return;
    }

    final action = await askSaveDraft(context);
    if (!mounted) return;
    switch (action) {
      case WizardExitAction.cancel:
        return;
      case WizardExitAction.discard:
        unawaited(
          AnalyticsService.logWizardAbandoned(step: _step, dirty: _isDirty),
        );
        _autosaveTimer?.cancel();
        // Discarded: dispose must not flush the form back as a draft.
        _isDirty = false;
        ref.read(cvGenerationControllerProvider.notifier).discardPending();
        await _draftStore.clear();
        if (mounted) Navigator.of(context).pop();
      case WizardExitAction.saveDraft:
        _autosaveTimer?.cancel();
        await _saveDraft(showIndicator: false);
        if (!mounted) return;
        _isDirty = false;
        unawaited(AnalyticsService.logDraftSaved());
        AppSnackBar.info(context, AppLocalizations.of(context).cvDraftSaved);
        Navigator.of(context).pop();
    }
  }

  void _openAchievementBuilder(bool english) {
    final parsed = parseExperience(_fields.experience.text)
        .where((e) => !e.isBlank)
        .toList();
    final entryLabels = [
      for (final e in parsed)
        [e.title.trim(), e.company.trim()]
            .where((s) => s.isNotEmpty)
            .join(' — '),
    ];
    final cvEnglish = _language == 'en';

    AchievementBuilderSheet.show(
      context: context,
      english: cvEnglish,
      entryLabels: entryLabels,
      initialEntryIndex: 0,
      onInsert: (bullet) {
        final updated = appendAchievement(_fields.experience.text, bullet);
        _applyAchievementUpdate(updated);
      },
      onInsertToEntry: (entryIndex, bullet) {
        final updated = insertAchievementIntoEntry(
          _fields.experience.text,
          entryIndex,
          bullet,
        );
        _applyAchievementUpdate(updated);
      },
    );
  }

  void _applyAchievementUpdate(String? updated) {
    if (updated == null) {
      if (mounted) {
        AppSnackBar.info(
          context,
          AppLocalizations.of(context).cvAchievementDuplicate,
        );
      }
      return;
    }
    _fields.experience.text = updated;
    _markDirty();
    if (mounted) {
      AppSnackBar.success(
        context,
        AppLocalizations.of(context).cvAchievementAdded,
      );
    }
  }

  // ── Generate / update ─────────────────────────────────────────────────────

  Future<bool> _confirmCancelGeneration(BuildContext ctx) {
    if (!ctx.mounted) return Future.value(true);
    final l10n = AppLocalizations.of(ctx);
    return showSiratiSheetDialog<bool>(
      context: ctx,
      title: l10n.cvCancelGenerationTitle,
      body: l10n.cvCancelGenerationBody,
      actions: [
        SiratiDialogAction(
          label: l10n.cvKeepWaiting,
          value: false,
          tone: SiratiDialogActionTone.neutral,
        ),
        SiratiDialogAction(
          label: l10n.cvCancelGenerationConfirm,
          value: true,
          tone: SiratiDialogActionTone.destructive,
        ),
      ],
    ).then((value) => value ?? false);
  }

  Future<void> _handleServerCancel(CvGenerationController generation) async {
    final result = await generation.cancelGeneration();
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    if (result.refunded) {
      refreshUsageIfFree(ref);
      AppSnackBar.info(context, l10n.cvGenerationCancelledRefunded);
    } else if (result.cancelledOnServer) {
      AppSnackBar.info(context, l10n.cvGenerationCancelled);
    } else {
      AppSnackBar.info(context, l10n.cvGenerationCancelledBackground);
    }
    if (_isEditMode && result.cv != null) {
      _savedEditCv = result.cv;
    }
  }

  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  /// Validates every step (0..3) against the form controllers so jumping
  /// freely in edit mode can never submit an invalid skipped step.
  int? _firstInvalidStep() {
    final name = _fields.name.text.trim();
    final email = _fields.email.text.trim();
    final phone = _fields.phone.text.trim();
    final jobTitle = _fields.jobTitle.text.trim();
    if (name.isEmpty ||
        name.length > CvFormData.maxName ||
        email.isEmpty ||
        email.length > 255 ||
        !_emailPattern.hasMatch(email) ||
        phone.isEmpty ||
        phone.length > CvFormData.maxPhone ||
        jobTitle.isEmpty ||
        jobTitle.length > CvFormData.maxJobTitle) {
      return 0;
    }

    if (_fields.skills.text.trim().isEmpty) {
      return 1;
    }

    final expEntries = parseExperience(_fields.experience.text)
        .where((e) => !e.isBlank)
        .toList();
    if (!_isFreshGraduate &&
        (expEntries.isEmpty ||
            _fields.experience.text.trim().length <
                CvFormData.minExperienceChars)) {
      return 2;
    }
    if (expEntries.any((e) => experienceProblems(e).isNotEmpty)) {
      return 2;
    }

    final eduEntries = parseEducation(_fields.education.text)
        .where((e) => !e.isBlank)
        .toList();
    if (eduEntries.isEmpty ||
        eduEntries.any((e) => educationProblems(e).isNotEmpty)) {
      return 3;
    }
    final certEntries = parseCertifications(_fields.certifications.text)
        .where((e) => !e.isBlank)
        .toList();
    if (certEntries.any((e) => certificationProblems(e).isNotEmpty)) {
      return 3;
    }

    return null;
  }

  Future<void> _submit() async {
    if (!mounted) return;
    _skillChipsKey.currentState?.flushPending();
    final invalidStep = _firstInvalidStep();
    if (invalidStep != null) {
      if (invalidStep == _step) {
        _validateCurrentStep();
      } else {
        setState(() {
          _stepDirection = invalidStep < _step ? -1 : 1;
          _step = invalidStep;
          _stepSubmitted[invalidStep] = true;
          _stepShowBanner[invalidStep] = true;
        });
        unawaited(HapticFeedback.selectionClick());
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) validateAndReveal(_stepFormKeys[invalidStep]);
        });
      }
      return;
    }
    final currentData = _fields.read(
      language: _language,
      isFreshGraduate: _isFreshGraduate,
    );
    if (_isEditMode &&
        _initialEditData != null &&
        currentData.samePayloadAs(_initialEditData!)) {
      AppSnackBar.info(context, AppLocalizations.of(context).cvEditUnchanged);
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop<GeneratedCv>(_savedEditCv ?? widget.initialCv);
      }
      return;
    }

    final english = AppLocale.isEnglish(context);
    final generation = ref.read(cvGenerationControllerProvider.notifier);
    final startedAt = DateTime.now();
    final identityOnly = _isEditMode &&
        _initialEditData != null &&
        currentData.isIdentityOnlyChangeFrom(_initialEditData!);

    final progress = identityOnly
        ? null
        : await AiProgressOverlay.show(
            context,
            kind: AiProgressKind.generation,
            english: english,
            confirmCancel: () => _confirmCancelGeneration(context),
            onCancelled: () {
              unawaited(_handleServerCancel(generation));
            },
          );
    if (!mounted) {
      await progress?.dismiss();
      return;
    }

    final outcome = await generation.submit(
      data: currentData,
      editingId: widget.initialCv?.id,
      isCancelled: () => progress?.isCancelled ?? !mounted,
      isPaused: () => _isAppPaused,
      onStatus: progress == null
          ? null
          : (status) =>
              progress.setPhase(AiProgressPhase.fromAiStatus(status)),
    );

    switch (outcome) {
      case CvGenerationCancelled():
        // Form stays intact; create-mode autosave already covers the draft.
        await progress?.dismiss();

      case CvGenerationFailed(:final error):
        await progress?.dismiss();
        unawaited(AnalyticsService.logCvGenerationFailed(
          errorType: error is ApiException ? error.type.name : 'unknown',
        ));
        if (!mounted) return;
        if (error is ApiException) {
          final targetStep = _stepForValidationErrors(error.errors);
          if (targetStep != null && targetStep != _step) {
            setState(() {
              _stepDirection = targetStep < _step ? -1 : 1;
              _step = targetStep;
              _stepSubmitted[targetStep] = true;
              _stepShowBanner[targetStep] = true;
            });
          }
          AppSnackBar.fromException(
            context,
            error,
            retryLabel: AppLocalizations.of(context).cvRetryShort,
            onRetry: () => unawaited(_submit()),
          );
        } else {
          AppSnackBar.error(
            context,
            AppLocalizations.of(context).cvGenerationUnexpectedError,
          );
        }

      case CvGenerated(:final cv, :final timedOut, :final aiFailed):
        refreshUsageIfFree(ref);
        unawaited(AnalyticsService.logCvGenerated(
          templateId: 'default',
          durationMs: DateTime.now().difference(startedAt).inMilliseconds,
        ));
        if (!_isEditMode) {
          unawaited(NotificationEngagementService.instance
              .reportConversion('cv_generated'));
          // Successful create: drop the local draft so reopening is clean.
          _autosaveTimer?.cancel();
          await _draftStore.clear();
        }
        if (mounted) setState(() => _isDirty = false);

        final handBack =
            !_isEditMode && (widget.targetJob?.handBackResult ?? false);
        if (handBack) {
          await progress?.dismiss();
          if (mounted) Navigator.of(context).pop<GeneratedCv>(cv);
          return;
        }

        if (timedOut) {
          await progress?.dismiss();
          if (!mounted) return;
          if (_isEditMode) {
            _savedEditCv = cv;
            AppSnackBar.warning(
              context,
              AppLocalizations.of(context).cvGenerationStillRunning,
            );
            return;
          }
          AppSnackBar.warning(
            context,
            AppLocalizations.of(context).cvGenerationTimeoutBanner,
          );
          unawaited(Navigator.of(context).pushReplacement(
            FadeThroughPageRoute<void>(
              builder: (_) => GeneratedCvScreen(generatedCv: cv),
            ),
          ));
          return;
        }

        if (_isEditMode) {
          await progress?.dismiss();
          if (!mounted) return;
          if (aiFailed) {
            _savedEditCv = cv;
            AppSnackBar.error(
              context,
              AiErrorMessage.generationFailed(
                  cv.aiError, AppLocalizations.of(context)),
              actionLabel: AppLocalizations.of(context).retry,
              onAction: () => unawaited(_retryAi(cv.id)),
            );
            return;
          }
          // Saving an edit gets the haptic only, never confetti.
          await SuccessBeat.celebrate(context, fullOverlay: false);
          if (mounted) Navigator.of(context).pop<GeneratedCv>(cv);
          return;
        }

        if (aiFailed) {
          await progress?.dismiss();
          if (!mounted) return;
          // Navigate cleanly without celebratory confetti, OS review prompt, or
          // a duplicate-creating Retry callback on top of the result screen.
          unawaited(Navigator.of(context).pushReplacement(
            FadeThroughPageRoute<void>(
              builder: (_) => GeneratedCvScreen(generatedCv: cv),
            ),
          ));
          return;
        }

        // Finish the overlay on a resolved state and celebrate before replacing
        // the wizard route with the generated CV screen.
        await progress?.complete();
        if (!mounted) {
          await progress?.dismiss();
          return;
        }
        await SuccessBeat.celebrate(context, fullOverlay: true);
        if (!mounted) {
          await progress?.dismiss();
          return;
        }
        unawaited(InAppReviewService.maybeRequestAfterCvGenerated());
        await progress?.dismiss();
        if (!mounted) return;
        unawaited(Navigator.of(context).pushReplacement(
          FadeThroughPageRoute<void>(
            builder: (_) => GeneratedCvScreen(generatedCv: cv),
          ),
        ));
    }
  }

  Future<void> _retryAi(int cvId) async {
    if (!mounted) return;
    final english = AppLocale.isEnglish(context);
    final generation = ref.read(cvGenerationControllerProvider.notifier);

    final progress = await AiProgressOverlay.show(
      context,
      kind: AiProgressKind.generation,
      english: english,
      confirmCancel: () => _confirmCancelGeneration(context),
      onCancelled: () {
        unawaited(_handleServerCancel(generation));
      },
    );
    if (!mounted) {
      await progress.dismiss();
      return;
    }

    final outcome = await generation.retryAi(
      cvId,
      isCancelled: () => progress.isCancelled,
      isPaused: () => _isAppPaused,
      onStatus: (status) =>
          progress.setPhase(AiProgressPhase.fromAiStatus(status)),
    );

    switch (outcome) {
      case CvGenerationCancelled():
        await progress.dismiss();

      case CvGenerationFailed(:final error):
        await progress.dismiss();
        if (!mounted) return;
        if (error is ApiException) {
          AppSnackBar.fromException(
            context,
            error,
            retryLabel: AppLocalizations.of(context).cvRetryShort,
            onRetry: () => unawaited(_retryAi(cvId)),
          );
        } else {
          AppSnackBar.error(
            context,
            AppLocalizations.of(context).cvGenerationUnexpectedError,
          );
        }

      case CvGenerated(:final cv, :final timedOut, :final aiFailed):
        refreshUsageIfFree(ref);
        await progress.dismiss();
        if (!mounted) return;
        if (timedOut) {
          _savedEditCv = cv;
          AppSnackBar.warning(
            context,
            AppLocalizations.of(context).cvGenerationStillRunning,
          );
          return;
        }
        if (aiFailed) {
          _savedEditCv = cv;
          AppSnackBar.error(
            context,
            AiErrorMessage.generationFailed(
                cv.aiError, AppLocalizations.of(context)),
            actionLabel: AppLocalizations.of(context).retry,
            onAction: () => unawaited(_retryAi(cv.id)),
          );
          return;
        }
        await SuccessBeat.celebrate(context, fullOverlay: false);
        if (mounted) Navigator.of(context).pop<GeneratedCv>(cv);
    }
  }

  // ── AI enhancement ────────────────────────────────────────────────────────

  /// AI writing is Premium: a free account is offered Premium first and
  /// the rewrite runs if they come back subscribed.
  Future<bool> _aiWritingAllowed() async {
    if (!currentSubscription().aiWritingLocked) return true;
    return PremiumPromptSheet.show(context, PremiumFeature.aiWriting);
  }

  int? _stepForValidationErrors(Map<String, List<String>> errors) {
    if (errors.isEmpty) return null;
    for (final key in errors.keys) {
      if (const {
        'full_name',
        'email',
        'phone',
        'linkedin',
        'location',
        'target_job_title',
        'job_description_input',
        'language',
      }.contains(key)) {
        return 0;
      }
      if (const {'skills_input', 'languages_input', 'summary_input'}
          .contains(key)) {
        return 1;
      }
      if (const {'experience_input', 'is_fresh_graduate'}.contains(key)) {
        return 2;
      }
      if (const {'education_input', 'certifications_input'}.contains(key)) {
        return 3;
      }
    }
    return null;
  }

  String? _summaryContext() {
    final parts = <String>[
      if (_fields.skills.text.trim().isNotEmpty)
        'Skills: ${_fields.skills.text.trim()}',
      if (_fields.experience.text.trim().isNotEmpty)
        'Experience: ${_fields.experience.text.trim()}',
    ];
    if (parts.isEmpty) return null;
    final joined = parts.join('\n');
    return joined.length > 2500 ? joined.substring(0, 2500) : joined;
  }

  void _acceptAiPreview(String field) {
    final preview = _pendingAiPreviews.remove(field);
    final details = _pendingAiDetails.remove(field);
    if (preview == null) return;
    final controller = _fields.forEnhanceableField(field);
    _undoFieldSnapshots[field] = controller.text;
    _setTextSilently(controller, preview);
    _markDirty();
    setState(() {
      if (details != null) _fieldResults[field] = details;
      _enhanceBeats[field] = (_enhanceBeats[field] ?? 0) + 1;
    });
  }

  void _rejectAiPreview(String field) {
    setState(() {
      _pendingAiPreviews.remove(field);
      _pendingAiDetails.remove(field);
    });
  }

  void _undoAiRewrite(String field) {
    final previous = _undoFieldSnapshots.remove(field);
    if (previous == null) return;
    _writeIns.remove(field)?.cancel();
    _setTextSilently(_fields.forEnhanceableField(field), previous);
    _markDirty();
    setState(() => _fieldResults.remove(field));
  }

  Future<void> _enhanceField(String field) async {
    if (!await _aiWritingAllowed() || !mounted) return;
    final english = AppLocale.isEnglish(context);
    final controller = _fields.forEnhanceableField(field);
    final draft = controller.text;
    final jobTitle = _fields.jobTitle.text.trim();

    final minimum = field == 'experience' && !_isFreshGraduate
        ? CvFormData.minExperienceChars
        : null;
    if (!AiCvField.isSufficientForEnhancement(draft, customMinimum: minimum)) {
      return;
    }
    if (jobTitle.isEmpty) {
      AppSnackBar.warning(
        context,
        AppLocalizations.of(context).cvEnterTargetJobFirst,
      );
      return;
    }

    setState(() {
      _fieldResults.remove(field);
      _pendingAiPreviews.remove(field);
      _pendingAiDetails.remove(field);
    });
    final outcome = await ref.read(cvFieldEnhancerProvider.notifier).enhance(
          field: field,
          draft: draft,
          jobTitle: jobTitle,
          language: _language,
          context: field == 'summary' ? _summaryContext() : null,
        );
    if (!mounted) return;

    switch (outcome) {
      case CvEnhanceStale():
        return;
      case CvEnhanceFailed(:final error):
        _showEnhanceError(
          error,
          english: english,
          onRetry: () => _enhanceField(field),
          fallback: AppLocalizations.of(context).cvEnhanceFieldFailed,
        );
      case CvEnhanced(:final text, :final details):
        final hasClaims = (details['unverified_claims'] as List?)?.isNotEmpty ==
            true;
        // Structured experience entries or outputs with unverified claims are
        // staged for explicit Accept / Discard review rather than animated
        // word-by-word across cards.
        if (field == 'experience' || hasClaims) {
          setState(() {
            _pendingAiPreviews[field] = text;
            _pendingAiDetails[field] = details;
            _fieldResults[field] = details;
          });
          return;
        }

        _undoFieldSnapshots[field] = draft;
        _writeIns.remove(field)?.cancel();
        _writeIns[field] = WordWriteIn.start(
          text: text,
          animate: !MotionSettings.reduce(context) &&
              !(MediaQuery.maybeAccessibleNavigationOf(context) ?? false),
          current: () => controller.text,
          write: (shown) {
            if (mounted) _setTextSilently(controller, shown);
          },
        );
        _markDirty();
        setState(() {
          _fieldResults[field] = details;
          _enhanceBeats[field] = (_enhanceBeats[field] ?? 0) + 1;
        });
        AppSnackBar.show(
          context,
          message: AppLocalizations.of(context).cvFieldEnhanced,
          variant: AppSnackBarVariant.success,
          actionLabel: AppLocalizations.of(context).cvUndo,
          onAction: () {
            if (!mounted) return;
            _undoAiRewrite(field);
          },
        );
    }
  }

  Future<void> _enhanceJobDescription() async {
    if (!await _aiWritingAllowed() || !mounted) return;
    final english = AppLocale.isEnglish(context);
    final targetJobTitle = _fields.jobTitle.text.trim();

    if (targetJobTitle.isEmpty) {
      AppSnackBar.warning(
        context,
        AppLocalizations.of(context).cvEnterTargetJobFirst,
      );
      return;
    }
    if (!AiCvField.isSufficientForEnhancement(_fields.jobDescription.text)) {
      AppSnackBar.warning(
        context,
        AppLocalizations.of(context).cvJobDescriptionTooShort,
      );
      return;
    }

    final previousJd = _fields.jobDescription.text;
    final outcome =
        await ref.read(jobDescriptionEnhancerProvider.notifier).enhance(
              targetJobTitle: targetJobTitle,
              jobDescription: previousJd,
              language: _language,
            );
    // The controllers are disposed once the screen is gone; never write
    // into them after an await without this check.
    if (!mounted) return;

    switch (outcome) {
      case CvEnhanceStale():
        return;
      case CvEnhanceFailed(:final error):
        _showEnhanceError(
          error,
          english: english,
          onRetry: _enhanceJobDescription,
          fallback: AppLocalizations.of(context).cvEnhanceJobDescriptionFailed,
        );
      case CvEnhanced(:final text):
        // A real edit: goes through dirty tracking and autosave.
        _fields.jobDescription.text = text;
        setState(() {
          _enhanceBeats['jobDescription'] =
              (_enhanceBeats['jobDescription'] ?? 0) + 1;
        });
        AppSnackBar.show(
          context,
          message: AppLocalizations.of(context).cvJobDescriptionEnhancedUndo,
          variant: AppSnackBarVariant.success,
          actionLabel: AppLocalizations.of(context).cvUndo,
          onAction: () {
            if (!mounted) return;
            _fields.jobDescription.text = previousJd;
            _markDirty();
          },
        );
    }
  }

  void _showEnhanceError(
    Object error, {
    required bool english,
    required VoidCallback onRetry,
    required String fallback,
  }) {
    if (error is ApiException) {
      AppSnackBar.fromException(
        context,
        error,
        retryLabel: AppLocalizations.of(context).cvRetryShort,
        onRetry: onRetry,
      );
    } else {
      AppSnackBar.error(context, fallback);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  WizardStepProps _propsFor(int step, bool english, String? enhancingField) {
    return WizardStepProps(
      english: english,
      formKey: _stepFormKeys[step],
      submitted: _stepSubmitted[step],
      showErrorBanner: _stepShowBanner[step],
      onDismissErrorBanner: () => setState(() => _stepShowBanner[step] = false),
      fields: _fields,
      enhancingField: enhancingField,
      fieldResults: _fieldResults,
      onEnhance: (field) => unawaited(_enhanceField(field)),
      onDismissResult: (field) => setState(() => _fieldResults.remove(field)),
      onPrimaryAction: _onPrimaryAction,
      enhanceBeats: _enhanceBeats,
    );
  }

  Widget _buildStep(bool english, String? enhancingField) {
    final props = _propsFor(_step, english, enhancingField);
    final cities = ref.watch(citiesProvider).value ?? City.bundledSaudiCities;
    return switch (_step) {
      0 => PersonalStep(
          props: props,
          language: _language,
          onLanguageChanged: _setLanguage,
          isEnhancingJobDescription: ref.watch(jobDescriptionEnhancerProvider),
          onEnhanceJobDescription: () => unawaited(_enhanceJobDescription()),
          jobTitles: _jobTitles,
          cities: cities,
          selectedCity: _selectedCity,
          onCityChanged: _onCityChanged,
          onCityManualEntry: _onCityManualEntry,
        ),
      1 => SkillsStep(
          props: props,
          jobTitles: _jobTitles,
          language: _language,
          skillChipsKey: _skillChipsKey,
          summaryPreviewText: _pendingAiPreviews['summary'],
          onAcceptSummaryPreview: () => _acceptAiPreview('summary'),
          onRejectSummaryPreview: () => _rejectAiPreview('summary'),
          onUndoSummary: () => _undoAiRewrite('summary'),
          canUndoSummary: _undoFieldSnapshots.containsKey('summary'),
        ),
      2 => ExperienceStep(
          props: props,
          language: _language,
          onOpenAchievementBuilder: () => _openAchievementBuilder(english),
          isFreshGraduate: _isFreshGraduate,
          onFreshGraduateChanged: (v) {
            setState(() => _isFreshGraduate = v);
            _markDirty();
          },
          previewText: _pendingAiPreviews['experience'],
          onAcceptPreview: () => _acceptAiPreview('experience'),
          onRejectPreview: () => _rejectAiPreview('experience'),
          onUndo: () => _undoAiRewrite('experience'),
          canUndo: _undoFieldSnapshots.containsKey('experience'),
        ),
      _ => EducationStep(props: props, language: _language),
    };
  }

  @override
  Widget build(BuildContext context) {
    final english = AppLocale.isEnglish(context);
    final isGenerating = ref.watch(cvGenerationControllerProvider);
    final enhancingField = ref.watch(cvFieldEnhancerProvider);
    final pendingDraft = _pendingDraft;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    // Clean form: back pops normally. Dirty or pending saved edit: intercept.
    return PopScope(
      canPop: !_isDirty && _savedEditCv == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_handleExitAttempt());
      },
      // Forms sit on the grouped page (iOS 26 restyle).
      child: GroupedSurface(
        child: Scaffold(
          appBar: GlassAppBar(
            title: Text(_isEditMode
                ? AppLocalizations.of(context).cvGeneratorEditTitle
                : AppLocalizations.of(context).cvGeneratorCreateTitle),
            actions: const [
              Padding(
                padding: EdgeInsetsDirectional.only(end: 12),
                child: LanguageToggle(),
              ),
            ],
          ),
          // Only the app bar, the step header and the footer are pinned; the
          // draft offer scrolls with the step, so a small phone with the
          // keyboard open still has room for the field being typed in.
          // Footer at the bottom, header on top with the room left over
          // (it folds its dot row when that room is short), the step in
          // between.
          body: CustomMultiChildLayout(
            delegate: _WizardLayout(keyboardOpen: keyboardOpen),
            children: [
              LayoutId(
                id: _WizardSlot.header,
                child: WizardHeader(
                  step: _step,
                  english: english,
                  isEditing: _isEditMode,
                  onStepTap: _goToStep,
                  // Read above the Scaffold, which hides the inset from its body.
                  keyboardOpen: keyboardOpen,
                ),
              ),
              LayoutId(
                id: _WizardSlot.content,
                child: Stack(
                  children: [
                    _WizardStepTransition(
                      stepKey: _step,
                      direction: _stepDirection,
                      // PageStorageKey: going back to a step returns to where
                      // the user was on it, not to the top.
                      child: ListView(
                        key: PageStorageKey('cv-step-$_step'),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: EdgeInsets.fromLTRB(
                          20,
                          8,
                          20,
                          keyboardOpen
                              ? 24
                              : 24 + MediaQuery.paddingOf(context).bottom + 92,
                        ),
                        children: [
                          MotionExpandSlot(
                            child: pendingDraft != null && !_isEditMode
                                ? DraftRestoreBanner(
                                    key: const ValueKey('draft-restore-banner'),
                                    english: english,
                                    savedAt: pendingDraft.savedAt,
                                    onStartFresh: () =>
                                        unawaited(_startFresh()),
                                    onRestore: _restoreDraft,
                                  )
                                : const SizedBox.shrink(
                                    key: ValueKey('draft-restore-empty'),
                                  ),
                          ),
                          _buildStep(english, enhancingField),
                        ],
                      ),
                    ),
                    Positioned(
                      bottom: 12,
                      left: 16,
                      right: 16,
                      child: IgnorePointer(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: MotionMorph(
                            morphKey: _showAutoSaveIndicator
                                ? 'autosave-shown'
                                : 'autosave-hidden',
                            pop: false,
                            child: _showAutoSaveIndicator
                                ? _AutoSavePill(english: english)
                                : const SizedBox.shrink(
                                    key: ValueKey('cv-autosave-empty'),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              LayoutId(
                id: _WizardSlot.footer,
                child: WizardFooter(
                  keyboardOpen: keyboardOpen,
                  english: english,
                  step: _step,
                  stepCount: _stepCount,
                  isEditMode: _isEditMode,
                  isLoading: isGenerating,
                  onBack: () => _goToStep(_step - 1),
                  onPrimary: _onPrimaryAction,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Directional shared-axis slide + fade for wizard step transitions.
///
/// Uses [MotionCurves.expoOut] (260ms), respects [Directionality] and
/// [direction] (`+1` forward, `-1` backward), and snaps cleanly under
/// [MotionSettings.reduce].
class _WizardStepTransition extends StatelessWidget {
  const _WizardStepTransition({
    required this.stepKey,
    required this.direction,
    required this.child,
  });

  final int stepKey;
  final int direction;
  final Widget child;

  static const duration = Duration(milliseconds: 260);
  static const slide = 0.08;

  @override
  Widget build(BuildContext context) {
    final keyed = KeyedSubtree(key: ValueKey(stepKey), child: child);
    if (MotionSettings.reduce(context)) return keyed;

    final endSign = Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;
    final dir = direction >= 0 ? 1.0 : -1.0;

    return AnimatedSwitcher(
      duration: duration,
      reverseDuration: MotionDurations.fast,
      switchInCurve: MotionCurves.expoOut,
      switchOutCurve: MotionCurves.exit,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [
          for (final old in previous) IgnorePointer(key: old.key, child: old),
          if (current != null)
            IgnorePointer(key: current.key, ignoring: false, child: current),
        ],
      ),
      transitionBuilder: (child, animation) {
        final isIncoming = child.key == keyed.key;
        final offsetX = (isIncoming ? 1.0 : -1.0) * endSign * dir * slide;
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: Offset(offsetX, 0),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: keyed,
    );
  }
}

/// Floating frosted-glass pill confirming that the draft was auto-saved.
class _AutoSavePill extends StatelessWidget {
  const _AutoSavePill({required this.english});

  final bool english;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final label = AppLocalizations.of(context).cvBuilderAutoSaved;
    return Semantics(
      liveRegion: true,
      label: label,
      child: GlassSurface(
        key: CvGeneratorScreen.autoSavePillKey,
        borderRadius: BorderRadius.circular(999),
        elevated: false,
        showBorder: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: c.primaryInk,
            ),
          ),
        ),
      ),
    );
  }
}

enum _WizardSlot { header, content, footer }

/// Lays out the wizard: footer (natural height) floating at the bottom, header
/// (natural height, at most what the footer leaves) on top, and the step's
/// scroll view extending behind the floating frosted footer so fields glide
/// softly underneath it.
class _WizardLayout extends MultiChildLayoutDelegate {
  _WizardLayout({required this.keyboardOpen});

  final bool keyboardOpen;

  @override
  void performLayout(Size size) {
    final footer = layoutChild(
      _WizardSlot.footer,
      BoxConstraints.tightFor(width: size.width),
    );
    final header = layoutChild(
      _WizardSlot.header,
      BoxConstraints(
        minWidth: size.width,
        maxWidth: size.width,
        maxHeight: (size.height - footer.height).clamp(0.0, size.height),
      ),
    );
    final contentHeight = (keyboardOpen
            ? size.height - header.height - footer.height
            : size.height - header.height)
        .clamp(0.0, size.height);
    layoutChild(
      _WizardSlot.content,
      BoxConstraints.tightFor(width: size.width, height: contentHeight),
    );
    positionChild(_WizardSlot.header, Offset.zero);
    positionChild(_WizardSlot.content, Offset(0, header.height));
    positionChild(_WizardSlot.footer, Offset(0, size.height - footer.height));
  }

  @override
  bool shouldRelayout(_WizardLayout oldDelegate) =>
      oldDelegate.keyboardOpen != keyboardOpen;
}
