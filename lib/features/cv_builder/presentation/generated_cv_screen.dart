import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/routing/app_routes.dart';
import 'package:sirati/core/utils/ai_error_message.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/core/utils/safe_url.dart';
import 'package:sirati/features/cv_builder/application/my_cvs_controller.dart';
import 'package:sirati/features/cv_builder/application/pdf_export_controller.dart';
import 'package:sirati/features/cv_builder/domain/cv_markdown.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator_screen.dart';
import 'package:sirati/features/cv_builder/presentation/generated_cv/cv_document_view.dart';
import 'package:sirati/features/cv_builder/presentation/generated_cv/floating_template_dock.dart';
import 'package:sirati/features/cv_builder/presentation/my_cvs/cv_template_picker.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/ai_status.dart';
import 'package:sirati/shared/models/cv_template.dart';
import 'package:sirati/shared/models/generated_cv.dart';
import 'package:sirati/shared/premium/premium_feature.dart';
import 'package:sirati/shared/premium/premium_ui.dart';
import 'package:sirati/shared/services/cv_api_service.dart';
import 'package:sirati/shared/services/cv_api_service_provider.dart';
import 'package:sirati/shared/services/screen_security_service.dart';
import 'package:sirati/shared/services/session_cache.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/app_snack_bar.dart';
import 'package:sirati/shared/widgets/components/app_card.dart';
import 'package:sirati/shared/widgets/components/app_icon_badge.dart';
import 'package:sirati/shared/widgets/components/app_sheet.dart';
import 'package:sirati/shared/widgets/components/glass_app_bar.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/icons/icon_3d.dart';
import 'package:sirati/shared/widgets/language_toggle.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/motion/container_morph_route.dart';
import 'package:sirati/shared/widgets/motion/signature_paper_motion.dart';
import 'package:sirati/shared/widgets/score_ring.dart';

/// Reading direction for a CV: its declared language's, never guessed
/// from the text.
TextDirection cvContentDirection(GeneratedCv cv) =>
    AppLocale.directionOf(cv.language);

/// Whether the CV can be handed to an employer. The server's export check
/// decides (it also needs contact details and structured experience); the
/// AI status is only a fallback for servers that don't send it.
bool isCvReadyToSend(GeneratedCv cv) =>
    cv.export?.ready ??
    (!AiStatus.isPending(cv.aiStatus) && cv.aiStatus != AiStatus.failed);

/// What the user has to do before the CV can be sent.
String cvNotReadyMessage(
  GeneratedCv cv,
  AppLocalizations l10n, {
  required bool english,
}) =>
    cv.export?.message(english: english) ?? l10n.cvNotReadyToSend;

class GeneratedCvScreen extends ConsumerStatefulWidget {
  const GeneratedCvScreen({super.key, required this.generatedCv});

  final GeneratedCv generatedCv;

  static const previewKey = ValueKey('cv-hub-preview');
  static const notReadyKey = ValueKey('cv-hub-not-ready');
  static const previewToggleKey = ValueKey('cv-hub-preview-toggle');
  static const atsScoreKey = ValueKey('cv-hub-ats-score');
  static const beforeAfterScoreKey = ValueKey('cv-hub-before-after-score');
  static const missingInfoKey = ValueKey('cv-hub-missing-info');
  static const missingInfoEditKey = ValueKey('cv-hub-missing-info-edit');
  static const atsNotesKey = ValueKey('cv-hub-ats-notes');
  static const downloadKey = ValueKey('cv-hub-download');
  static const shareKey = ValueKey('cv-hub-share');
  static const atsStepKey = ValueKey('cv-hub-step-ats');
  static const jobMatchStepKey = ValueKey('cv-hub-step-job-match');
  static const editStepKey = ValueKey('cv-hub-step-edit');

  /// The white paper the CV is shown on, inside the preview card.
  static const paperKey = ValueKey('cv-hub-paper');

  /// Floating Liquid Glass template dock shown when templates are available.
  static const templateDockKey = FloatingTemplateDock.dockKey;

  /// Active template pill badge inside the preview header.
  static const activeTemplateKey = ValueKey('cv-hub-active-template');

  @override
  ConsumerState<GeneratedCvScreen> createState() => _GeneratedCvScreenState();
}

enum _ActiveExport { download, share }

class _TemplateCacheEntry {
  const _TemplateCacheEntry(this.templates, this.fetchedAt);

  final List<CvTemplate> templates;
  final DateTime fetchedAt;
}

class _GeneratedCvScreenState extends ConsumerState<GeneratedCvScreen> {
  static final _templateCache = Expando<Map<String, _TemplateCacheEntry>>();
  static const _templateCacheTtl = Duration(minutes: 5);

  /// The CV on screen; replaced when the user edits it.
  late GeneratedCv _cv = widget.generatedCv;
  late List<CvBlock> _blocks = parseCvMarkdown(_cv.generatedMarkdown);
  final GlobalKey _shareButtonKey = GlobalKey();
  List<CvTemplate> _templates = const [];
  CvTemplate? _selectedTemplate;
  String? _templatesLoadedLanguage;
  int _templateLoadVersion = 0;
  _ActiveExport? _activeExport;
  bool _previewExpanded = false;
  int _exportSparkCount = 0;

