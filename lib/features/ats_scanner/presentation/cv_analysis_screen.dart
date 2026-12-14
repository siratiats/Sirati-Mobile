import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:sirati/core/network/analytics_service.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/routing/fade_through_page_route.dart';
import 'package:sirati/core/utils/ai_error_message.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/core/utils/idempotency_key.dart';
import 'package:sirati/features/ats_scanner/application/last_scan_scores.dart';
import 'package:sirati/features/ats_scanner/application/saved_analysis_cvs.dart';
import 'package:sirati/features/ats_scanner/domain/analysis_draft.dart';
import 'package:sirati/features/ats_scanner/presentation/analysis_result_screen.dart';
import 'package:sirati/features/ats_scanner/presentation/cv_analysis/analysis_form_sections.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/ai_status.dart';
import 'package:sirati/shared/models/generated_cv.dart';
import 'package:sirati/shared/premium/premium_ui.dart';
import 'package:sirati/shared/services/cv_api_service_provider.dart';
import 'package:sirati/shared/services/notification_engagement_service.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/app_snack_bar.dart';
import 'package:sirati/shared/widgets/components/glass_app_bar.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/form_reveal.dart';
import 'package:sirati/shared/widgets/loading/ai_progress_overlay.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/submit_button.dart';

/// Polling waits while the app is not in the foreground; background time
/// doesn't count toward the poll timeout.
bool pausesPolling(AppLifecycleState state) =>
    state == AppLifecycleState.paused ||
    state == AppLifecycleState.hidden ||
    state == AppLifecycleState.detached;

enum AnalysisCvSource { upload, paste }

class CvAnalysisScreen extends ConsumerStatefulWidget {
  const CvAnalysisScreen({
    super.key,
    this.initialCvId,
    this.initialMarkdown,
    this.initialJobTitle,
    this.initialJobDescription,
    this.initialSource = AnalysisCvSource.upload,
  });

  final int? initialCvId;

  /// Text prefilled into the paste tab (e.g. from the CV hub).
  final String? initialMarkdown;

  /// Prefill for the target job title / description (e.g. from the CV hub).
  final String? initialJobTitle;
  final String? initialJobDescription;

  /// The check on the chosen CV source.
  static const selectedSourceCheckKey = ValueKey('ats-source-selected-check');

  /// Frosted Liquid Glass container for the PDF/TXT upload dropzone.
  static const dropzoneGlassKey = ValueKey('ats-upload-dropzone-glass');

  /// Source tab selected on open (defaults to [AnalysisCvSource.upload];
  /// switches to [AnalysisCvSource.paste] when resume text is prefilled).
  final AnalysisCvSource initialSource;

  @override
  ConsumerState<CvAnalysisScreen> createState() => _CvAnalysisScreenState();
}

