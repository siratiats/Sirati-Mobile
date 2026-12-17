import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/routing/app_routes.dart';
import 'package:sirati/features/improve_cv/application/improve_cv_controller.dart';
import 'package:sirati/features/improve_cv/domain/improve_cv_session.dart';
import 'package:sirati/features/improve_cv/presentation/widgets/improve_cv_score_banner.dart';
import 'package:sirati/features/improve_cv/presentation/widgets/improve_cv_step_strip.dart';
import 'package:sirati/features/improve_cv/presentation/widgets/improve_cv_suggestion_card.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/premium/premium_ui.dart';
import 'package:sirati/shared/services/screen_security_service.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/app_snack_bar.dart';
import 'package:sirati/shared/widgets/components/glass_app_bar.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/icons/icon_3d.dart';
import 'package:sirati/shared/widgets/lively_icon.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Unified 3-step flow for "حسّن سيرتك" (Improve Your CV):
/// 1. Upload PDF/DOCX/TXT CV with optional target job title.
/// 2. Review & audit baseline -> projected ATS score and checkable before/after
///    suggestion cards (protected by [ScreenCaptureGuard] for free users).
/// 3. Convert approved edits into a Sirati [GeneratedCv] and open
///    `GeneratedCvScreen` directly for template preview & export.
class ImproveCvScreen extends ConsumerStatefulWidget {
  const ImproveCvScreen({
    super.key,
    this.filePickerOverride,
  });

  /// Optional file picker callback for isolated widget tests.
  @visibleForTesting
  final Future<PlatformFile?> Function()? filePickerOverride;

  static const uploadCardKey = ValueKey('improve-cv-upload-card');
  static const targetRoleFieldKey = ValueKey('improve-cv-target-role');
  static const startAuditButtonKey = ValueKey('improve-cv-start-audit');
  static const applyBarKey = ValueKey('improve-cv-apply-bar');
  static const convertButtonKey = ValueKey('improve-cv-convert-button');
  static const docxNoteKey = ValueKey('improve-cv-docx-note');

  @override
  ConsumerState<ImproveCvScreen> createState() => _ImproveCvScreenState();
}

class _ImproveCvScreenState extends ConsumerState<ImproveCvScreen> {
  final _targetRoleController = TextEditingController();
  PlatformFile? _pickedFile;
  bool _picking = false;
  bool _preparingUpload = false;
  bool _openingPremium = false;
  bool _uploadCardPressed = false;

  @override
  void dispose() {
    _targetRoleController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    if (_picking || ref.read(improveCvControllerProvider).uploading) return;
    _picking = true;
    PlatformFile? file;
    try {
      if (widget.filePickerOverride != null) {
        file = await widget.filePickerOverride!();
      } else {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ImproveCvUploadLimits.allowedExtensions,
          withData: kIsWeb,
        );
        if (result != null && result.files.isNotEmpty) {
          file = result.files.single;
        }
      }
    } catch (_) {
      if (mounted) {
        AppSnackBar.error(
          context,
          AppLocalizations.of(context).improveCvGenericError,
        );
      }
      return;
    } finally {
      _picking = false;
    }

    if (!mounted || file == null) return;
    final filePath = kIsWeb ? null : file.path;
    final hasPayload = file.bytes != null ||
        (filePath != null && filePath.trim().isNotEmpty);
    if (!hasPayload) {
      AppSnackBar.error(
        context,
        AppLocalizations.of(context).improveCvGenericError,
      );
      return;
    }

    final effectiveSize = file.bytes != null ? file.bytes!.length : file.size;

