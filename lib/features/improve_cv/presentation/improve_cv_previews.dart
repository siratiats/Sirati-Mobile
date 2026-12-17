import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';
import 'package:sirati/features/dashboard/presentation/home/home_improve_cv_card.dart';
import 'package:sirati/features/improve_cv/domain/improve_cv_session.dart';
import 'package:sirati/features/improve_cv/presentation/widgets/improve_cv_score_banner.dart';
import 'package:sirati/features/improve_cv/presentation/widgets/improve_cv_step_strip.dart';
import 'package:sirati/features/improve_cv/presentation/widgets/improve_cv_suggestion_card.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';

/// Public constant/static preview callbacks (required by `widget_previews`
/// code generation and web-hosted preview runner — zero `dart:io` dependencies).
abstract final class SiratiImproveCvPreviewConfig {
  static PreviewThemeData arabicTheme() => PreviewThemeData(
        materialLight: AppTheme.lightFor(arabic: true),
        materialDark: AppTheme.darkFor(arabic: true),
      );

  static PreviewThemeData englishTheme() => PreviewThemeData(
        materialLight: AppTheme.lightFor(arabic: false),
        materialDark: AppTheme.darkFor(arabic: false),
      );

  static PreviewLocalizationsData arabicLocalizations() =>
      const PreviewLocalizationsData(
        locale: Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
      );

  static PreviewLocalizationsData englishLocalizations() =>
      const PreviewLocalizationsData(
        locale: Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
      );

  static Widget surfaceWrapper(Widget child) => Builder(
        builder: (context) => ColoredBox(
          color: context.sirati.pageBackground,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Center(child: child),
          ),
        ),
      );

  static void noop() {}
  static void noopBool(bool _) {}
}

/// Multi-configuration preview generating Arabic RTL (Light & Dark) and
/// English LTR (Light & Dark) cards for every "حسّن سيرتك" component.
final class SiratiImproveCvMultiPreview extends MultiPreview {
  const SiratiImproveCvMultiPreview({
    required this.componentName,
    this.size = const Size(390, 260),
  });

  final String componentName;
  final Size size;

  @override
  List<Preview> get previews => const [
        Preview(
          brightness: Brightness.light,
          theme: SiratiImproveCvPreviewConfig.arabicTheme,
          localizations: SiratiImproveCvPreviewConfig.arabicLocalizations,
          wrapper: SiratiImproveCvPreviewConfig.surfaceWrapper,
        ),
        Preview(
          brightness: Brightness.dark,
          theme: SiratiImproveCvPreviewConfig.arabicTheme,
          localizations: SiratiImproveCvPreviewConfig.arabicLocalizations,
          wrapper: SiratiImproveCvPreviewConfig.surfaceWrapper,
        ),
        Preview(
          brightness: Brightness.light,
          theme: SiratiImproveCvPreviewConfig.englishTheme,
          localizations: SiratiImproveCvPreviewConfig.englishLocalizations,
          wrapper: SiratiImproveCvPreviewConfig.surfaceWrapper,
        ),
        Preview(
          brightness: Brightness.dark,
          theme: SiratiImproveCvPreviewConfig.englishTheme,
          localizations: SiratiImproveCvPreviewConfig.englishLocalizations,
          wrapper: SiratiImproveCvPreviewConfig.surfaceWrapper,
        ),
      ];

  @override
  List<Preview> transform() {
    final base = super.transform();
    const variantLabels = [
      'AR Light',
      'AR Dark',
      'EN Light',
      'EN Dark',
    ];
    return [
      for (var i = 0; i < base.length; i++)
        (base[i].toBuilder()
              ..group = 'Improve Your CV (حسّن سيرتك)'
              ..name = '$componentName — ${variantLabels[i]}'
              ..size = size)
            .build(),
    ];
  }
}

@SiratiImproveCvMultiPreview(
  componentName: '1. Home Entry Card (3D Icon)',
  size: Size(390, 130),
)
Widget previewHomeImproveCvCard() => const HomeImproveCvCard(
      onTap: SiratiImproveCvPreviewConfig.noop,
    );

@SiratiImproveCvMultiPreview(
  componentName: '2. 3-Step Value Strip',
  size: Size(390, 100),
)
Widget previewImproveCvStepStrip() => const ImproveCvStepStrip(
      activeStepIndex: 1,
    );

@SiratiImproveCvMultiPreview(
  componentName: '3. ATS Score Delta Banner',
  size: Size(390, 170),
)
Widget previewImproveCvScoreBanner() => const ImproveCvScoreBanner(
      baselineScore: 54,
      projectedScore: 86,
      delta: 32,
      filename: 'Ahmed_AlOtaibi_CV_2026.docx',
    );

@SiratiImproveCvMultiPreview(
  componentName: '4. Before/After Suggestion Card',
  size: Size(390, 360),
)
Widget previewImproveCvSuggestionCard() => const ImproveCvSuggestionCard(
      suggestion: ImproveCvSuggestion(
        key: 'exp_action_verb_1',
        section: 'experience',
        title: 'تقوية صياغة الإنجازات المهنية',
        before: 'كنت مسؤولاً عن تطوير واجهات برمجة التطبيقات لنظام المدفوعات',
        after:
            'صممت وطوّرت واجهات برمجة التطبيقات لنظام المدفوعات بكفاءة عالية',
        reason:
            'أنظمة فرز السير الذاتية (ATS) تفضّل الأفعال القيادية المباشرة في بداية كل نقطة.',
        estimatedGain: 8,
        requiresFactConfirmation: false,
        locked: false,
      ),
      selected: true,
      factConfirmed: false,
      enabled: true,
      onToggle: SiratiImproveCvPreviewConfig.noop,
      onConfirmFact: SiratiImproveCvPreviewConfig.noopBool,
    );

@SiratiImproveCvMultiPreview(
  componentName: '5. Fact-Confirmation Guard Card',
  size: Size(390, 390),
)
Widget previewImproveCvFactConfirmCard() => const ImproveCvSuggestionCard(
      suggestion: ImproveCvSuggestion(
        key: 'skills_add_missing',
        section: 'skills',
        title: 'إضافة مهارات تقنية مطلوبة للوظيفة',
        before: 'Laravel, MySQL, REST APIs',
        after: 'Laravel, MySQL, REST APIs, Redis, Docker, CI/CD',
        reason: 'رفع نسبة التطابق مع الكلمات المفتاحية القياسية للمسمى الوظيفي.',
        estimatedGain: 10,
        requiresFactConfirmation: true,
        factPrompt: 'أؤكد أنني أمتلك خبرة فعلية في Redis و Docker و CI/CD',
        locked: false,
      ),
      selected: false,
      factConfirmed: false,
      enabled: true,
      onToggle: SiratiImproveCvPreviewConfig.noop,
      onConfirmFact: SiratiImproveCvPreviewConfig.noopBool,
    );

@SiratiImproveCvMultiPreview(
  componentName: '6. Locked Premium Teaser Card',
  size: Size(390, 260),
)
Widget previewImproveCvLockedTeaserCard() => const ImproveCvLockedTeaserCard(
      lockedCount: 4,
      lockedTitles: [
        'إعادة صياغة الملخص المهني بالكامل',
        'تنظيم الكفاءات الأساسية لأنظمة ATS',
      ],
      onUnlockTap: SiratiImproveCvPreviewConfig.noop,
    );