  bool get _isExporting => _activeExport != null;
  bool get _isDownloading => _activeExport == _ActiveExport.download;
  bool get _isSharing => _activeExport == _ActiveExport.share;

  @override
  void initState() {
    super.initState();
    if (_cv.templatePdfUrl?.isNotEmpty ?? false) {
      unawaited(_loadTemplates());
    }
  }

  @override
  void didUpdateWidget(covariant GeneratedCvScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.generatedCv, widget.generatedCv)) {
      _show(widget.generatedCv);
    }
  }

  void _show(GeneratedCv cv) {
    final hadTemplateUrl = _cv.templatePdfUrl?.isNotEmpty ?? false;
    final hasTemplateUrl = cv.templatePdfUrl?.isNotEmpty ?? false;
    final reloadTemplates =
        cv.language != _cv.language || hasTemplateUrl != hadTemplateUrl;
    _cv = cv;
    _blocks = parseCvMarkdown(cv.generatedMarkdown);
    if (reloadTemplates) {
      ++_templateLoadVersion;
      _templates = const [];
      _selectedTemplate = null;
      _templatesLoadedLanguage = null;
      if (hasTemplateUrl) {
        unawaited(_loadTemplates());
      }
    }
  }

  Future<List<CvTemplate>> _fetchTemplates(
    CvApiService api, {
    required String language,
  }) async {
    final key = AppLocale.contentLanguageOf(language);
    final cache = _templateCache[api] ??= <String, _TemplateCacheEntry>{};
    final now = DateTime.now();
    final cached = cache[key];
    if (cached != null && now.difference(cached.fetchedAt) < _templateCacheTtl) {
      return cached.templates;
    }
    final templates = await api.listCvTemplates(language: language);
    if (templates.isNotEmpty) {
      cache[key] = _TemplateCacheEntry(templates, now);
    }
    return templates;
  }

  Future<void> _loadTemplates() async {
    final version = ++_templateLoadVersion;
    final language = _cv.language;
    try {
      final templates = await _fetchTemplates(
        ref.read(cvApiServiceProvider),
        language: language,
      );
      if (!mounted || version != _templateLoadVersion) return;
      setState(() {
        _templates = templates;
        _templatesLoadedLanguage = language;
        _selectedTemplate = templates.isEmpty
            ? null
            : templates.firstWhere(
                (t) => t.isDefault,
                orElse: () => templates.first,
              );
      });
    } catch (_) {
      // Leave dock hidden; Download still falls back to _chooseTemplate().
    }
  }

  void _selectTemplate(CvTemplate template) {
    if (_isExporting || _selectedTemplate?.slug == template.slug) return;
    setState(() => _selectedTemplate = template);
  }

  Future<void> _edit() async {
    final updated = await Navigator.of(context).push<GeneratedCv>(
      MaterialPageRoute(builder: (_) => CvGeneratorScreen(initialCv: _cv)),
    );
    if (updated != null && mounted) setState(() => _show(updated));
  }

  /// Download and Share both need a CV the server would export; otherwise
  /// the user is told what is missing.
  bool _readyOrExplain() {
    if (isCvReadyToSend(_cv)) return true;
    AppSnackBar.warning(
        context,
        cvNotReadyMessage(_cv, AppLocalizations.of(context),
            english: AppLocale.isEnglish(context)));
    return false;
  }

  /// [label] with the Premium chip while downloads are locked for this
  /// account, so the button says up front where it leads.
  Widget _withPremiumChip(Widget label) => SubscriptionBuilder(
        builder: (context, status) => status.downloadLocked
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(child: label),
                  const SizedBox(width: AppSpacing.xs),
                  const PremiumChip(),
                ],
              )
            : label,
      );

  /// A free account is offered Premium before a locked download or share;
  /// true when the action may go ahead (already allowed, or just bought).
  Future<bool> _downloadAllowed() async {
    if (!currentSubscription().downloadLocked) return true;
    return PremiumPromptSheet.show(context, PremiumFeature.download);
  }

  Future<void> _downloadPdf() async {
    if (_isExporting) return;
    if (!_readyOrExplain()) return;
    setState(() => _activeExport = _ActiveExport.download);
    try {
      if (!await _downloadAllowed() || !mounted) return;
      final api = ref.read(cvApiServiceProvider);
      String? slug;
      if (_cv.templatePdfUrl?.isNotEmpty ?? false) {
        if (_selectedTemplate != null) {
          slug = _selectedTemplate!.slug;
        } else if (_templatesLoadedLanguage != _cv.language) {
          final choice = await _chooseTemplate();
          if (choice == null || !mounted) return; // cancelled
          slug = choice.template?.slug;
        }
      }
      AppSnackBar.info(
        context,
        AppLocalizations.of(context).cvOpeningPdf,
      );
      final url = await resolveCvPdfUrl(
        api,
        id: _cv.id,
        storedUrl: (_cv.templatePdfUrl?.isNotEmpty ?? false)
            ? _cv.templatePdfUrl!
            : (_cv.pdfUrl ?? ''),
        templateSlug: slug,
      );
      if (!mounted) return;
      if (url.isEmpty) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        AppSnackBar.warning(
          context,
          AppLocalizations.of(context).cvPdfLinkUnavailable,
        );
        return;
      }
      final launched = await launchSafeExternalUrl(url);
      if (!mounted) return;
      if (launched) {
        setState(() => _exportSparkCount++);
      } else {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        AppSnackBar.warning(
          context,
          AppLocalizations.of(context).cvPdfLinkOpenFailed,
        );
      }
    } on CvNotReadyForExportException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        AppSnackBar.warning(
          context,
          e.export.message(english: AppLocale.isEnglish(context)) ??
              AppLocalizations.of(context).cvNotReadyToSend,
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        AppSnackBar.fromException(context, e);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        AppSnackBar.warning(
          context,
          AppLocalizations.of(context).cvPdfLinkOpenFailed,
        );
      }
    } finally {
      if (mounted) setState(() => _activeExport = null);
    }
  }

  /// Null when the user dismissed the picker; a null template means "use
  /// the default design". The designs are the CV language's.
  Future<({CvTemplate? template})?> _chooseTemplate() async {
    try {
      final templates = await _fetchTemplates(
        ref.read(cvApiServiceProvider),
        language: _cv.language,
      );
      if (!mounted) return null;
      if (templates.isEmpty) return (template: null);
      final picked = await showGlassBottomSheet<CvTemplate>(
        context: context,
        builder: (_) => CvTemplatePicker(
          templates: templates,
          english: AppLocale.isEnglish(context),
        ),
      );
      return picked == null ? null : (template: picked);
    } on ApiException catch (error) {
      if (mounted) {
        AppSnackBar.fromException(context, error);
      }
      return null;
    } catch (_) {
      if (mounted) {
        AppSnackBar.warning(
          context,
          AppLocalizations.of(context).cvTemplatesLoadFailed,
        );
      }
      return (template: null);
    }
  }

  Rect _sharePositionOrigin(BuildContext context) {
    final renderObject = _shareButtonKey.currentContext?.findRenderObject();
    if (renderObject is RenderBox &&
        renderObject.hasSize &&
        renderObject.size.width > 0 &&
        renderObject.size.height > 0) {
      return renderObject.localToGlobal(Offset.zero) & renderObject.size;
    }
    final size = MediaQuery.maybeSizeOf(context) ?? const Size(390, 844);
    return Rect.fromLTWH(size.width / 2, size.height / 2, 1, 1);
  }

  String _shareErrorMessage(ApiException? error, AppLocalizations l) {
    if (error == null) return l.cvShareFailed;
    return switch (error.type) {
      ApiErrorType.network => l.sharedErrorNetworkSubtitle,
      ApiErrorType.timeout => l.sharedErrorTimeoutSubtitle,
      ApiErrorType.validation => error.displayMessage.trim().isNotEmpty
          ? error.displayMessage
          : l.cvNotReadyToSend,
      ApiErrorType.rateLimited => l.sharedErrorTitleRateLimited,
      ApiErrorType.auth => l.sharedErrorTitleAuth,
      _ => l.cvShareFailed,
    };
  }

  /// Shares the CV's PDF (active or default design, CV language).
  Future<void> _share() async {
    if (_isExporting) return;
    if (!_readyOrExplain()) return;
    setState(() => _activeExport = _ActiveExport.share);
    var shouldPromptPremium = false;
    PdfExportController? controller;
    try {
      if (!await _downloadAllowed() || !mounted) return;
      final l = AppLocalizations.of(context);
      final origin = _sharePositionOrigin(context);
      final api = ref.read(cvApiServiceProvider);
      final slug = _selectedTemplate?.slug ?? 'default';
      final contentVersion = Object.hashAll([
        _cv.generatedMarkdown,
        _cv.fullName,
        _cv.targetJobTitle,
        _cv.email,
        _cv.phone,
        _cv.linkedin,
        _cv.location,
        _cv.summaryInput,
        _cv.skillsInput,
        _cv.experienceInput,
        _cv.educationInput,
        _cv.certificationsInput,
        _cv.document?.toString(),
        SessionCache.instance.user.value?.avatarUrl,
      ]);
      final cacheKey =
          '${identityHashCode(api)}:${_cv.id}:$contentVersion:$slug:${_cv.language}';
      controller = PdfExportController(
        apiClient: api.apiClient,
        cv: _cv,
        template: _selectedTemplate,
        share: ref.read(pdfShareProvider),
      );
      final shared = await controller.sharePdf(
        sharePositionOrigin: origin,
        isStillActive: () => mounted,
        cacheKey: cacheKey,
      );
      if (!mounted) return;
      if (shared) {
        setState(() => _exportSparkCount++);
        return;
      }
      if (controller.state.status == ExportStatus.premiumLocked) {
        shouldPromptPremium = true;
        return;
      }
      AppSnackBar.warning(
        context,
        _shareErrorMessage(controller.state.apiError, l),
      );
    } catch (_) {
      if (mounted) {
        AppSnackBar.warning(
          context,
          AppLocalizations.of(context).cvShareFailed,
        );
      }
    } finally {
      controller?.dispose();
      if (mounted) setState(() => _activeExport = null);
    }
    if (shouldPromptPremium && mounted) {
      // The server refused although the app thought it was allowed:
      // offer Premium and share once the same account has it.
      unawaited(
        PremiumPromptSheet.show(context, PremiumFeature.download)
            .then((premium) {
          if (premium && mounted) unawaited(_share());
        }),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final english = AppLocale.isEnglish(context);
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    final aiError = _cv.aiError;
    final scored = _cv.aiStatus == AiStatus.completed ||
        _cv.aiStatus == AiStatus.notConfigured;
    final ready = isCvReadyToSend(_cv);
    final atsCheck = GeneratedCvHubLinks.atsCheck;
    final showTemplateDock = _templates.isNotEmpty && _selectedTemplate != null;
    final velocity = MotionVelocity.maybeOf(context);

    final listView = ListView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        showTemplateDock ? AppSpacing.scrollBottomNav : AppSpacing.xxl,
      ),
      children: [
            // "Ready" only when the server agrees; otherwise say what is
            // missing (the failed-AI banner below covers that case).
            if (scored && ready) ...[
              CvStatusBanner.success(
                margin: EdgeInsets.zero,
                message: l.cvHubReady,
              ),
              const SizedBox(height: AppSpacing.md),
            ] else if (!ready &&
                !(_cv.aiStatus == AiStatus.failed && aiError != null)) ...[
              CvStatusBanner.warning(
                key: GeneratedCvScreen.notReadyKey,
                margin: EdgeInsets.zero,
                message: cvNotReadyMessage(_cv, AppLocalizations.of(context),
                    english: english),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (_cv.aiStatus == AiStatus.failed && aiError != null) ...[
              CvStatusBanner.warning(
                margin: EdgeInsets.zero,
                message: AiErrorMessage.localFallback(
                    aiError, AppLocalizations.of(context)),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            MotionVelocitySettle(
              velocity: velocity,
              child: MotionReveal(child: _preview(context)),
            ),
            if (scored) ...[
              if (_cv.hasScore) ...[
                const SizedBox(height: AppSpacing.md),
                _AtsScoreCard(score: _cv.scoreTotal, grade: _cv.grade),
              ],
              if (_cv.scoreComparison != null) ...[
                const SizedBox(height: AppSpacing.md),
                _BeforeAfterScoreCard(comparison: _cv.scoreComparison!),
              ],
              if (_cv.missingInformation.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                _MissingInformationCard(
                  items: _cv.missingInformation,
                  contentDirection: cvContentDirection(_cv),
                  onEdit: () => unawaited(_edit()),
                ),
              ],
              if (_cv.atsNotes.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                _AtsNotesCard(
                  notes: _cv.atsNotes,
                  contentDirection: cvContentDirection(_cv),
                ),
              ],
            ],
            const SizedBox(height: AppSpacing.lg),
            PressScale(
              child: ElevatedButton.icon(
                key: GeneratedCvScreen.downloadKey,
                // Busy state keeps a readable label (AA pair).
                style: ElevatedButton.styleFrom(
                  disabledBackgroundColor: c.cardFill,
                  disabledForegroundColor: c.textSecondary,
                ),
                onPressed:
                    _isExporting ? null : () => unawaited(_downloadPdf()),
                icon: _isDownloading
                    ? SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: c.primaryInk,
                        ),
                      )
                    : const Icon(Icons.download_outlined, size: 20),
                label: _withPremiumChip(Text(
                  _isDownloading ? l.cvHubPreparing : l.cvHubDownload,
                  textAlign: TextAlign.center,
                )),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            PressScale(
              child: KeyedSubtree(
                key: _shareButtonKey,
                child: OutlinedButton.icon(
                  key: GeneratedCvScreen.shareKey,
                  // The theme's grey filled capsule; no outline.
                  style: OutlinedButton.styleFrom(
                    disabledForegroundColor: c.textSecondary,
                  ),
                  onPressed: _isExporting ? null : () => unawaited(_share()),
                  icon: _isSharing
                      ? SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: c.textSecondary,
                          ),
                        )
                      : const Icon(Icons.share_outlined, size: 20),
                  label: _withPremiumChip(Text(l.cvHubShare)),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Text(
              l.cvHubNextSteps,
              style: AppTypography.of(context, AppTypography.titleLg),
            ),
            const SizedBox(height: AppSpacing.sm),
            if (atsCheck != null) ...[
              _NextStepCard(
                key: GeneratedCvScreen.atsStepKey,
                icon: Icons.fact_check_outlined,
                tone: AppIconBadgeTone.orange,
                title: l.cvHubCheckAts,
                body: l.cvHubCheckAtsBody,
                tag: l.cvHubRecommended,
                onTap: () => unawaited(atsCheck(context, _cv)),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            _NextStepCard(
              key: GeneratedCvScreen.jobMatchStepKey,
              icon: Icons.work_outline_rounded,
              tone: AppIconBadgeTone.blue,
              title: l.cvHubMatchJob,
              body: l.cvHubMatchJobBody,
              onTap: () => Navigator.of(context).pushNamed(
                AppRoutes.jobMatch,
                arguments: _cv.id,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            _NextStepCard(
              key: GeneratedCvScreen.editStepKey,
              icon: Icons.edit_note_rounded,
              tone: AppIconBadgeTone.teal,
              title: l.cvHubEdit,
              body: l.cvHubEditBody,
              onTap: () => unawaited(_edit()),
            ),
          ],
        );

    return PopScope(
      canPop: !_isExporting,
      child: Scaffold(
        appBar: GlassAppBar(
          title: Text(ready ? l.cvHubTitle : l.cvHubAppBar),
          actions: [
            const LanguageToggle(),
            const SizedBox(width: AppSpacing.xs),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
              child: PressScale(
                child: GlassSurface(
                  borderRadius: AppRadius.capsuleAll,
                  variant: GlassVariant.floating,
                  elevated: false,
                  showBorder: true,
                  child: IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: AppLocalizations.of(context).cvGeneratorEditTitle,
                    onPressed: () => unawaited(_edit()),
                  ),
                ),
              ),
            ),
          ],
        ),
        body: SubscriptionBuilder(
          builder: (context, status) => ScreenCaptureGuard(
            enabled: !status.isPremium || status.downloadLocked,
            child: SafeArea(
              child: Stack(
                children: [
                  listView,
                  if (showTemplateDock)
                    Positioned(
                      left: AppSpacing.sm,
                      right: AppSpacing.sm,
                      bottom: AppSpacing.sm,
                      child: Center(
                        child: FloatingTemplateDock(
                          templates: _templates,
                          selectedSlug: _selectedTemplate!.slug,
                          enabled: !_isExporting,
                          onSelect: _selectTemplate,
                        ),
                      ),
                    ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: GeometricSparkBurst(trigger: _exportSparkCount),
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

  Widget _preview(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    final english = AppLocale.isEnglish(context);
    final reduce = MotionSettings.reduce(context);
    final activeTemplate = _selectedTemplate;
    final slug = activeTemplate?.slug.toLowerCase();
    final centeredHeader = slug == 'classic' ||
        slug == 'ats-classic-professional' ||
        slug == 'executive';
    final showTopAccentBar =
        slug == 'modern' || slug == 'technical' || slug == 'creative';
    final contact = [_cv.email, _cv.phone]
        .whereType<String>()
        .where((value) => value.trim().isNotEmpty)
        .join(' · ');
    final document = Directionality(
      key: ValueKey('cv-paper-${slug ?? 'default'}'),
      textDirection: cvContentDirection(_cv),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showTopAccentBar) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: SizedBox(
                width: 40,
                height: 3,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: c.primaryInk,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          Text(
            _cv.fullName,
            textAlign: centeredHeader ? TextAlign.center : TextAlign.start,
            style: AppTypography.of(
              context,
              AppTypography.headlineMd,
              color: c.textPrimary,
            ).copyWith(
              letterSpacing:
                  slug == 'executive' && cvContentDirection(_cv) != TextDirection.rtl
                      ? 0.6
                      : null,
            ),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            displayHeadline(_cv.targetJobTitle, language: _cv.language),
            textAlign: centeredHeader ? TextAlign.center : TextAlign.start,
            style: AppTypography.of(
              context,
              AppTypography.titleSm,
              color: c.primaryInk,
            ),
          ),
          if (contact.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              contact,
              textDirection: TextDirection.ltr,
              textAlign: centeredHeader
                  ? TextAlign.center
                  : (cvContentDirection(_cv) == TextDirection.rtl
                      ? TextAlign.end
                      : TextAlign.start),
              style: AppTypography.of(
                context,
                AppTypography.bodySm,
                color: c.textSecondary,
              ),
            ),
          ],
          Divider(height: AppSpacing.xl, color: c.textSecondary),
          if (_blocks.isEmpty)
            Directionality(
              textDirection: AppLocale.direction(context),
              child: Text(
                l.cvHubEmpty,
                style: AppTypography.of(
                  context,
                  AppTypography.bodySm,
                  color: c.textSecondary,
                ),
              ),
            )
          else
            CvDocumentBlocks(blocks: _blocks),
        ],
      ),
    );

    final paperChild = activeTemplate == null || reduce
        ? document
        : AnimatedSwitcher(
            duration: MotionDurations.morph,
            reverseDuration: MotionDurations.fast,
            switchInCurve: MotionCurves.expoOut,
            switchOutCurve: MotionCurves.exit,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.985, end: 1.0).animate(animation),
                child: child,
              ),
            ),
            child: document,
          );

    // Borderless grey card; the CV itself keeps its white paper inside.
    return DecoratedBox(
      key: GeneratedCvScreen.previewKey,
      decoration: BoxDecoration(
        color: c.cardFill,
        borderRadius: AppRadius.cardAll,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.description_outlined, size: 20, color: c.primaryInk),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    l.cvHubPreview,
                    style: AppTypography.of(
                      context,
                      AppTypography.labelLg,
                      color: c.textSecondary,
                    ),
                  ),
                ),
                if (activeTemplate != null) ...[
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: MotionMorph(
                      morphKey: activeTemplate.slug,
                      pop: false,
                      child: DecoratedBox(
                        key: GeneratedCvScreen.activeTemplateKey,
                        decoration: BoxDecoration(
                          color: c.primaryLight,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                            vertical: 3,
                          ),
                          child: Text(
                            FloatingTemplateDock.resolveTemplateLabel(
                              activeTemplate,
                              english: english,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.of(
                              context,
                              AppTypography.labelSm,
                              color: c.primaryInk,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            _CollapsiblePreview(
              expanded: _previewExpanded,
              onToggle: () =>
                  setState(() => _previewExpanded = !_previewExpanded),
              child: PaperUnfoldTransition(
                unfoldKey: activeTemplate?.slug,
                child: DecoratedBox(
                  key: GeneratedCvScreen.paperKey,
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: AppRadius.mdAll,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: paperChild,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Destinations owned by other features, wired by the app composition root
/// so this feature does not import them.
abstract final class GeneratedCvHubLinks {
  /// Opens a new detailed ATS check. The step is hidden while unset.
  static Future<void> Function(BuildContext, GeneratedCv)? atsCheck;
}

/// Shows the document clipped to [collapsedHeight] until expanded. The
/// whole document stays in the tree either way; the toggle only appears
/// when the content is actually taller than the collapsed height.
class _CollapsiblePreview extends StatefulWidget {
  const _CollapsiblePreview({
    required this.expanded,
    required this.onToggle,
    required this.child,
  });

  static const collapsedHeight = 320.0;

  final bool expanded;
  final VoidCallback onToggle;
  final Widget child;

  @override
  State<_CollapsiblePreview> createState() => _CollapsiblePreviewState();
}

class _CollapsiblePreviewState extends State<_CollapsiblePreview> {
  bool _overflows = false;

  bool _onMetrics(ScrollMetricsNotification notification) {
    final overflows = notification.metrics.maxScrollExtent > 0;
    if (overflows != _overflows) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _overflows = overflows);
      });
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final reduce = MotionSettings.reduce(context);
    final showToggle = widget.expanded || _overflows;
    final preview = widget.expanded
        ? widget.child
        : NotificationListener<ScrollMetricsNotification>(
            onNotification: _onMetrics,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxHeight: _CollapsiblePreview.collapsedHeight,
              ),
              child: SingleChildScrollView(
                primary: false,
                physics: const NeverScrollableScrollPhysics(),
                child: widget.child,
              ),
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (reduce)
          preview
        else
          AnimatedSize(
            duration: MotionDurations.medium,
            curve: MotionCurves.enter,
            alignment: AlignmentDirectional.topStart,
            child: preview,
          ),
        if (showToggle)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: GeneratedCvScreen.previewToggleKey,
              onPressed: widget.onToggle,
              icon: AnimatedRotation(
                turns: widget.expanded ? 0.5 : 0.0,
                duration: reduce ? Duration.zero : MotionDurations.fast,
                curve: MotionCurves.state,
                child: const Icon(Icons.expand_more_rounded),
              ),
              label: Text(
                widget.expanded ? l.cvHubShowLess : l.cvHubShowFull,
              ),
            ),
          ),
      ],
    );
  }
}

class _AtsScoreCard extends StatelessWidget {
  const _AtsScoreCard({required this.score, required this.grade});

  final int score;
  final String grade;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    final value = score.clamp(0, 100);
    final ringSize = 64.0 *
        (MediaQuery.textScalerOf(context).scale(16) / 16)
            .clamp(1.0, double.infinity);
    final hasGrade = grade.trim().isNotEmpty && grade.trim() != '-';
    return DecoratedBox(
      key: GeneratedCvScreen.atsScoreKey,
      decoration: BoxDecoration(
        color: c.cardFill,
        borderRadius: AppRadius.cardAll,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Semantics(
              label: '${l.cvHubAtsLabel} ${l.cvHubAtsScore(value)}',
              excludeSemantics: true,
              child: SizedBox.square(
                key: const ValueKey('cv-hub-score-ring'),
                dimension: ringSize,
                // Draws and counts up like every score ring in the app, once
                // the page has finished coming in.
                child: RouteSettled(
                  builder: (context, settled) => TweenAnimationBuilder<double>(
                    tween: Tween(
                      begin: MotionSettings.reduce(context) ? value / 100 : 0,
                      end: settled || MotionSettings.reduce(context)
                          ? value / 100
                          : 0,
                    ),
                    duration: MotionSettings.reduce(context)
                        ? Duration.zero
                        : ScoreRing.duration,
                    curve: MotionCurves.enter,
                    builder: (context, shown, _) => Stack(
                      fit: StackFit.expand,
                      children: [
                        CircularProgressIndicator(
                          value: shown,
                          strokeWidth: 6,
                          color: c.primaryInk,
                          backgroundColor: c.borderStrong,
                        ),
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.xs),
                            child: Text(
                              l.cvHubAtsScore((shown * 100).round()),
                              textDirection: TextDirection.ltr,
                              style: AppTypography.of(
                                context,
                                AppTypography.titleMd,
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
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.cvHubAtsLabel,
                    style: AppTypography.of(context, AppTypography.titleMd),
                  ),
                  if (hasGrade) ...[
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      l.cvHubGrade(grade.trim()),
                      style: AppTypography.of(
                        context,
                        AppTypography.bodySm,
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Localized criterion name by its stable backend key; falls back to the
/// backend label for unknown keys.
String _criterionDeltaLabel(AppLocalizations l10n, CriterionDelta item) {
  return switch (item.key) {
    'format' => l10n.atsCriterionFormat,
    'keywords' => l10n.atsCriterionKeywords,
    'structure' => l10n.atsCriterionStructure,
    'experience' => l10n.atsCriterionExperience,
    'education' => l10n.atsCriterionEducation,
    'summary' => l10n.atsCriterionSummary,
    'contact' => l10n.atsCriterionContact,
    _ => item.label,
  };
}

class _BeforeAfterScoreCard extends StatelessWidget {
  const _BeforeAfterScoreCard({required this.comparison});

  final ScoreComparison comparison;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    final delta = comparison.delta;
    final (badgeBg, badgeFg, badgeIcon, deltaLabel) = switch (delta) {
      > 0 => (
          c.successLight,
          c.onSuccessContainer,
          Icons.trending_up_rounded,
          l.cvHubBeforeAfterDeltaPositive(delta),
        ),
      < 0 => (
          c.warningLight,
          c.onWarningContainer,
          Icons.trending_down_rounded,
          l.cvHubBeforeAfterDeltaNegative(delta),
        ),
      _ => (
          c.infoLight,
          c.onInfoContainer,
          Icons.trending_flat_rounded,
          l.cvHubBeforeAfterDeltaNeutral,
        ),
    };

    final topGains = comparison.criteriaDeltas
        .where((item) => item.delta > 0)
        .toList()
      ..sort((a, b) => b.delta.compareTo(a.delta));
    final visibleGains = topGains.take(3).toList();

    return DecoratedBox(
      key: GeneratedCvScreen.beforeAfterScoreKey,
      decoration: BoxDecoration(
        color: c.cardFill,
        borderRadius: AppRadius.cardAll,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: AppRadius.smAll,
                  ),
                  child: Icon(badgeIcon, size: 18, color: badgeFg),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    l.cvHubBeforeAfterTitle,
                    style: AppTypography.of(
                      context,
                      AppTypography.titleSm,
                      color: c.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: AppRadius.capsuleAll,
                  ),
                  child: Text(
                    deltaLabel,
                    style: AppTypography.of(
                      context,
                      AppTypography.labelMd,
                      color: badgeFg,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Semantics(
              label: l.cvHubBeforeAfterSemantic(
                comparison.beforeScore,
                comparison.afterScore,
              ),
              excludeSemantics: true,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: AppRadius.mdAll,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${comparison.beforeScore}',
                      style: AppTypography.of(
                        context,
                        AppTypography.headlineMd,
                        color: c.textSecondary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 20,
                      color: c.primaryInk,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Text(
                      '${comparison.afterScore}',
                      style: AppTypography.of(
                        context,
                        AppTypography.headlineMd,
                        color: c.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (visibleGains.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                l.cvHubBeforeAfterTopGains,
                style: AppTypography.of(
                  context,
                  AppTypography.labelMd,
                  color: c.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              for (var i = 0; i < visibleGains.length; i++) ...[
                if (i > 0) const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _criterionDeltaLabel(l, visibleGains[i]),
                        style: AppTypography.of(
                          context,
                          AppTypography.bodySm,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      '${visibleGains[i].before}/${visibleGains[i].max}',
                      textDirection: TextDirection.ltr,
                      style: AppTypography.of(
                        context,
                        AppTypography.bodySm,
                        color: c.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 13,
                      color: c.textSecondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${visibleGains[i].after}/${visibleGains[i].max}',
                      textDirection: TextDirection.ltr,
                      style: AppTypography.of(
                        context,
                        AppTypography.labelMd,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: c.successLight,
                        borderRadius: AppRadius.capsuleAll,
                      ),
                      child: Text(
                        '+${visibleGains[i].delta}',
                        textDirection: TextDirection.ltr,
                        style: AppTypography.of(
                          context,
                          AppTypography.labelSm,
                          color: c.onSuccessContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _MissingInformationCard extends StatelessWidget {
  const _MissingInformationCard({
    required this.items,
    required this.contentDirection,
    required this.onEdit,
  });

  final List<String> items;
  final TextDirection contentDirection;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    return DecoratedBox(
      key: GeneratedCvScreen.missingInfoKey,
      decoration: BoxDecoration(
        color: c.cardFill,
        borderRadius: AppRadius.cardAll,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  decoration: BoxDecoration(
                    color: c.warningLight,
                    borderRadius: AppRadius.smAll,
                  ),
                  child: Icon(
                    Icons.tips_and_updates_outlined,
                    size: 18,
                    color: c.onWarningContainer,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.cvHubMissingInfoTitle,
                        style: AppTypography.of(
                          context,
                          AppTypography.titleSm,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        l.cvHubMissingInfoSubtitle,
                        style: AppTypography.of(
                          context,
                          AppTypography.bodySm,
                          color: c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(height: AppSpacing.xs),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 3),
                    width: 18,
                    height: 18,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.warningLight,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.add_rounded,
                      size: 13,
                      color: c.onWarningContainer,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      items[i],
                      textDirection: contentDirection,
                      style: AppTypography.of(
                        context,
                        AppTypography.bodyMd,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            PressScale(
              child: TextButton.icon(
                key: GeneratedCvScreen.missingInfoEditKey,
                style: TextButton.styleFrom(
                  foregroundColor: c.primaryInk,
                  backgroundColor: c.primaryLight,
                  minimumSize: const Size.fromHeight(AppTouchTarget.min),
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadius.capsuleAll,
                  ),
                ),
                onPressed: onEdit,
                icon: Icon(
                  Icons.edit_outlined,
                  size: 18,
                  color: c.primaryInk,
                ),
                label: Text(
                  l.cvHubMissingInfoEditCta,
                  style: AppTypography.of(
                    context,
                    AppTypography.labelLg,
                    color: c.primaryInk,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AtsNotesCard extends StatelessWidget {
  const _AtsNotesCard({
    required this.notes,
    required this.contentDirection,
  });

  final List<String> notes;
  final TextDirection contentDirection;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    return DecoratedBox(
      key: GeneratedCvScreen.atsNotesKey,
      decoration: BoxDecoration(
        color: c.cardFill,
        borderRadius: AppRadius.cardAll,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  decoration: BoxDecoration(
                    color: c.infoLight,
                    borderRadius: AppRadius.smAll,
                  ),
                  child: Icon(
                    Icons.fact_check_outlined,
                    size: 18,
                    color: c.onInfoContainer,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    l.cvHubAtsNotesTitle,
                    style: AppTypography.of(
                      context,
                      AppTypography.titleSm,
                      color: c.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            for (var i = 0; i < notes.length; i++) ...[
              if (i > 0) const SizedBox(height: AppSpacing.xs),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 3),
                    width: 18,
                    height: 18,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.infoLight,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      size: 12,
                      color: c.onInfoContainer,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      notes[i],
                      textDirection: contentDirection,
                      style: AppTypography.of(
                        context,
                        AppTypography.bodyMd,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _NextStepCard extends StatelessWidget {
  const _NextStepCard({
    super.key,
    required this.icon,
    required this.tone,
    required this.title,
    required this.body,
    required this.onTap,
    this.tag,
  });

  final IconData icon;
  final AppIconBadgeTone tone;
  final String title;
  final String body;
  final String? tag;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    // Borderless grey card; pressing darkens the fill.
    return PressScale(
      child: AppSurfaceCard(
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppIconBadge(
              icon: icon,
              tone: tone,
              size: 50,
              radius: 14,
              softFill: true,
              glyph: Icon3d(
                icon == Icons.fact_check_outlined ||
                        icon == Icons.document_scanner_outlined
                    ? SiratiIcon3d.atsScanner
                    : icon == Icons.work_outline_rounded ||
                            icon == Icons.track_changes_rounded
                        ? SiratiIcon3d.jobMatch
                        : SiratiIcon3d.createCv,
                size: 42,
                fallback: icon,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xxs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        title,
                        style: AppTypography.of(
                          context,
                          AppTypography.titleSm,
                        ),
                      ),
                      if (tag != null)
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: c.primaryLight,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.xs,
                              vertical: 2,
                            ),
                            child: Text(
                              tag!,
                              style: AppTypography.of(
                                context,
                                AppTypography.labelSm,
                                color: c.primaryInk,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    body,
                    style: AppTypography.of(
                      context,
                      AppTypography.bodySm,
                      color: c.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            // chevron_right_rounded has matchTextDirection: Icon mirrors it
            // in RTL itself, so it points to the trailing edge either way.
            Icon(
              Icons.chevron_right_rounded,
              color: c.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
