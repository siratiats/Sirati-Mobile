import 'package:flutter/material.dart';
import 'package:sirati/features/dashboard/presentation/home/home_pressable_card.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/app_icon_badge.dart';
import 'package:sirati/shared/widgets/directional_icon.dart';
import 'package:sirati/shared/widgets/icons/icon_3d.dart';

/// Prominent Home entry card for "حسّن سيرتك" (Improve Your CV), matching
/// Home's iOS 26 shadowless card rhythm, 3D icon badge, and strict WCAG AA
/// contrast in both light & dark modes.
class HomeImproveCvCard extends StatelessWidget {
  const HomeImproveCvCard({
    super.key,
    required this.onTap,
    this.inkKey = actionKey,
  });

  static const cardKey = ValueKey('home-improve-cv-card');
  static const actionKey = ValueKey('home-service-improve-cv');

  final VoidCallback onTap;
  final Key inkKey;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l = AppLocalizations.of(context);

    return HomePressableCard(
      key: cardKey,
      inkKey: inkKey,
      onTap: onTap,
      semanticsLabel: '${l.improveCvTitle}. ${l.improveCvHomeSubtitle}',
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            AppIconBadge(
              icon: Icons.auto_fix_high_rounded,
              tone: AppIconBadgeTone.teal,
              size: 48,
              iconSize: 22,
              radius: 12,
              softFill: true,
              glyph: Icon3d(
                SiratiIcon3d.improveCv,
                size: 40,
                ambientGlow: c.primary,
                fallback: Icons.auto_fix_high_rounded,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l.improveCvTitle,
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
                    l.improveCvHomeSubtitle,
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
            const SizedBox(width: 8),
            ExcludeSemantics(
              child: DirectionalIcon(
                Icons.chevron_right_rounded,
                size: 20,
                color: c.primaryInk,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
