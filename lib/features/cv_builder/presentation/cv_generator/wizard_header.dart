import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Step titles in wizard order.
List<String> wizardStepTitles(AppLocalizations l10n) => [
      l10n.cvWizardStepPersonal,
      l10n.cvWizardStepSkills,
      l10n.cvWizardStepExperience,
      l10n.cvWizardStepEducation,
    ];

const wizardStepIcons = [
  Icons.person_rounded,
  Icons.psychology_rounded,
  Icons.work_rounded,
  Icons.school_rounded,
];

/// The frosted-glass step header: the step title with "Step X of N", a
/// smoothly animating continuous teal progress line, and the tappable step
/// dots with morphing completion checkmarks. Only completed steps (and the
/// current one) can be jumped to.
///
/// While the keyboard is open the dot row folds away, so the fields and the
/// footer keep the room on a small phone; the title, count and progress stay.
class WizardHeader extends StatelessWidget {
  const WizardHeader({
    super.key,
    required this.step,
    required this.english,
    required this.onStepTap,
    this.isEditing = false,
    this.keyboardOpen,
  });

  final int step;
  final bool english;
  final ValueChanged<int> onStepTap;
  final bool isEditing;

  /// Whether the keyboard is up. Inside a [Scaffold] body the keyboard inset
  /// is already taken out of [MediaQuery], so the screen passes it in; when
  /// null the header reads [MediaQuery] itself.
  final bool? keyboardOpen;

  /// Key of the dot row, present only while the keyboard is closed.
  static const dotsKey = ValueKey('wizard-step-dots');

  /// Largest text scale the header and footer chrome follow while the
  /// keyboard is open; with it closed they follow the user's size.
  static const maxChromeTextScale = 1.5;

  /// Height kept for the step's content below the header before the dot row
  /// is shown.
  static const minContentHeight = 160.0;

  /// Key of the frosted glass container wrapping the step header.
  static const glassKey = ValueKey('wizard-header-glass');

  /// Key of the announced title + count line.
  static const statusKey = ValueKey('wizard-step-status');

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l10n = AppLocalizations.of(context);
    final steps = wizardStepTitles(l10n);
    final progress = (step + 1) / steps.length;
    final count = l10n.cvWizardStepOf(step + 1, steps.length);
    final keyboardOpen =
        this.keyboardOpen ?? MediaQuery.viewInsetsOf(context).bottom > 0;

    final dots = MotionExpandSlot(
      child: keyboardOpen
          ? const SizedBox(
              key: ValueKey('wizard-step-dots-folded'),
              width: double.infinity,
            )
          : Padding(
              key: dotsKey,
              padding: const EdgeInsets.only(top: 14),
              child: _StepDots(
                steps: steps,
                step: step,
                isEditing: isEditing,
                onStepTap: onStepTap,
              ),
            ),
    );

