import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sirati/core/utils/app_format.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/cv_builder/application/my_cvs_controller.dart';
import 'package:sirati/features/dashboard/domain/dashboard_summary.dart';
import 'package:sirati/features/dashboard/presentation/home/home_latest_cv_section.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/animated_score_ring.dart';
import 'package:sirati/shared/widgets/directional_icon.dart';
import 'package:sirati/shared/widgets/lively_icon.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Direction B2 ("Career Cockpit"): committed deep teal-navy hero card
/// surfacing real ATS readiness alongside a docked two-action bar
/// ("Build new CV" + "Scan PDF CV") with equal 16px outer edges.
class HomeCareerCockpitCard extends ConsumerWidget {
  const HomeCareerCockpitCard({
    super.key,
    required this.summary,
    required this.onCreateCv,
    required this.onScanPdf,
    required this.onOpenScore,
  });

  static const cardKey = ValueKey('home-career-cockpit-card');
  static const scoreAreaKey = ValueKey('home-cockpit-score-area');
  static const createButtonKey = ValueKey('home-start-create');
  static const atsButtonKey = ValueKey('home-start-ats');

  final DashboardSummary summary;
  final VoidCallback onCreateCv;
  final VoidCallback onScanPdf;
  final ValueChanged<int?> onOpenScore;

