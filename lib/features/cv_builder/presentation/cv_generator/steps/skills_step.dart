import 'package:flutter/material.dart';
import 'package:sirati/features/cv_builder/domain/cv_form_data.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/wizard_widgets.dart';
import 'package:sirati/features/cv_builder/presentation/widgets/language_entries_field.dart';
import 'package:sirati/features/cv_builder/presentation/widgets/skill_chips_selector.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/job_title.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/ai_cv_field.dart';
import 'package:sirati/shared/widgets/form_fields.dart';

/// Step 2: core skills (chip picker) and professional summary.
class SkillsStep extends StatelessWidget {
  const SkillsStep({
    super.key,
    required this.props,
    required this.jobTitles,
    this.language = 'ar',
    this.skillChipsKey,
    this.summaryPreviewText,
    this.onAcceptSummaryPreview,
    this.onRejectSummaryPreview,
    this.onUndoSummary,
    this.canUndoSummary = false,
  });

  final WizardStepProps props;
  final List<JobTitle> jobTitles;
  final String language;
  final GlobalKey<SkillChipsSelectorState>? skillChipsKey;
  final String? summaryPreviewText;
  final VoidCallback? onAcceptSummaryPreview;
  final VoidCallback? onRejectSummaryPreview;
  final VoidCallback? onUndoSummary;
  final bool canUndoSummary;

  @override
  Widget build(BuildContext context) {
    final english = props.english;
    final l10n = AppLocalizations.of(context);
    final f = props.fields;

    return WizardStepForm(
      props: props,
      title: l10n.cvSkillsStepTitle,
      icon: Icons.psychology_rounded,
      children: [
        FieldGroup(
          label: l10n.cvSkillsCore,
          // One editor for skills: the chips own the text the AI enhances,
          // so a second raw field would only show the same list twice.
          child: AiEnhancedBeatFrame(
            beat: props.enhanceBeats['skills'] ?? 0,
            child: AiCvField(
              field: 'skills',
              controller: f.skills,
              english: english,
              isLoading: props.isEnhancing('skills'),
              helperText: l10n.cvSkillsHelper,
              result: props.fieldResults['skills'],
              onEnhance: () => props.onEnhance('skills'),
              onDismissResult: () => props.onDismissResult('skills'),
              child: FormField<String>(
                validator: (_) =>
                    f.skills.text.trim().isEmpty ? l10n.cvSkillsRequired : null,
                builder: (state) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkillChipsSelector(
                      key: skillChipsKey,
                      controller: f.skills,
                      targetJobTitle: f.jobTitle.text,
                      english: english,
                      allJobTitles: jobTitles,
                      enabled: !props.isEnhancing('skills'),
                      onChanged: () => state.didChange(f.skills.text),
                    ),
                    if (state.hasError) ...[
                      const SizedBox(height: 6),
                      Text(
                        state.errorText!,
                        style: AppFormStyles.errorTextStyle(context.sirati),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        WizardSection(children: [
          FieldGroup(
            label: l10n.cvPersonalLanguagesLabel,
            child: LanguageEntriesField(
              controller: f.languages,
              cvEnglish: language == 'en',
              fieldKey: const Key('personal-languages-field'),
            ),
          ),
        ]),
        const SizedBox(height: 18),
        WizardSection(children: [
          FieldGroup(
            label: l10n.cvSummaryLabel,
            child: AiEnhancedBeatFrame(
              beat: props.enhanceBeats['summary'] ?? 0,
              child: AiCvField(
                field: 'summary',
                controller: f.summary,
                english: english,
                isLoading: props.isEnhancing('summary'),
                helperText: l10n.cvSummaryHelper,
                result: props.fieldResults['summary'],
                onEnhance: () => props.onEnhance('summary'),
                onDismissResult: () => props.onDismissResult('summary'),
                previewText: summaryPreviewText,
                onAcceptPreview: onAcceptSummaryPreview,
                onRejectPreview: onRejectSummaryPreview,
                onUndo: onUndoSummary,
                canUndo: canUndoSummary,
                child: AppTextFormField(
                  controller: f.summary,
                  textAlign: TextAlign.start,
                  maxLines: 5,
                  maxLength: CvFormData.maxSummary,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  enabled: !props.isEnhancing('summary'),
                  hintText: l10n.cvSummaryHint,
                ),
              ),
            ),
          ),
        ]),
      ],
    );
  }
}