    // While the keyboard is up (about half a small phone left), bar chrome
    // caps its text at [maxChromeTextScale] so the field being typed in
    // keeps the room. Otherwise it scales fully (text resizable to 200%).
    // The announced label always carries the full text.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: keyboardOpen ? maxChromeTextScale : double.infinity,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: GlassSurface(
          key: glassKey,
          borderRadius: AppRadius.cardAll,
          elevated: false,
          showBorder: true,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              14,
              keyboardOpen ? 8 : 12,
              14,
              keyboardOpen ? 8 : 12,
            ),
            // With a height limit (the wizard gives one), the dot row shows only
            // when it fits and still leaves [minContentHeight] for the step: at
            // large text on a small phone it steps aside instead of overflowing.
            child: LayoutBuilder(
              builder: (context, constraints) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // One announcement per step change: "Step 2 of 4, Skills".
                  Semantics(
                    key: statusKey,
                    container: true,
                    liveRegion: true,
                    label: '$count, ${steps[step]}',
                    child: ExcludeSemantics(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Expanded(
                            child: Text(
                              steps[step],
                              // While typing the header is one line; the full title
                              // is in the announced label.
                              maxLines: keyboardOpen ? 1 : null,
                              overflow:
                                  keyboardOpen ? TextOverflow.ellipsis : null,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: c.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Flexible: at large text the count wraps instead of
                          // pushing the row past the edge.
                          Flexible(
                            child: Text(
                              count,
                              textAlign: TextAlign.end,
                              maxLines: keyboardOpen ? 1 : null,
                              overflow:
                                  keyboardOpen ? TextOverflow.ellipsis : null,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: c.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  WizardProgressBar(progress: progress),
                  if (constraints.hasBoundedHeight)
                    Flexible(
                      child: _FitOrHide(reserve: minContentHeight, child: dots),
                    )
                  else
                    dots,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StepDots extends StatelessWidget {
  const _StepDots({
    required this.steps,
    required this.step,
    required this.isEditing,
    required this.onStepTap,
  });

  final List<String> steps;
  final int step;
  final bool isEditing;
  final ValueChanged<int> onStepTap;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    // One equal cell per step holds its dot, its halves of the connectors
    // and its label, so each label sits under its dot.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < steps.length; i++)
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _Connector(visible: i > 0, done: i <= step),
                    ),
                    _StepDot(
                      index: i,
                      step: step,
                      isEditing: isEditing,
                      onTap: onStepTap,
                    ),
                    Expanded(
                      child: _Connector(
                        visible: i < steps.length - 1,
                        done: i < step,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  steps[i],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: i <= step ? c.primaryInk : c.textSecondary,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Half of the line between two step dots; the first and last steps have
/// no outer half. Fills along the reading direction ([AlignmentDirectional.centerStart]).
class _Connector extends StatelessWidget {
  const _Connector({required this.visible, required this.done});

  final bool visible;
  final bool done;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox(height: 2);

    final c = context.sirati;
    final reduce = MotionSettings.reduce(context);
    final target = done ? 1.0 : 0.0;

    Widget fill(double factor) => Align(
          alignment: AlignmentDirectional.centerStart,
          child: FractionallySizedBox(
            widthFactor: factor.clamp(0.0, 1.0),
            heightFactor: 1,
            child: ColoredBox(color: c.primaryContainer),
          ),
        );

    return SizedBox(
      height: 2,
      child: ColoredBox(
        // Hairline track: decorative, the dots and labels carry the state.
        color: c.separator,
        child: reduce
            ? fill(target)
            : TweenAnimationBuilder<double>(
                tween: Tween<double>(end: target),
                duration: MotionDurations.medium,
                curve: MotionCurves.expoOut,
                builder: (_, value, __) => fill(value),
              ),
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({
    required this.index,
    required this.step,
    required this.isEditing,
    required this.onTap,
  });

  final int index;
  final int step;
  final bool isEditing;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final done = index < step;
    final active = index == step;
    final canJump = isEditing || index <= step;

    return PressScale(
      enabled: canJump,
      child: GestureDetector(
        onTap: canJump && !active
            ? () {
                if (!MotionSettings.reduce(context)) {
                  unawaited(HapticFeedback.selectionClick());
                }
                onTap(index);
              }
            : null,
        child: AnimatedContainer(
          duration: MotionSettings.reduce(context)
              ? Duration.zero
              : MotionDurations.medium,
          curve: MotionCurves.expoOut,
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: done
                ? c.primaryContainer
                : active
                    ? c.primaryLight
                    : PageSurface.fillOf(context),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: MotionMorph(
              morphKey: done ? 'done-$index' : 'step-$index',
              child: done
                  ? Icon(Icons.check_rounded, size: 16, color: c.onPrimary)
                  : Icon(
                      wizardStepIcons[index],
                      size: 16,
                      color: active ? c.primaryInk : c.textSecondary,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Thin continuous progress fill that grows from the start edge (left in LTR,
/// right in RTL) and smoothly animates between steps on [MotionCurves.expoOut].
class WizardProgressBar extends StatelessWidget {
  const WizardProgressBar({super.key, required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final target = progress.clamp(0.0, 1.0);
    final reduce = MotionSettings.reduce(context);

    Widget fill(double factor) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: FractionallySizedBox(
          widthFactor: factor.clamp(0.0, 1.0),
          heightFactor: 1,
          // primaryInk: the teal that keeps 3:1 on the track in both themes.
          child: ColoredBox(color: context.sirati.primaryInk),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: 4,
        width: double.infinity,
        child: ColoredBox(
          color: context.sirati.separator,
          child: reduce
              ? fill(target)
              : TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: target),
                  duration: MotionDurations.slow,
                  curve: MotionCurves.expoOut,
                  builder: (context, value, _) => fill(value),
                ),
        ),
      ),
    );
  }
}

/// Shows [child] at its natural height only when that fits in the height on
/// offer minus [reserve]; otherwise takes no room and is neither painted,
/// hit-tested nor announced.
class _FitOrHide extends SingleChildRenderObjectWidget {
  const _FitOrHide({required this.reserve, required super.child});

  final double reserve;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFitOrHide(reserve);

  @override
  void updateRenderObject(BuildContext context, _RenderFitOrHide renderObject) {
    renderObject.reserve = reserve;
  }
}

class _RenderFitOrHide extends RenderProxyBox {
  _RenderFitOrHide(this._reserve);

  double _reserve;
  set reserve(double value) {
    if (value == _reserve) return;
    _reserve = value;
    markNeedsLayout();
  }

  bool _shown = true;

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(
      BoxConstraints(
        minWidth: constraints.minWidth,
        maxWidth: constraints.maxWidth,
      ),
      parentUsesSize: true,
    );
    _shown = child.size.height <= constraints.maxHeight - _reserve;
    size = constraints.constrain(
      _shown ? child.size : Size(child.size.width, 0),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_shown) super.paint(context, offset);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      _shown && super.hitTest(result, position: position);

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (_shown) super.visitChildrenForSemantics(visitor);
  }
}
