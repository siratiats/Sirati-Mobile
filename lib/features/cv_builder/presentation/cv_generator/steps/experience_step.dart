import 'package:flutter/material.dart';
import 'package:sirati/features/cv_builder/domain/cv_entries.dart';
import 'package:sirati/features/cv_builder/domain/cv_form_data.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/entry_cards.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/entry_list_field.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/wizard_widgets.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/ai_cv_field.dart';

/// Step 3: work experience as separate jobs — title, employer, period and
/// achievements each — with the XYZ achievement builder (Salem review,
/// issue 3).
class ExperienceStep extends StatelessWidget {
  const ExperienceStep({
    super.key,
    required this.props,
    required this.language,
    required this.onOpenAchievementBuilder,
    this.isFreshGraduate = false,
    this.onFreshGraduateChanged,
    this.previewText,
    this.onAcceptPreview,
    this.onRejectPreview,
    this.onUndo,
    this.canUndo = false,
  });

  final WizardStepProps props;

  /// CV language: the period's "Present" is written in it.
  final String language;
  final VoidCallback onOpenAchievementBuilder;
  final bool isFreshGraduate;
  final ValueChanged<bool>? onFreshGraduateChanged;
  final String? previewText;
  final VoidCallback? onAcceptPreview;
  final VoidCallback? onRejectPreview;
  final VoidCallback? onUndo;
  final bool canUndo;

  @override
  Widget build(BuildContext context) {
    final english = props.english;
    final c = context.sirati;
    final l10n = AppLocalizations.of(context);
    final enhancing = props.isEnhancing('experience');

    return WizardStepForm(
      props: props,
      title: l10n.cvExperienceStepTitle,
      icon: Icons.work_rounded,
      children: [
        if (onFreshGraduateChanged != null) ...[
          WizardSection(
            children: [
              SwitchListTile.adaptive(
                key: const ValueKey('fresh-graduate-toggle'),
                value: isFreshGraduate,
                onChanged: enhancing ? null : onFreshGraduateChanged,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  l10n.cvFreshGraduateToggle,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                    fontSize: 14,
                  ),
                ),
                subtitle: Text(
                  l10n.cvFreshGraduateHint,
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        FieldGroup(
          label: l10n.cvExperienceLabel,
          child: AiEnhancedBeatFrame(
            beat: props.enhanceBeats['experience'] ?? 0,
            child: AiCvField(
              field: 'experience',
              controller: props.fields.experience,
              english: english,
              isLoading: enhancing,
              minimumCharacters:
                  isFreshGraduate ? null : CvFormData.minExperienceChars,
              leadingHint: isFreshGraduate
                  ? null
                  : Row(
                      key: const ValueKey('experience-min-chars-hint'),
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 14,
                          color: c.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: ValueListenableBuilder<TextEditingValue>(
                            valueListenable: props.fields.experience,
                            builder: (context, value, _) {
                              final count = value.text.trim().length;
                              return Text(
                                l10n.sharedAiCharacterCount(
                                  count,
                                  CvFormData.minExperienceChars,
                                ),
                                style: AppTypography.of(
                                  context,
                                  AppTypography.bodySm,
                                  color: c.textSecondary,
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
              helperText: l10n.cvExperienceHelper,
              result: props.fieldResults['experience'],
              onEnhance: () => props.onEnhance('experience'),
              onDismissResult: () => props.onDismissResult('experience'),
              previewText: previewText,
              onAcceptPreview: onAcceptPreview,
              onRejectPreview: onRejectPreview,
              onUndo: onUndo,
              canUndo: canUndo,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: OutlinedButton.icon(
                      key: const Key('open_achievement_builder_btn'),
                      // A teal-tinted capsule with no outline.
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(AppTouchTarget.min),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 11),
                        foregroundColor: c.primaryInk,
                        backgroundColor: c.primaryLight,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                      ),
                      onPressed: enhancing ? null : onOpenAchievementBuilder,
                      icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                      label: Text(
                        l10n.cvExperienceXyzBuilder,
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 14),
                      ),
                    ),
                  ),
                  EntryListField<ExperienceEntry>(
                    key: const ValueKey('experience-entries'),
                    controller: props.fields.experience,
                    english: english,
                    autovalidateMode: props.autovalidateMode,
                    parse: parseExperience,
                    serialize: (entries) =>
                        serializeExperience(entries, language),
                    problems: experienceProblems,
                    blank: const ExperienceEntry(),
                    isBlank: (e) => e.isBlank,
                    minimumCount: isFreshGraduate ? 0 : 1,
                    minimumCharacters:
                        isFreshGraduate ? null : CvFormData.minExperienceChars,
                    addLabel: l10n.cvExperienceAdd,
                    cardBuilder: (context, entry, onChanged, problems) =>
                        experienceCard(context, entry, onChanged, problems,
                            english: english, cvEnglish: language == 'en'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
