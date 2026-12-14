import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sirati/features/dashboard/presentation/home/home_pressable_card.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/subscription_status.dart';
import 'package:sirati/shared/premium/premium_ui.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/ambient_motion.dart';
import 'package:sirati/shared/widgets/components/premium_gold_rosette.dart';
import 'package:sirati/shared/widgets/directional_icon.dart';

/// The one Premium card on Home, only for free accounts the limits apply
/// to: what Premium adds and today's free usage, so a limit never comes as
/// a surprise. Hidden for Premium and while monetization is off.
class HomePremiumCard extends StatelessWidget {
  /// Peak strength of the gold shine; the card's text keeps AA under it in
  /// both themes, on the grey card fill resting and pressed (checked in
  /// home_restyle_test).
  static const shineStrength = .16;

  const HomePremiumCard({super.key, this.padding = EdgeInsets.zero});

  /// Applied only while the card shows, so Premium accounts get no gap.
  final EdgeInsetsGeometry padding;

  static const cardKey = ValueKey('home-premium-card');

  @override
  Widget build(BuildContext context) {
    return SubscriptionBuilder(
      builder: (context, status) => status.isFreeTier
          ? Padding(
              padding: padding,
              // A soft gold shine passes over it every few seconds.
              child: Builder(
                builder: (context) => AmbientShine(
                  radius: AppRadius.card,
                  color: context.sirati.amberAccent,
                  strength: HomePremiumCard.shineStrength,
                  delay: const Duration(seconds: 8),
                  rest: const Duration(seconds: 10),
                  child: _Card(status: status),
                ),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.status});

  final SubscriptionStatus status;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    final usage = [
      if (status.cvLimit case final limit?)
        l.premiumHomeCvsToday(status.cvUsed.clamp(0, limit), limit),
      if (status.analysisLimit case final limit?)
        l.premiumHomeAnalysesToday(status.analysisUsed.clamp(0, limit), limit),
    ];
    // A grey Home card like the others; the gold icon and shine mark it.
    return HomePressableCard(
      inkKey: HomePremiumCard.cardKey,
      onTap: () => unawaited(openPremium(context)),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const PremiumGoldRosette(
              size: 40,
              showGlow: true,
              animateSheen: true,
              sheenDelay: Duration(seconds: 3),
              sheenRest: Duration(seconds: 8),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.premiumHomeTitle,
                    style: AppTypography.of(context, AppTypography.titleMd),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l.premiumHomeBody,
                    style: AppTypography.of(context, AppTypography.bodySm,
                        color: c.textSecondary),
                  ),
                  for (final line in usage) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.today_rounded,
                            size: 14, color: c.textSecondary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            line,
                            style: AppTypography.of(
                                context, AppTypography.bodySm,
                                color: c.textSecondary),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            DirectionalIcon(Icons.chevron_right_rounded,
                color: c.textSecondary),
          ],
        ),
      ),
    );
  }
}
