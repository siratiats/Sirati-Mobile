import 'package:flutter/material.dart';
import 'package:sirati/features/dashboard/presentation/home/home_pressable_card.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/ambient_motion.dart';
import 'package:sirati/shared/widgets/lively_icon.dart';

enum HomeStartTone { create, ats }

/// One of Home's two start cards in the iOS 26 hero carousel: a compact,
/// full-bleed coloured card (brand green to create a CV, deep navy to check
/// one with ATS) with a miniature white card illustration, bold title, body,
/// and directional chevron. The whole card is one tap target.
class HomeStartCard extends StatelessWidget {
  /// Peak strength of the white light that sweeps across these cards. The
  /// cards carry white text on the brand and ink surfaces; at this strength
  /// the text keeps AA at the light's brightest point, in both themes
  /// (checked in a test).
  static const shineStrength = .12;

  const HomeStartCard({
    super.key,
    required this.tone,
    required this.title,
    required this.body,
    required this.onTap,
    this.inkKey,
  });

  final HomeStartTone tone;
  final String title;
  final String body;
  final VoidCallback onTap;
  final Key? inkKey;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final band = tone == HomeStartTone.create ? c.brandSurface : c.inkSurface;
    final ink = c.onBrandSurface;
    final pillFill = Color.alphaBlend(ink.withValues(alpha: .16), band);

    return HomePressableCard(
      inkKey: inkKey,
      onTap: onTap,
      color: band,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: pillFill,
                    borderRadius: AppRadius.capsuleAll,
                  ),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        LivelyIcon(
                          tone == HomeStartTone.create
                              ? Icons.auto_awesome_rounded
                              : Icons.document_scanner_rounded,
                          size: 16,
                          color: ink,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'ATS',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            color: ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                _MiniCardIllustration(tone: tone, band: band, ink: ink),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: ink,
                          fontSize: 17,
                          height: 1.3,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: ink.withValues(alpha: .92),
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Points the way once the intro has played.
                AmbientMove(
                  kind: AmbientKind.nudge,
                  priority: AmbientPriority.nextStep,
                  delay: const Duration(seconds: 5),
                  rest: const Duration(seconds: 6),
                  child: Transform.flip(
                    flipX: Directionality.of(context) == TextDirection.rtl,
                    child: LivelyIcon(
                      Icons.chevron_right_rounded,
                      color: ink,
                    ),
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

/// Miniature white CV+ / ATS scan card over a soft alpha halo.
class _MiniCardIllustration extends StatelessWidget {
  const _MiniCardIllustration({
    required this.tone,
    required this.band,
    required this.ink,
  });

  final HomeStartTone tone;
  final Color band;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final create = tone == HomeStartTone.create;
    return ExcludeSemantics(
      child: AmbientMove(
        kind: AmbientKind.float,
        delay: Duration(seconds: create ? 2 : 3),
        child: SizedBox(
          width: 66,
          height: 76,
          child: Stack(
            alignment: Alignment.center,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: ink.withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const SizedBox(width: 66, height: 76),
              ),
              Container(
                width: 56,
                height: 68,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                decoration: BoxDecoration(
                  color: ink,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    LivelyIcon(
                      create
                          ? Icons.note_add_rounded
                          : Icons.document_scanner_rounded,
                      color: band,
                      size: 22,
                    ),
                    const SizedBox(height: 6),
                    for (final w in const [32.0, 22.0])
                      Container(
                        width: w,
                        height: 3,
                        margin: const EdgeInsets.only(top: 3),
                        decoration: BoxDecoration(
                          color: band.withValues(alpha: .24),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