    final l = AppLocalizations.of(context);
    switch (ImproveCvUploadRules.validate(name: file.name, size: effectiveSize)) {
      case ImproveCvUploadRejection.tooLarge:
        AppSnackBar.error(context, l.atsFileTooLarge(5));
      case ImproveCvUploadRejection.unsupportedType:
        AppSnackBar.error(context, l.atsUnsupportedFileType);
      case ImproveCvUploadRejection.emptyFile:
        AppSnackBar.error(context, l.atsInputResumeTextRequired);
      case null:
        if (!MotionSettings.reduce(context)) {
          unawaited(HapticFeedback.lightImpact());
        }
        ref.read(improveCvControllerProvider.notifier).clearError();
        setState(() => _pickedFile = file);
    }
  }

  Future<void> _startAudit() async {
    final file = _pickedFile;
    if (file == null ||
        _preparingUpload ||
        ref.read(improveCvControllerProvider).uploading) {
      return;
    }

    _preparingUpload = true;
    final http.MultipartFile multipart;
    try {
      if (file.bytes != null) {
        multipart = http.MultipartFile.fromBytes(
          'resume_file',
          file.bytes!,
          filename: file.name,
        );
      } else if (!kIsWeb && file.path != null && file.path!.trim().isNotEmpty) {
        multipart = await http.MultipartFile.fromPath(
          'resume_file',
          file.path!,
          filename: file.name,
        );
      } else {
        if (mounted) {
          AppSnackBar.error(
            context,
            AppLocalizations.of(context).improveCvGenericError,
          );
        }
        return;
      }
    } catch (_) {
      if (mounted) {
        AppSnackBar.error(
          context,
          AppLocalizations.of(context).improveCvGenericError,
        );
      }
      return;
    } finally {
      _preparingUpload = false;
    }

    if (!mounted) return;
    final ok = await ref.read(improveCvControllerProvider.notifier).startSession(
          resumeFile: multipart,
          targetJobTitle: _targetRoleController.text,
        );
    if (!mounted) return;
    if (ok) {
      final session = ref.read(improveCvControllerProvider).session;
      if (session != null && !session.cached) {
        refreshUsageIfFree(ref);
      }
      return;
    }
    final err = ref.read(improveCvControllerProvider).error;
    if (err != null &&
        PremiumPromptSheet.handle(
          context,
          err,
          onUnlocked: () {
            if (mounted) unawaited(_startAudit());
          },
        )) {
      ref.read(improveCvControllerProvider.notifier).clearError();
    }
  }

  Future<void> _openPremiumAndRefresh() async {
    final state = ref.read(improveCvControllerProvider);
    if (_openingPremium || state.applying || state.refreshing) return;
    _openingPremium = true;
    try {
      final unlocked = await openPremium(context);
      if (!mounted) return;
      if (unlocked) {
        await ref.read(improveCvControllerProvider.notifier).refreshSession();
      }
    } finally {
      _openingPremium = false;
    }
  }

  Future<void> _convertAndPreview() async {
    final result = await ref
        .read(improveCvControllerProvider.notifier)
        .applySelected();
    if (!mounted) return;
    if (result == null) {
      final err = ref.read(improveCvControllerProvider).error;
      if (err != null) {
        final handled = PremiumPromptSheet.handle(
          context,
          err,
          onUnlocked: () {
            if (!mounted) return;
            unawaited(() async {
              await ref
                  .read(improveCvControllerProvider.notifier)
                  .refreshSession();
              if (mounted) await _convertAndPreview();
            }());
          },
        );
        if (handled) {
          ref.read(improveCvControllerProvider.notifier).clearError();
        } else {
          AppSnackBar.error(context, _errorMessage(context, err));
        }
      }
      return;
    }

    refreshUsageIfFree(ref);
    await Navigator.of(context).pushNamed(
      AppRoutes.cv(result.generatedCv.id),
      arguments: result.generatedCv,
    );
  }

  String _errorMessage(BuildContext context, Object error) {
    final l = AppLocalizations.of(context);
    if (error is ApiException) {
      if (error.code == 'SCANNED_OR_UNREADABLE_PDF') {
        return l.improveCvScannedPdfError;
      }
      if (error.code == 'NOT_A_RESUME') {
        return l.improveCvNotResumeError;
      }
      if (error.displayMessage.trim().isNotEmpty) {
        return error.displayMessage;
      }
    }
    return l.improveCvGenericError;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    final state = ref.watch(improveCvControllerProvider);
    final session = state.session;
    final inReview = state.step == ImproveCvStep.review && session != null;

    final body = inReview
        ? ScreenCaptureGuard(
            enabled: !session.isPremium,
            child: _ReviewBody(
              state: state,
              session: session,
              onToggle: (key) => ref
                  .read(improveCvControllerProvider.notifier)
                  .toggleSuggestion(key),
              onConfirmFact: (key, confirmed) => ref
                  .read(improveCvControllerProvider.notifier)
                  .setFactConfirmed(key, confirmed),
              onUnlockPremium: _openPremiumAndRefresh,
              errorMessage: state.error != null
                  ? _errorMessage(context, state.error!)
                  : null,
            ),
          )
        : _UploadBody(
            pickedFile: _pickedFile,
            uploading: state.uploading,
            pressed: _uploadCardPressed,
            onPressedChanged: (v) => setState(() => _uploadCardPressed = v),
            targetRoleController: _targetRoleController,
            onPickFile: _pickFile,
            onStartAudit: _startAudit,
            errorMessage: state.error != null
                ? _errorMessage(context, state.error!)
                : null,
          );

    return PopScope(
      canPop: !inReview && !state.applying,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || state.applying) return;
        if (inReview) {
          ref.read(improveCvControllerProvider.notifier).backToUpload();
        }
      },
      child: Scaffold(
        backgroundColor: c.pageBackground,
        appBar: GlassAppBar(
          title: Text(l.improveCvTitle),
          leading: inReview
              ? IconButton(
                  icon: const BackButtonIcon(),
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: state.applying
                      ? null
                      : () => ref
                          .read(improveCvControllerProvider.notifier)
                          .backToUpload(),
                )
              : null,
        ),
        body: PageSurface(
          kind: PageSurfaceKind.plain,
          child: body,
        ),
        bottomNavigationBar: inReview
            ? _DockedApplyBar(
                state: state,
                onConvert: _convertAndPreview,
              )
            : null,
      ),
    );
  }
}