class _CvAnalysisScreenState extends ConsumerState<CvAnalysisScreen>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  final _resumeTextController = TextEditingController();
  final _jobTitleController = TextEditingController();
  final _jobDescriptionController = TextEditingController();
  final _keys = IdempotencyKeyRing(newIdempotencyKey);
  PlatformFile? _uploadedFile;
  bool _isLoading = false;
  bool _submitted = false;
  late AnalysisCvSource _source;
  bool _didPrefillFromCvId = false;

  /// Bumped on each submit/cancel so a late AI response cannot apply.
  int _aiRequestGen = 0;
  bool _pollingPaused = false;

  @override
  void initState() {
    super.initState();
    _jobTitleController.text = widget.initialJobTitle?.trim() ?? '';
    _jobDescriptionController.text = widget.initialJobDescription?.trim() ?? '';
    final prefill = widget.initialMarkdown?.trim() ?? '';
    if (prefill.isNotEmpty) {
      _resumeTextController.text = prefill;
      _source = AnalysisCvSource.paste;
      _didPrefillFromCvId = true;
    } else {
      _source = widget.initialSource;
    }
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _pollingPaused = pausesPolling(state);
  }

  @override
  void dispose() {
    _aiRequestGen++;
    WidgetsBinding.instance.removeObserver(this);
    _resumeTextController.dispose();
    _jobTitleController.dispose();
    _jobDescriptionController.dispose();
    super.dispose();
  }

  void _applyPrefillCv(AsyncValue<GeneratedCv> value) {
    if (_didPrefillFromCvId) return;
    if (_uploadedFile != null) {
      _didPrefillFromCvId = true;
      return;
    }
    if (value.hasError) {
      _didPrefillFromCvId = true;
      return;
    }
    final cv = value.value;
    if (cv == null) return;
    _didPrefillFromCvId = true;
    final text = cv.resumeText.trim();
    if (text.isEmpty) return;
    setState(() {
      if (_resumeTextController.text.trim().isEmpty) {
        _resumeTextController.text = text;
      }
      _source = AnalysisCvSource.paste;
    });
  }

  AnalysisDraft get _draft => AnalysisDraft(
        jobTitle: _jobTitleController.text,
        jobDescription: _jobDescriptionController.text,
        resumeText:
            _source == AnalysisCvSource.paste ? _resumeTextController.text : '',
        fileName:
            _source == AnalysisCvSource.upload ? _uploadedFile?.name : null,
        fileSize:
            _source == AnalysisCvSource.upload ? _uploadedFile?.size : null,
      );

  bool _isPicking = false;

  Future<void> _pickFile() async {
    if (_isPicking || _isLoading) return;
    _isPicking = true;
    FilePickerResult? result;
    try {
      result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: AnalysisLimits.allowedExtensions,
        // Stream from disk on mobile instead of buffering up to 40MB+ in RAM
        // before size validation runs.
        withData: kIsWeb,
      );
    } on PlatformException {
      if (mounted) {
        AppSnackBar.error(
          context,
          AppLocalizations.of(context).atsAnalyzeUnexpectedError,
        );
      }
      return;
    } finally {
      _isPicking = false;
    }
    if (!mounted || result == null || result.files.isEmpty) return;

    final file = result.files.single;
    final filePath = kIsWeb ? null : file.path;
    final hasPayload = file.bytes != null ||
        (filePath != null && filePath.trim().isNotEmpty);
    if (!hasPayload) {
      AppSnackBar.error(
        context,
        AppLocalizations.of(context).atsAnalyzeUnexpectedError,
      );
      return;
    }

    // Some mobile cloud document providers (Google Drive / iCloud) omit
    // OpenableColumns.SIZE and report `file.size == 0` for valid non-empty
    // files when `withData: false`; only reject 0-byte files when bytes are
    // known empty (e.g. Web) or explicitly confirmed empty.
    final effectiveSize = file.bytes != null
        ? file.bytes!.length
        : (file.size == 0 && filePath != null ? 1 : file.size);

    switch (AnalysisRules.upload(name: file.name, size: effectiveSize)) {
      case UploadRejection.tooLarge:
        AppSnackBar.error(
          context,
          AppLocalizations.of(context)
              .atsFileTooLarge(AnalysisLimits.maxUploadBytes ~/ (1024 * 1024)),
        );
      case UploadRejection.unsupportedType:
        AppSnackBar.error(
          context,
          AppLocalizations.of(context).atsUnsupportedFileType,
        );
      case UploadRejection.emptyFile:
        AppSnackBar.error(
          context,
          AppLocalizations.of(context).atsInputResumeTextRequired,
        );
      case null:
        unawaited(HapticFeedback.lightImpact());
        setState(() {
          _uploadedFile = file;
          _didPrefillFromCvId = true;
        });
    }
  }

  Future<void> _submit() async {
    // A snackbar Retry can outlive this form.
    if (_isLoading || !mounted) return;
    final english = AppLocale.isEnglish(context);
    setState(() => _submitted = true);
    if (!validateAndReveal(_formKey)) {
      unawaited(HapticFeedback.selectionClick());
      return;
    }
    final draft = _draft;
    if (!draft.hasResume) {
      AppSnackBar.error(
        context,
        AppLocalizations.of(context).atsInputResumeTextRequired,
      );
      return;
    }
    final api = ref.read(cvApiServiceProvider);
    // The last score of this CV for this job, read while the scan runs so
    // the result never waits on storage. Unknown if not read in time.
    final memoryKey = LastScanScores.keyFor(
      savedCvId: _source == AnalysisCvSource.paste ? widget.initialCvId : null,
      fileName: draft.fileName,
      jobTitle: draft.jobTitle,
    );
    final previousRead =
        memoryKey == null ? null : LastScanScores.read(memoryKey);
    int? previousScore;
    unawaited(previousRead?.then((value) => previousScore = value));
    final requestId = ++_aiRequestGen;
    final idempotencyKey = _keys.keyFor(draft);
    setState(() => _isLoading = true);
    final startedAt = DateTime.now();
    unawaited(AnalyticsService.logAnalysisStarted());

    final progress = await AiProgressOverlay.show(
      context,
      kind: AiProgressKind.analysis,
      english: english,
      onCancelled: () {
        if (_aiRequestGen == requestId) _aiRequestGen++;
        if (!mounted) return;
        setState(() => _isLoading = false);
        AppSnackBar.info(context, AppLocalizations.of(context).atsCancelled);
      },
    );
    bool stale() =>
        !mounted || progress.isCancelled || requestId != _aiRequestGen;

    try {
      final resumeFile = await _multipartFile();
      if (stale()) return;

      var analysis = await api.submitAnalysis(
        targetJobTitle: draft.jobTitle.trim(),
        jobDescription: draft.jobDescription,
        resumeText: draft.resumeText,
        resumeFile: resumeFile,
        idempotencyKey: idempotencyKey,
      );
      progress.setPhase(AiProgressPhase.fromAiStatus(analysis.aiStatus));

      final poll = await api.pollAnalysis(
        analysis,
        isCancelled: () =>
            !mounted || progress.isCancelled || requestId != _aiRequestGen,
        isPaused: () => _pollingPaused,
        onProgress: (value) =>
            progress.setPhase(AiProgressPhase.fromAiStatus(value.aiStatus)),
      );
      analysis = poll.value;
      if (poll.cancelled || stale()) return;

      // The server has a result for this draft; an identical resubmit is
      // now a new analysis.
      _keys.consume();
      refreshUsageIfFree(ref);
      // Remember this score for the next rescan (after the read, so the
      // read never sees it). A timed out result may be incomplete, so it is
      // neither compared nor kept.
      final comparable = analysis.hasScore && !poll.timedOut;
      if (memoryKey != null && previousRead != null && comparable) {
        final score = analysis.scoreTotal;
        unawaited(previousRead.then(
          (_) => LastScanScores.write(memoryKey, score),
        ));
      }
      unawaited(
        AnalyticsService.logAnalysisCompleted(
          // Bucketed by the service — never the exact score.
          score: analysis.scoreTotal,
          durationMs: DateTime.now().difference(startedAt).inMilliseconds,
        ),
      );
      final aiFailed = analysis.aiStatus == AiStatus.failed;
      if (!poll.timedOut && !aiFailed) await progress.complete();
      // The overlay stays until the result is in place (curtain lift).
      if (!mounted || stale()) {
        await progress.dismiss();
        return;
      }

      if (poll.timedOut) {
        AppSnackBar.warning(
          context,
          AppLocalizations.of(context).atsAiStillWorkingAnalysis,
        );
      } else if (aiFailed) {
        AppSnackBar.error(
          context,
          AiErrorMessage.suggestionsFailed(
              analysis.aiError, AppLocalizations.of(context)),
          actionLabel: AppLocalizations.of(context).retry,
          onAction: () => unawaited(_submit()),
        );
      }
      unawaited(HapticFeedback.lightImpact());
      unawaited(
        NotificationEngagementService.instance.reportConversion(
          'analysis_completed',
        ),
      );
      final warning = analysis.classificationWarning;
      if (warning != null) {
        AppSnackBar.warning(
          context,
          english
              ? 'This file may not be a resume. Analysis results may not be accurate.'
              : warning,
        );
      }
      unawaited(
        progress.handOff(
          Navigator.of(context),
          FadeThroughPageRoute<void>(
            builder: (_) => AnalysisResultScreen(
              analysis: analysis,
              justScanned: true,
              previousScore: comparable ? previousScore : null,
            ),
          ),
        ),
      );
    } on ApiException catch (exception) {
      if (progress.isCancelled || requestId != _aiRequestGen) return;
      unawaited(
        AnalyticsService.logAnalysisFailed(errorType: exception.type.name),
      );
      // Close the overlay first so a Premium prompt opens above the form.
      await progress.dismiss();
      if (!mounted) return;
      if (exception.statusCode == 422 &&
          exception.errors.containsKey('resume_file')) {
        AppSnackBar.error(
          context,
          exception.displayMessage,
          actionLabel: AppLocalizations.of(context).atsInputPasteText,
          onAction: () {
            if (!mounted) return;
            setState(() => _source = AnalysisCvSource.paste);
          },
        );
      } else {
        AppSnackBar.fromException(
          context,
          exception,
          onRetry: () => unawaited(_submit()),
          retryLabel: AppLocalizations.of(context).retry,
        );
      }
    } catch (_) {
      if (progress.isCancelled || requestId != _aiRequestGen) return;
      unawaited(AnalyticsService.logAnalysisFailed(errorType: 'unknown'));
      await progress.dismiss();
      if (mounted) {
        AppSnackBar.error(
          context,
          AppLocalizations.of(context).atsAnalyzeUnexpectedError,
        );
      }
    } finally {
      await progress.dismiss();
      if (mounted && requestId == _aiRequestGen && !progress.isCancelled) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<http.MultipartFile?> _multipartFile() async {
    final file = _source == AnalysisCvSource.upload ? _uploadedFile : null;
    if (file == null) return null;
    final bytes = file.bytes;
    if (bytes != null) {
      return http.MultipartFile.fromBytes(
        'resume_file',
        bytes,
        filename: file.name,
      );
    }
    if (kIsWeb) return null;
    final path = file.path;
    if (path != null) {
      return http.MultipartFile.fromPath(
        'resume_file',
        path,
        filename: file.name,
      );
    }
    return null;
  }

  AutovalidateMode get _autovalidate => _submitted
      ? AutovalidateMode.onUserInteraction
      : AutovalidateMode.disabled;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    final needsPrefillFromCvId = widget.initialCvId != null &&
        widget.initialMarkdown?.trim().isNotEmpty != true &&
        !_didPrefillFromCvId;
    if (needsPrefillFromCvId) {
      final cvId = widget.initialCvId!;
      ref.listen<AsyncValue<GeneratedCv>>(
        analysisSavedCvProvider(cvId),
        (_, next) => _applyPrefillCv(next),
      );
      final prefill = ref.watch(analysisSavedCvProvider(cvId));
      if (prefill.hasValue) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_didPrefillFromCvId) {
            _applyPrefillCv(prefill);
          }
        });
      }
    }
    final file = _uploadedFile;
    // Themed filled fields: on the grouped page they are the white rows.
    InputDecoration decoration(String hint) => InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: c.textSecondary),
        );
    // A grouped section: its title sits on the page above the controls,
    // which carry their own fill (no card around them, so a field never
    // sits on a fill of its own colour).
    Widget section(String title, Widget child) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 4),
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: TextStyle(
                      fontWeight: FontWeight.w700, color: c.textPrimary),
                ),
              ),
            ),
            const SizedBox(height: 8),
            child,
          ],
        );

    final toolbarHeight =
        56 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 2).toDouble();
    final topInset = MediaQuery.paddingOf(context).top + toolbarHeight;

    return GroupedSurface(
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: GlassAppBar(
          toolbarHeight: toolbarHeight,
          title: Text(l.atsInputTitle),
        ),
        bottomNavigationBar: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: SubmitButton(
                key: const ValueKey('ats-input-docked-analyze'),
                label: l.atsInputAnalyze,
                loadingLabel: l.atsInputAnalyzing,
                isLoading: _isLoading,
                icon: Icons.analytics_outlined,
                onPressed: () => unawaited(_submit()),
              ),
            ),
          ),
        ),
        body: Form(
          key: _formKey,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(16, topInset + 20, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l.atsInputIntroduction,
                  style: TextStyle(color: c.textSecondary),
                ),
                const SizedBox(height: 20),
                section(
                  l.atsInputCvSource,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final reduce = MotionSettings.reduce(context);
                          final stacked =
                              MediaQuery.textScalerOf(context).scale(14) > 21;
                          final buttons = [
                            for (final source in AnalysisCvSource.values)
                              Semantics(
                                selected: _source == source,
                                child: PressScale(
                                  enabled: !_isLoading,
                                  // Filled capsules like the theme's chips: the
                                  // chosen one is the teal tint with a check,
                                  // so the choice never rests on colour alone.
                                  child: OutlinedButton(
                                    key: ValueKey(source),
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(48, 48),
                                      backgroundColor: _source == source
                                          ? c.primaryLight
                                          : PageSurface.fillOf(context),
                                      foregroundColor: _source == source
                                          ? c.primaryInk
                                          : c.textSecondary,
                                      side: BorderSide.none,
                                      shape: const StadiumBorder(),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 12,
                                      ),
                                    ).copyWith(
                                      animationDuration: reduce
                                          ? Duration.zero
                                          : MotionDurations.medium,
                                      splashFactory: reduce
                                          ? NoSplash.splashFactory
                                          : null,
                                    ),
                                    onPressed: _isLoading
                                        ? null
                                        : () =>
                                            setState(() => _source = source),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (_source == source) ...[
                                          Icon(
                                            Icons.check_rounded,
                                            key: CvAnalysisScreen
                                                .selectedSourceCheckKey,
                                            size: 18,
                                            color: c.primaryInk,
                                          ),
                                          const SizedBox(width: 6),
                                        ],
                                        Flexible(
                                          child: Text(
                                            switch (source) {
                                              AnalysisCvSource.upload =>
                                                l.atsInputUploadFile,
                                              AnalysisCvSource.paste =>
                                                l.atsInputPasteText,
                                            },
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ];
                          return stacked
                              ? Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: buttons,
                                )
                              : Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (var i = 0;
                                        i < buttons.length;
                                        i++) ...[
                                      if (i > 0) const SizedBox(width: 6),
                                      Expanded(child: buttons[i]),
                                    ],
                                  ],
                                );
                        },
                      ),
                      const SizedBox(height: 16),
                      MotionExpandSlot(
                        alignment: AlignmentDirectional.topStart,
                        child: _source == AnalysisCvSource.upload
                            ? PressScale(
                                key: const ValueKey('ats-source-upload'),
                                enabled: !_isLoading && file == null,
                                child: GlassSurface(
                                  key: CvAnalysisScreen.dropzoneGlassKey,
                                  borderRadius: AppRadius.cardAll,
                                  elevated: true,
                                  showBorder: true,
                                  child: MotionMorph(
                                    morphKey: file == null
                                        ? 'upload-empty'
                                        : 'upload-ready-${file.name}-${file.size}',
                                    pop: false,
                                    child: file == null
                                        ? UploadDropZone(
                                            key: const ValueKey(
                                                'ats-source-upload-drop'),
                                            onTap: () => unawaited(_pickFile()),
                                          )
                                        : SelectedFileTile(
                                            key: ValueKey(
                                              'ats-source-upload-file-${file.name}',
                                            ),
                                            fileName: file.name,
                                            fileSizeBytes: file.size,
                                            onRemove: () => setState(
                                                () => _uploadedFile = null),
                                          ),
                                  ),
                                ),
                              )
                            : Column(
                                key: const ValueKey('ats-source-paste'),
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  TextFormField(
                                    key: const ValueKey(
                                        'ats-input-resume-text'),
                                    controller: _resumeTextController,
                                    minLines: 6,
                                    maxLines: 14,
                                    autovalidateMode: _autovalidate,
                                    decoration:
                                        decoration(l.atsInputResumeTextHint),
                                    onChanged: (_) => setState(() {}),
                                    validator: (v) {
                                      if (_source != AnalysisCvSource.paste) {
                                        return null;
                                      }
                                      if (v?.trim().isEmpty ?? true) {
                                        return l.atsInputResumeTextRequired;
                                      }
                                      if (AnalysisRules.resumeText(v) ==
                                          AnalysisFieldError.tooLong) {
                                        return l.atsInputJobDescriptionTooLong(
                                          AnalysisLimits.resumeTextMax,
                                        );
                                      }
                                      return null;
                                    },
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                section(
                  l.atsInputJobTitle,
                  TextFormField(
                    key: const ValueKey('ats-input-job-title'),
                    controller: _jobTitleController,
                    autovalidateMode: _autovalidate,
                    textInputAction: TextInputAction.next,
                    decoration: decoration(l.atsInputJobTitleHint),
                    validator: (v) => switch (AnalysisRules.jobTitle(v)) {
                      AnalysisFieldError.required => l.atsInputJobTitleRequired,
                      AnalysisFieldError.tooLong => l.atsInputJobTitleTooLong(
                          AnalysisLimits.jobTitleMax,
                        ),
                      null => null,
                    },
                  ),
                ),
                const SizedBox(height: 16),
                section(
                  l.atsInputJobDescription,
                  Column(
                    children: [
                      TextFormField(
                        key: const ValueKey('ats-input-job-description'),
                        controller: _jobDescriptionController,
                        minLines: 5,
                        maxLines: null,
                        autovalidateMode: _autovalidate,
                        decoration: decoration(l.atsInputJobDescriptionHint),
                        onChanged: (_) => setState(() {}),
                        validator: (v) =>
                            AnalysisRules.jobDescription(v) == null
                                ? null
                                : l.atsInputJobDescriptionTooLong(
                                    AnalysisLimits.jobDescriptionMax,
                                  ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Text(
                          '${_jobDescriptionController.text.length} / ${AnalysisLimits.jobDescriptionMax}',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(color: c.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const SizedBox(height: 12),
                Text(
                  l.atsInputPrivacy,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
