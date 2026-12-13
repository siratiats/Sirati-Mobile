import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/cv_template.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/components/liquid_glass_lens.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Floating Liquid Glass dock for switching between Sirati's ATS CV templates
/// directly on [GeneratedCvScreen].
///
/// Renders as a pill-shaped [GlassSurface] with horizontally scrollable
/// template pills (respecting ambient LTR/RTL direction), an animated active
/// capsule ([AnimatedContainer] with [MotionCurves.expoOut]), [PressScale]
/// tactile feedback, [HapticFeedback.selectionClick], and zero-duration snapping
/// under [MotionSettings.reduce].
class FloatingTemplateDock extends StatelessWidget {
  const FloatingTemplateDock({
    super.key,
    required this.templates,
    required this.selectedSlug,
    required this.onSelect,
    this.enabled = true,
  });

  static const dockKey = ValueKey('cv-template-dock');

  static ValueKey<String> itemKey(String slug) =>
      ValueKey('cv-template-dock-$slug');

  final List<CvTemplate> templates;
  final String selectedSlug;
  final ValueChanged<CvTemplate> onSelect;
  final bool enabled;

  /// Resolves the localized display label for [template] in the current UI
  /// language, falling back gracefully to [CvTemplate.name] and [CvTemplate.slug].
  static String resolveTemplateLabel(
    CvTemplate template, {
    required bool english,
  }) {
    final preferred =
        (english ? template.nameEn : template.nameAr).trim();
    if (preferred.isNotEmpty) return preferred;
    final name = template.name.trim();
    if (name.isNotEmpty) return name;
    return template.slug;
  }

  /// Semantic icon for each of Sirati's 6 ATS templates (with a clean
  /// fallback for any additional server-defined template slug).
  static IconData iconForSlug(String slug) => switch (slug.toLowerCase()) {
        'classic' || 'ats-classic-professional' => Icons.article_outlined,
        'modern' => Icons.auto_awesome_mosaic_outlined,
        'executive' => Icons.workspace_premium_outlined,
        'technical' => Icons.terminal_rounded,
        'creative' => Icons.palette_outlined,
        'corporate' => Icons.business_center_outlined,
        _ => Icons.description_outlined,
      };

  @override
  Widget build(BuildContext context) {
    if (templates.isEmpty) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    final english = AppLocale.isEnglish(context);
    final reduce = MotionSettings.reduce(context);

    return Semantics(
      container: true,
      label: l.cvTemplatePickerTitle,
      child: GlassSurface(
        key: dockKey,
        variant: GlassVariant.floating,
        borderRadius: BorderRadius.circular(999),
        elevated: true,
        showBorder: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: 6,
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < templates.length; i++) ...[
                  if (i > 0) const SizedBox(width: AppSpacing.xxs),
                  _TemplateDockPill(
                    template: templates[i],
                    label: resolveTemplateLabel(
                      templates[i],
                      english: english,
                    ),
                    icon: iconForSlug(templates[i].slug),
                    selected: templates[i].slug == selectedSlug,
                    enabled: enabled,
                    reduce: reduce,
                    onTap: () {
                      if (!enabled || templates[i].slug == selectedSlug) return;
                      if (!reduce) {
                        unawaited(HapticFeedback.selectionClick());
                      }
                      onSelect(templates[i]);
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TemplateDockPill extends StatelessWidget {
  const _TemplateDockPill({
    required this.template,
    required this.label,
    required this.icon,
    required this.selected,
    required this.enabled,
    required this.reduce,
    required this.onTap,
  });

  final CvTemplate template;
  final String label;
  final IconData icon;
  final bool selected;
  final bool enabled;
  final bool reduce;
  final VoidCallback onTap;

  void _handleTap(BuildContext context) {
    onTap();
    unawaited(
      Scrollable.ensureVisible(
        context,
        duration: reduce ? Duration.zero : MotionDurations.medium,
        curve: MotionCurves.expoOut,
        alignment: 0.5,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final fg = selected ? c.onBrandSurface : c.textPrimary;

    final row = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 6),
          Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: AppTypography.of(
              context,
              AppTypography.labelLg,
              color: fg,
            ),
          ),
        ],
      ),
    );

    return PressScale(
      child: Semantics(
        button: true,
        enabled: enabled,
        selected: selected,
        label: label,
        excludeSemantics: true,
        onTap: enabled ? () => _handleTap(context) : null,
        child: InkWell(
          key: FloatingTemplateDock.itemKey(template.slug),
          borderRadius: BorderRadius.circular(999),
          splashFactory: reduce ? NoSplash.splashFactory : null,
          onTap: enabled ? () => _handleTap(context) : null,
          child: AnimatedContainer(
            duration: reduce ? Duration.zero : MotionDurations.medium,
            curve: MotionCurves.expoOut,
            constraints: const BoxConstraints(
              minHeight: AppTouchTarget.min,
            ),
            decoration: BoxDecoration(
              color: Colors.transparent, // ignore: hardcoded_color -- transparent backdrop inside GlassSurface
              borderRadius: BorderRadius.circular(999),
            ),
            child: selected
                ? LiquidGlassLens(
                    fill: c.brandSurface,
                    borderRadius: AppRadius.capsuleAll,
                    child: row,
                  )
                : row,
          ),
        ),
      ),
    );
  }
}