class _UploadBody extends StatelessWidget {
  const _UploadBody({
    required this.pickedFile,
    required this.uploading,
    required this.pressed,
    required this.onPressedChanged,
    required this.targetRoleController,
    required this.onPickFile,
    required this.onStartAudit,
    this.errorMessage,
  });

  final PlatformFile? pickedFile;
  final bool uploading;
  final bool pressed;
  final ValueChanged<bool> onPressedChanged;
  final TextEditingController targetRoleController;
  final VoidCallback onPickFile;
  final VoidCallback onStartAudit;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l = AppLocalizations.of(context);
    final reduce = MotionSettings.reduce(context);
    final hasFile = pickedFile != null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      children: [
        MotionReveal(
          order: 0,
          child: Column(
            children: [
              Icon3d(
                SiratiIcon3d.improveCv,
                size: 76,
                ambientGlow: c.primary,
                fallback: Icons.auto_fix_high_rounded,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                l.improveCvTitle,
                textAlign: TextAlign.center,
                style: AppTypography.of(
                  context,
                  AppTypography.titleLg,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                l.improveCvSubtitle,
                textAlign: TextAlign.center,
                style: AppTypography.of(
                  context,
                  AppTypography.bodyMd,
                  color: c.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        const MotionReveal(
          order: 1,
          child: ImproveCvStepStrip(activeStepIndex: 0),
        ),
        const SizedBox(height: AppSpacing.md),
        MotionReveal(
          order: 2,
          child: AnimatedContainer(
            duration: reduce ? Duration.zero : MotionDurations.fast,
            decoration: BoxDecoration(
              color: PageSurface.fillOf(context),
              borderRadius: AppRadius.cardAll,
              border: Border.all(
                color: hasFile ? c.primaryInk : c.borderStrong,
                width: hasFile ? 2 : 1.5,
              ),
            ),
            child: Material(
              type: MaterialType.transparency,
              borderRadius: AppRadius.cardAll,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: ImproveCvScreen.uploadCardKey,
                onTap: uploading ? null : onPickFile,
                onHighlightChanged: onPressedChanged,
                child: IconPressHost(
                  pressed: pressed,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      children: [
                        Icon3d(
                          hasFile
                              ? SiratiIcon3d.createCv
                              : SiratiIcon3d.atsScanner,
                          size: 48,
                          ambientGlow: c.primary,
                          fallback: hasFile
                              ? Icons.description_rounded
                              : Icons.upload_file_rounded,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          hasFile ? pickedFile!.name : l.improveCvUploadTitle,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.of(
                            context,
                            AppTypography.titleSm,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xxs),
                        Text(
                          l.improveCvUploadHint,
                          textAlign: TextAlign.center,
                          style: AppTypography.of(
                            context,
                            AppTypography.bodySm,
                            color: c.textSecondary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        OutlinedButton.icon(
                          onPressed: uploading ? null : onPickFile,
                          icon: Icon(
                            hasFile
                                ? Icons.swap_horiz_rounded
                                : Icons.folder_open_rounded,
                          ),
                          label: Text(
                            hasFile
                                ? l.improveCvChangeFile
                                : l.improveCvPickFile,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        DecoratedBox(
          key: ImproveCvScreen.docxNoteKey,
          decoration: BoxDecoration(
            color: c.infoLight,
            borderRadius: AppRadius.mdAll,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: ExcludeSemantics(
                    child: Icon(
                      Icons.tips_and_updates_outlined,
                      size: 18,
                      color: c.onInfoContainer,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    l.improveCvDocxNote,
                    style: AppTypography.of(
                      context,
                      AppTypography.bodySm,
                      color: c.onInfoContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          key: ImproveCvScreen.targetRoleFieldKey,
          controller: targetRoleController,
          enabled: !uploading,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText: l.improveCvTargetRoleLabel,
            hintText: l.improveCvTargetRoleHint,
          ),
        ),
        if (errorMessage != null) ...[
          const SizedBox(height: AppSpacing.md),
          DecoratedBox(
            decoration: BoxDecoration(
              color: c.errorLight,
              borderRadius: AppRadius.mdAll,
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: ExcludeSemantics(
                      child: Icon(
                        Icons.error_outline_rounded,
                        size: 18,
                        color: c.onErrorContainer,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      errorMessage!,
                      style: AppTypography.of(
                        context,
                        AppTypography.bodySm,
                        color: c.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        PressScale(
          child: FilledButton.icon(
            key: ImproveCvScreen.startAuditButtonKey,
            onPressed: hasFile && !uploading ? onStartAudit : null,
            icon: uploading
                ? SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: c.onPrimary,
                    ),
                  )
                : const Icon(Icons.auto_fix_high_rounded),
            label: Text(
              uploading ? l.improveCvAuditing : l.improveCvStartAudit,
            ),
          ),
        ),
      ],
    );
  }
}

class _ReviewBody extends StatelessWidget {
  const _ReviewBody({
    required this.state,
    required this.session,
    required this.onToggle,
    required this.onConfirmFact,
    required this.onUnlockPremium,
    this.errorMessage,
  });

  final ImproveCvState state;
  final ImproveCvSession session;
  final ValueChanged<String> onToggle;
  final void Function(String key, bool confirmed) onConfirmFact;
  final VoidCallback onUnlockPremium;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l = AppLocalizations.of(context);
    final reduce = MotionSettings.reduce(context);
    final unlocked = session.unlockedSuggestions;
    final lockedTitles =
        session.lockedSuggestions.map((s) => s.title).toList(growable: false);

    final suggestionsColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < unlocked.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpacing.sm),
          MotionReveal(
            order: i + 1,
            child: ImproveCvSuggestionCard(
              suggestion: unlocked[i],
              selected: state.selectedKeys.contains(unlocked[i].key),
              factConfirmed: state.confirmedFactKeys.contains(unlocked[i].key),
              enabled: !state.applying && !state.refreshing,
              onToggle: () => onToggle(unlocked[i].key),
              onConfirmFact: (v) => onConfirmFact(unlocked[i].key, v),
            ),
          ),
        ],
        if (!session.isPremium && session.lockedCount > 0) ...[
          const SizedBox(height: AppSpacing.md),
          ImproveCvLockedTeaserCard(
            lockedCount: session.lockedCount,
            lockedTitles: lockedTitles,
            onUnlockTap: onUnlockPremium,
          ),
        ],
      ],
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      children: [
        const ImproveCvStepStrip(activeStepIndex: 1),
        const SizedBox(height: AppSpacing.md),
        ImproveCvScoreBanner(
          baselineScore: session.baselineScore,
          projectedScore: state.projectedScore,
          delta: state.projectedDelta,
          filename: session.originalFilename,
        ),
        const SizedBox(height: AppSpacing.md),
        if (errorMessage != null) ...[
          DecoratedBox(
            decoration: BoxDecoration(
              color: c.errorLight,
              borderRadius: AppRadius.mdAll,
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Text(
                errorMessage!,
                style: AppTypography.of(
                  context,
                  AppTypography.bodySm,
                  color: c.onErrorContainer,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        DecoratedBox(
          decoration: BoxDecoration(
            color: PageSurface.fillOf(context),
            borderRadius: AppRadius.cardAll,
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l.improveCvSuggestionsHeading,
                  style: AppTypography.of(
                    context,
                    AppTypography.titleMd,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  l.improveCvSuggestionsHint,
                  style: AppTypography.of(
                    context,
                    AppTypography.bodySm,
                    color: c.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (reduce)
          suggestionsColumn
        else
          AnimatedSize(
            duration: MotionDurations.medium,
            curve: MotionCurves.enter,
            alignment: AlignmentDirectional.topCenter,
            child: suggestionsColumn,
          ),
      ],
    );
  }
}

class _DockedApplyBar extends StatelessWidget {
  const _DockedApplyBar({
    required this.state,
    required this.onConvert,
  });

  final ImproveCvState state;
  final VoidCallback onConvert;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l = AppLocalizations.of(context);
    final count = state.selectedCount;
    final label = state.applying
        ? l.improveCvConverting
        : (count > 0
            ? l.improveCvConvertCta(count)
            : l.improveCvConvertNoEditsCta);

    return GlassSurface(
      key: ImproveCvScreen.applyBarKey,
      strength: 1,
      borderRadius: BorderRadius.zero,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: PressScale(
            child: FilledButton.icon(
              key: ImproveCvScreen.convertButtonKey,
              onPressed: state.applying || state.refreshing ? null : onConvert,
              icon: state.applying
                  ? SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: c.onPrimary,
                      ),
                    )
                  : const Icon(Icons.style_rounded),
              label: Text(label),
            ),
          ),
        ),
      ),
    );
  }
}
