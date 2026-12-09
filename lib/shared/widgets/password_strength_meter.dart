import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/motion.dart';

enum PasswordStrength { empty, weak, medium, strong }

/// Compact 3-segment password strength meter (no external packages).
///
/// Rules: length ≥ 8, has letter, has digit, has symbol.
/// 0–1 rules → weak, 2–3 → medium, 4 → strong.
class PasswordStrengthMeter extends StatefulWidget {
  final String password;
  final bool english;

  const PasswordStrengthMeter({
    super.key,
    required this.password,
    required this.english,
  });

  static PasswordStrength evaluate(String password) {
    if (password.isEmpty) return PasswordStrength.empty;

    var score = 0;
    // Characters, not UTF-16 units; letters and digits of any script.
    if (password.runes.length >= 8) score++;
    if (RegExp(r'[\p{L}\p{M}]', unicode: true).hasMatch(password)) score++;
    if (RegExp(r'\p{Nd}', unicode: true).hasMatch(password)) score++;
    if (RegExp(r'[^\p{L}\p{M}\p{Nd}]', unicode: true).hasMatch(password)) {
      score++;
    }

    if (score <= 1) return PasswordStrength.weak;
    if (score <= 3) return PasswordStrength.medium;
    return PasswordStrength.strong;
  }

  @override
  State<PasswordStrengthMeter> createState() => _PasswordStrengthMeterState();
}

class _PasswordStrengthMeterState extends State<PasswordStrengthMeter> {
  late PasswordStrength _level =
      PasswordStrengthMeter.evaluate(widget.password);

  @override
  void didUpdateWidget(covariant PasswordStrengthMeter oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = PasswordStrengthMeter.evaluate(widget.password);
    if (next != _level) {
      final becameStrong =
          next == PasswordStrength.strong && _level != PasswordStrength.strong;
      _level = next;
      if (becameStrong && !MotionSettings.reduce(context)) {
        unawaited(HapticFeedback.lightImpact());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final level = _level;
    final reduce = MotionSettings.reduce(context);
    final activeCount = switch (level) {
      PasswordStrength.empty => 0,
      PasswordStrength.weak => 1,
      PasswordStrength.medium => 2,
      PasswordStrength.strong => 3,
    };
    final color = switch (level) {
      PasswordStrength.empty => context.sirati.separator,
      PasswordStrength.weak => context.sirati.error,
      PasswordStrength.medium => context.sirati.warning,
      PasswordStrength.strong => context.sirati.success,
    };
    // The empty track color is intentionally subtle, but using it for text
    // fails contrast on the app's light surfaces. Keep the label readable.
    final labelColor = switch (level) {
      PasswordStrength.empty => context.sirati.textSecondary,
      PasswordStrength.medium => context.sirati.onWarningContainer,
      _ => color,
    };
    final l10n = AppLocalizations.of(context);
    final label = switch (level) {
      PasswordStrength.empty => l10n.sharedPasswordStrengthEmpty,
      PasswordStrength.weak => l10n.sharedPasswordStrengthWeak,
      PasswordStrength.medium => l10n.sharedPasswordStrengthMedium,
      PasswordStrength.strong => l10n.sharedPasswordStrengthStrong,
    };

    return Semantics(
      liveRegion: true,
      label: l10n.sharedPasswordStrengthSemantics(label),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: List.generate(3, (i) {
                final filled = i < activeCount;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(
                      end: i < 2 ? AppSpacing.xxs : 0,
                    ),
                    child: AnimatedContainer(
                      duration: reduce ? Duration.zero : MotionDurations.fast,
                      curve: MotionCurves.state,
                      height: 4,
                      decoration: BoxDecoration(
                        color: filled ? color : context.sirati.separator,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: AppSpacing.xxs),
            MotionMorph(
              morphKey: level,
              pop: false,
              child: SizedBox(
                width: double.infinity,
                child: Text(
                  label,
                  textAlign: TextAlign.start,
                  style: AppTextStyles.labelMd(
                    context.sirati,
                  ).copyWith(color: labelColor),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