  void _haptic(BuildContext context) {
    if (!MotionSettings.reduce(context)) {
      unawaited(HapticFeedback.selectionClick());
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = AppLocale.isEnglish(context);
    final l = AppLocalizations.of(context);
    final c = context.sirati;

    final cv = ref.watch(latestDashboardCvProvider(english)).value;
    final rows = ref.watch(myCvsProvider(english)).value?.items;
    final savedRow = cv != null
        ? rows?.where((item) => item.id == cv.id).firstOrNull
        : null;
    // Never fabricate a 0 score when unscanned.
    final latestScore = savedRow != null
        ? savedRow.scoreTotal
        : (cv != null && cv.hasScore ? cv.scoreTotal : null);
    final cvCount = summary.cvCount ?? rows?.length;

    final surface = c.brandSurfaceDeep;
    final onSurface = c.onBrandSurface;
    final subtleInk = onSurface.withValues(alpha: .88);
    final trackColor = onSurface.withValues(alpha: .18);
    final arcColor =
        latestScore != null ? c.primaryMid : onSurface.withValues(alpha: .36);

    final cvTitle = cv?.targetJobTitle.trim() ?? '';
    final hasAnyCv = cv != null || (cvCount != null && cvCount > 0);
    final heading = cvTitle.isNotEmpty
        ? cvTitle
        : (hasAnyCv ? l.homeHeroLatestCv : l.homeHeroFirstCvTitle);
    final subtitle = _buildSubtitle(
      english: english,
      l: l,
      score: latestScore,
      cvCount: cvCount,
      hasCv: cv != null,
    );

    final createLabel = english ? 'Build new CV' : 'ابنِ سيرة جديدة';
    final scanLabel = english ? 'Scan PDF CV' : 'افحص ملف PDF';

    return Container(
      key: cardKey,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: AppRadius.cardAll,
        border: Border.all(color: onSurface.withValues(alpha: .12)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top readiness row: ATS ring + concrete CV title + hard facts.
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              key: scoreAreaKey,
              onTap: () {
                _haptic(context);
                onOpenScore(cv?.id);
              },
              splashFactory: NoSplash.splashFactory,
              highlightColor: onSurface.withValues(alpha: .08),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                child: Row(
                  children: [
                    AnimatedScoreRing(
                      score: latestScore ?? 0,
                      size: 64,
                      strokeWidth: 6,
                      waitForRoute: false,
                      animate: latestScore != null,
                      arcColor: arcColor,
                      trackColor: trackColor,
                      semanticLabel: latestScore != null
                          ? l.cvCardScore(latestScore)
                          : l.homeHeroScoreUnavailable,
                      centerBuilder: (context, animatedScore) {
                        if (latestScore == null) {
                          return LivelyIcon(
                            Icons.document_scanner_outlined,
                            size: 22,
                            color: onSurface,
                          );
                        }
                        return Padding(
                          padding: const EdgeInsets.all(10),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                '${AppFormat.digits('$animatedScore', english: true)}%',
                                style: AppTypography.of(
                                  context,
                                  AppTypography.titleMd,
                                  color: onSurface,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            heading,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: onSurface,
                              fontSize: 17,
                              height: 1.3,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: subtleInk,
                              fontSize: 13,
                              height: 1.4,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    ExcludeSemantics(
                      child: DirectionalIcon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: subtleInk,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Divider(
            height: 1,
            thickness: 1,
            color: onSurface.withValues(alpha: .12),
          ),
          // Bottom docked 2-button bar (stacks on narrow screens / large text).
          Padding(
            padding: const EdgeInsets.all(14),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final textScale = MediaQuery.textScalerOf(context).scale(1);
                final stack = constraints.maxWidth < 290 || textScale >= 1.5;

                final createBtn = _CockpitActionButton(
                  buttonKey: createButtonKey,
                  icon: Icons.add_rounded,
                  label: createLabel,
                  background: c.heroPillFill,
                  foreground: c.onWhitePill,
                  onTap: () {
                    _haptic(context);
                    onCreateCv();
                  },
                );

                final scanBg = Color.alphaBlend(
                  onSurface.withValues(alpha: .14),
                  surface,
                );
                final scanBtn = _CockpitActionButton(
                  buttonKey: atsButtonKey,
                  icon: Icons.document_scanner_outlined,
                  label: scanLabel,
                  background: scanBg,
                  foreground: onSurface,
                  borderColor: onSurface.withValues(alpha: .35),
                  onTap: () {
                    _haptic(context);
                    onScanPdf();
                  },
                );

                if (stack) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      createBtn,
                      const SizedBox(height: 10),
                      scanBtn,
                    ],
                  );
                }

                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: createBtn),
                      const SizedBox(width: 10),
                      Expanded(child: scanBtn),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  static String _buildSubtitle({
    required bool english,
    required AppLocalizations l,
    required int? score,
    required int? cvCount,
    required bool hasCv,
  }) {
    final parts = <String>[];
    if (score != null) {
      parts.add(_bandLabel(score, l));
    } else if (hasCv) {
      parts.add(l.homeHeroScoreUnavailable);
    }
    if (cvCount != null && cvCount > 0) {
      final digits = AppFormat.digits('$cvCount', english: true);
      parts.add(
        english
            ? '$digits saved ${cvCount == 1 ? 'CV' : 'CVs'}'
            : '$digits ${cvCount == 1 ? 'سيرة محفوظة' : 'سير محفوظة'}',
      );
    }
    if (parts.isEmpty) {
      return l.homeHeroFirstCvDescription;
    }
    return parts.join(' · ');
  }

  static String _bandLabel(int score, AppLocalizations l) {
    if (score >= 85) return l.homeHeroBandExcellent;
    if (score >= 70) return l.homeHeroBandVeryGood;
    if (score >= 50) return l.homeHeroBandFair;
    return l.homeHeroBandWeak;
  }
}

class _CockpitActionButton extends StatelessWidget {
  const _CockpitActionButton({
    required this.buttonKey,
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
    this.borderColor,
  });

  final Key buttonKey;
  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final Color? borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(12);
    return PressScale(
      enabled: !MotionSettings.reduce(context),
      pressedScale: 0.97,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          borderRadius: radius,
          border: borderColor != null ? Border.all(color: borderColor!) : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: buttonKey,
            onTap: onTap,
            borderRadius: radius,
            splashFactory: NoSplash.splashFactory,
            highlightColor: foreground.withValues(alpha: .10),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 18, color: foreground),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: foreground,
                          fontSize: 13.5,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
