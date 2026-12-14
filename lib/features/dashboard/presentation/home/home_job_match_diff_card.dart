import 'package:flutter/material.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/dashboard/presentation/home/home_pressable_card.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/app_icon_badge.dart';
import 'package:sirati/shared/widgets/directional_icon.dart';
import 'package:sirati/shared/widgets/icons/icon_3d.dart';

/// Direction B2 signature product-proof card: demonstrates real AI Job Match
/// bullet upgrading (before → after diff) directly on Home with a single
/// verb+object CTA.
class HomeJobMatchDiffCard extends StatelessWidget {
  const HomeJobMatchDiffCard({
    super.key,
    required this.onTap,
    this.inkKey = actionKey,
  });

  static const cardKey = ValueKey('home-job-match-diff-card');
  static const actionKey = ValueKey('home-service-target');

  final VoidCallback onTap;
  final Key inkKey;

  @override
  Widget build(BuildContext context) {
    final english = AppLocale.isEnglish(context);
    final l = AppLocalizations.of(context);
    final c = context.sirati;

    final title = english
        ? 'AI Job Match'
        : 'مطابقة وظيفة بالذكاء الاصطناعي';
    final subtitle = english
        ? 'Tailor your experience bullets to match any job ad'
        : 'تعيد صياغة نقاط خبرتك لتطابق متطلبات الإعلان';
    final beforeLine =
        english ? 'Built mobile apps' : 'تطوير تطبيقات موبايل';
    final afterLine = english
        ? 'Shipped Flutter apps serving 120K+ users'
        : 'بناء تطبيقات Flutter تخدم 120 ألف مستخدم';
    final ctaLabel = english
        ? 'Tailor CV to a job'
        : 'طابِق سيرتك مع إعلان وظيفي';

    return HomePressableCard(
      key: cardKey,
      inkKey: inkKey,
      onTap: onTap,
      semanticsLabel: l.homeServiceTarget,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AppIconBadge(
                  icon: Icons.track_changes_rounded,
                  tone: AppIconBadgeTone.slate,
                  size: 48,
                  iconSize: 20,
                  radius: 12,
                  softFill: true,
                  glyph: Icon3d(
                    SiratiIcon3d.jobMatch,
                    size: 40,
                    fallback: Icons.track_changes_rounded,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.of(
                          context,
                          AppTypography.titleSm,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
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
            const SizedBox(height: 12),
            // Miniature 2-line CV diff proof (red struck -> green quantified).
            _DiffLine(
              icon: Icons.remove_rounded,
              text: beforeLine,
              background: c.errorLight,
              foreground: c.onErrorContainer,
              strikethrough: true,
            ),
            const SizedBox(height: 6),
            _DiffLine(
              icon: Icons.add_rounded,
              text: afterLine,
              background: c.successLight,
              foreground: c.onSuccessContainer,
              strikethrough: false,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    ctaLabel,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: c.primaryInk,
                      fontSize: 13.5,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                ExcludeSemantics(
                  child: DirectionalIcon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: c.primaryInk,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DiffLine extends StatelessWidget {
  const _DiffLine({
    required this.icon,
    required this.text,
    required this.background,
    required this.foreground,
    required this.strikethrough,
  });

  final IconData icon;
  final String text;
  final Color background;
  final Color foreground;
  final bool strikethrough;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: ExcludeSemantics(
                child: Icon(icon, size: 15, color: foreground),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: foreground,
                  fontSize: 12.5,
                  height: 1.35,
                  fontWeight: strikethrough ? FontWeight.w500 : FontWeight.w700,
                  decoration:
                      strikethrough ? TextDecoration.lineThrough : null,
                  decorationColor: foreground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
