import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sirati/features/cv_builder/domain/cv_entries.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/wizard_widgets.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/app_snack_bar.dart';
import 'package:sirati/shared/widgets/components/app_dialog.dart';
import 'package:sirati/shared/widgets/form_fields.dart';
import 'package:sirati/shared/widgets/form_reveal.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// A list of entry cards that reads and writes one wizard text field
/// (Salem review, issue 3: experience and education like a job application).
///
/// The text field stays the source of truth (drafts, API payload, AI
/// enhancement and the achievement builder all use it); the cards are a
/// structured view of it. Edits are written back in the shape the server
/// parses into CV entries; outside changes to the text are read back in.
class EntryListField<T> extends StatefulWidget {
  const EntryListField({
    super.key,
    required this.controller,
    required this.english,
    required this.parse,
    required this.serialize,
    required this.problems,
    required this.blank,
    required this.isBlank,
    required this.cardBuilder,
    required this.addLabel,
    required this.autovalidateMode,
    this.minimumCount = 1,
    this.minimumCharacters,
  });

  final TextEditingController controller;
  final bool english;
  final List<T> Function(String text) parse;
  final String Function(List<T> entries) serialize;
  final Set<EntryProblem> Function(T entry) problems;
  final T blank;
  final bool Function(T entry) isBlank;
  final Widget Function(
    BuildContext context,
    T entry,
    ValueChanged<T> onChanged,
    Set<EntryProblem> problems,
  ) cardBuilder;
  final String addLabel;
  final AutovalidateMode autovalidateMode;

  /// Complete entries required; 0 makes the section optional.
  final int minimumCount;

  /// Shortest accepted text overall (the API's own minimum).
  final int? minimumCharacters;

  @override
  State<EntryListField<T>> createState() => _EntryListFieldState<T>();
}

class _EntryListFieldState<T> extends State<EntryListField<T>> {
  final _field = GlobalKey<FormFieldState<List<T>>>();
  late List<(int, T)> _entries;
  var _nextId = 0;
  String _written = '';

  /// Only shown once the user tried to continue (or edited after that).
  bool _showProblems = false;

  @override
  void initState() {
    super.initState();
    _readText();
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant EntryListField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChanged);
      widget.controller.addListener(_onTextChanged);
      _readText();
    }
    if (widget.autovalidateMode != AutovalidateMode.disabled) {
      _showProblems = true;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    super.dispose();
  }

  void _readText() {
    final parsed = widget.parse(widget.controller.text);
    _entries = [
      for (final entry in parsed.isEmpty ? [widget.blank] : parsed)
        (_nextId++, entry),
    ];
    _written = widget.controller.text;
  }

  /// Text changed outside the cards (draft restore, AI, achievement builder).
  void _onTextChanged() {
    if (widget.controller.text == _written) return;
    setState(_readText);
    _field.currentState?.didChange(_values);
  }

  List<T> get _values => [for (final (_, e) in _entries) e];

  void _write() {
    _written = widget.serialize(_values);
    if (widget.controller.text != _written) widget.controller.text = _written;
    _field.currentState?.didChange(_values);
  }

  void _update(int id, T entry) {
    setState(() {
      _entries = [
        for (final (i, e) in _entries) i == id ? (i, entry) : (i, e),
      ];
    });
    _write();
  }

  /// One key per entry, to bring a newly added entry into view.
  final Map<int, GlobalKey> _cardKeys = {};
  final Set<int> _justAddedIds = {};

  GlobalKey _cardKey(int id) => _cardKeys.putIfAbsent(id, GlobalKey.new);

  void _add() {
    final id = _nextId++;
    setState(() {
      _justAddedIds.add(id);
      _entries = [..._entries, (id, widget.blank)];
    });
    HapticFeedback.selectionClick();
    // The new entry scrolls into view, ready to type in: adding is one tap,
    // not tap, scroll, tap.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final card = _cardKeys[id]?.currentContext;
      if (card != null) unawaited(revealField(card, alignment: .15));
    });
  }

  void _move(int fromIndex, int toIndex) {
    if (toIndex < 0 || toIndex >= _entries.length || fromIndex == toIndex) {
      return;
    }
    setState(() {
      final list = List<(int, T)>.from(_entries);
      final moved = list.removeAt(fromIndex);
      list.insert(toIndex, moved);
      _entries = list;
    });
    HapticFeedback.selectionClick();
    _write();
  }

  void _remove(int id) {
    final removedIndex = _entries.indexWhere((e) => e.$1 == id);
    if (removedIndex < 0) return;
    final removedEntry = _entries[removedIndex];
    final wasNonBlank = !widget.isBlank(removedEntry.$2);

    setState(() {
      _justAddedIds.remove(id);
      _entries = [
        for (final entry in _entries)
          if (entry.$1 != id) entry,
      ];
      if (_entries.isEmpty) _entries = [(_nextId++, widget.blank)];
    });
    _cardKeys.remove(id);
    _write();

    if (wasNonBlank && ScaffoldMessenger.maybeOf(context) != null) {
      final l10n = AppLocalizations.of(context);
      AppSnackBar.show(
        context,
        message: l10n.cvEntryRemoved,
        variant: AppSnackBarVariant.info,
        actionLabel: l10n.cvUndo,
        onAction: () {
          if (!mounted) return;
          setState(() {
            final restored = List<(int, T)>.from(_entries);
            if (restored.length == 1 && widget.isBlank(restored.first.$2)) {
              restored[0] = (removedEntry.$1, removedEntry.$2);
            } else {
              restored.insert(
                removedIndex.clamp(0, restored.length),
                (removedEntry.$1, removedEntry.$2),
              );
            }
            _entries = restored;
          });
          _write();
        },
      );
    }
  }

  String? _validate(List<T>? _) {
    final l10n = AppLocalizations.of(context);
    for (final (id, entry) in _entries) {
      if (!widget.isBlank(entry) && widget.problems(entry).isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final card = _cardKeys[id]?.currentContext;
          if (card != null && mounted) {
            unawaited(revealField(card, alignment: .15));
          }
        });
        return l10n.cvEntriesCompleteHighlighted;
      }
    }
    final filled = _values.where((e) => !widget.isBlank(e)).toList();
    if (filled.length < widget.minimumCount) {
      return l10n.cvEntriesAddOne;
    }
    final minimum = widget.minimumCharacters;
    if (minimum != null && widget.serialize(_values).length < minimum) {
      return l10n.cvEntriesMoreDetail;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return FormField<List<T>>(
      key: _field,
      initialValue: _values,
      autovalidateMode: widget.autovalidateMode,
      validator: (value) {
        final error = _validate(value);
        if (error != null && !_showProblems) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _showProblems = true);
          });
        }
        return error;
      },
      builder: (state) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, (id, entry)) in _entries.indexed) ...[
            if (index > 0) const SizedBox(height: 12),
            _EntryCard(
              key: ValueKey('entry-$id'),
              index: index,
              total: _entries.length,
              english: widget.english,
              animateIn: _justAddedIds.contains(id),
              onMoveUp: index > 0 ? () => _move(index, index - 1) : null,
              onMoveDown: index < _entries.length - 1
                  ? () => _move(index, index + 1)
                  : null,
              onRemove: _entries.length > 1 || !widget.isBlank(entry)
                  ? () => _remove(id)
                  : null,
              child: KeyedSubtree(
                key: _cardKey(id),
                child: widget.cardBuilder(
                  context,
                  entry,
                  (next) => _update(id, next),
                  _showProblems && !widget.isBlank(entry)
                      ? widget.problems(entry)
                      : const {},
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          PressScale(
            child: OutlinedButton.icon(
              key: const ValueKey('entry-add'),
              onPressed: _add,
              // The theme's grey capsule: no outline (iOS 26 restyle).
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(AppTouchTarget.min),
              ),
              icon: const Icon(Icons.add_rounded),
              label: Text(widget.addLabel),
            ),
          ),
          ErrorShake(
            errorKey: state.errorText,
            child: MotionExpandSlot(
              alignment: AlignmentDirectional.topStart,
              child: state.hasError
                  ? Padding(
                      key: ValueKey('entry-err-${state.errorText}'),
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        state.errorText!,
                        style: AppFormStyles.errorTextStyle(c),
                      ),
                    )
                  : const SizedBox.shrink(key: ValueKey('entry-err-none')),
            ),
          ),
        ],
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({
    super.key,
    required this.index,
    required this.total,
    required this.english,
    this.animateIn = false,
    this.onMoveUp,
    this.onMoveDown,
    required this.onRemove,
    required this.child,
  });

  final int index;
  final int total;
  final bool english;
  final bool animateIn;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final VoidCallback? onRemove;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l10n = AppLocalizations.of(context);
    final reduce = MotionSettings.reduce(context);
    // Material, not a decorated box: the "currently" tile paints its ink on it.
    // Borderless, in the page's card fill; its fields and buttons use the
    // other fill so they keep an edge inside it.
    final card = Material(
      color: PageSurface.fillOf(context),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.cardAll),
      child: NestedFillScope(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${index + 1}',
                      style: TextStyle(
                        color: c.primaryInk,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (total > 1) ...[
                    IconButton(
                      key: ValueKey('entry-move-up-$index'),
                      tooltip: l10n.cvMoveUp,
                      onPressed: onMoveUp,
                      icon: Icon(
                        Icons.arrow_upward_rounded,
                        color: onMoveUp != null ? c.textSecondary : c.separator,
                      ),
                    ),
                    IconButton(
                      key: ValueKey('entry-move-down-$index'),
                      tooltip: l10n.cvMoveDown,
                      onPressed: onMoveDown,
                      icon: Icon(
                        Icons.arrow_downward_rounded,
                        color:
                            onMoveDown != null ? c.textSecondary : c.separator,
                      ),
                    ),
                  ],
                  if (onRemove != null)
                    IconButton(
                      key: ValueKey('entry-remove-$index'),
                      tooltip: l10n.cvEntryRemove,
                      onPressed: onRemove,
                      icon: Icon(Icons.delete_outline_rounded, color: c.error),
                    ),
                ],
              ),
              child,
            ],
          ),
        ),
      ),
    );
    if (!animateIn || reduce) return card;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: MotionDurations.medium,
      curve: MotionCurves.enter,
      builder: (context, t, inner) => Opacity(
        opacity: t,
        child: Transform.scale(
          scale: 0.96 + 0.04 * t,
          alignment: Alignment.topCenter,
          child: inner,
        ),
      ),
      child: card,
    );
  }
}

/// A text input inside an entry card. Keeps its own controller so typing
/// never fights the rebuilt entry value.
class EntryTextInput extends StatefulWidget {
  const EntryTextInput({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.error,
    this.hint,
    this.maxLines = 1,
    this.textDirection,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final String? error;
  final String? hint;
  final int maxLines;
  final TextDirection? textDirection;

  @override
  State<EntryTextInput> createState() => _EntryTextInputState();
}

class _EntryTextInputState extends State<EntryTextInput> {
  late final _controller = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(covariant EntryTextInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _controller.text) _controller.text = widget.value;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextFormField(
            controller: _controller,
            labelText: widget.label,
            hintText: widget.hint,
            textAlign: TextAlign.start,
            textDirection: widget.textDirection,
            minLines: widget.maxLines > 1 ? 3 : 1,
            maxLines: widget.maxLines,
            keyboardType: widget.maxLines > 1 ? TextInputType.multiline : null,
            textInputAction: widget.maxLines > 1
                ? TextInputAction.newline
                : TextInputAction.next,
            onChanged: widget.onChanged,
          ),
          if (widget.error != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 4, start: 4),
              child: Text(
                widget.error!,
                style: AppFormStyles.errorTextStyle(c),
              ),
            ),
        ],
      ),
    );
  }
}

/// Month/year button that opens [showMonthYearPicker].
class MonthYearButton extends StatelessWidget {
  const MonthYearButton({
    super.key,
    required this.label,
    required this.value,
    required this.english,
    required this.onChanged,
    this.enabled = true,
    this.error,
    this.allowFutureYears = false,
    this.onClear,
  });

  final String label;
  final YearMonth? value;
  final bool english;
  final ValueChanged<YearMonth> onChanged;
  final bool enabled;
  final String? error;
  final bool allowFutureYears;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final fill = PageSurface.fillOf(context);
    final text = value == null
        ? AppLocalizations.of(context).cvMonthChoose
        : monthYearLabel(value!, english: english);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            style: TextStyle(
              color: c.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Semantics(
            button: true,
            enabled: enabled,
            label: '$label: $text',
            child: OutlinedButton.icon(
              onPressed: enabled
                  ? () async {
                      final picked = await showMonthYearPicker(
                        context,
                        initial: value,
                        english: english,
                        allowFutureYears: allowFutureYears,
                        onClear: onClear,
                      );
                      if (picked != null) onChanged(picked);
                    }
                  : null,
              // Drawn like a filled field: the field fill, no resting outline,
              // the error ring only in error (the error text says it too).
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(AppTouchTarget.min),
                alignment: AlignmentDirectional.centerStart,
                backgroundColor: fill,
                disabledBackgroundColor: fill,
                foregroundColor: c.textPrimary,
                disabledForegroundColor: c.textSecondary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppFormStyles.radius),
                ),
                side: error != null
                    ? BorderSide(
                        color: c.error,
                        width: AppFormStyles.errorRingWidth,
                      )
                    : BorderSide.none,
              ),
              icon: const Icon(Icons.calendar_month_outlined, size: 18),
              label: Text(text),
            ),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(error!, style: AppFormStyles.errorTextStyle(c)),
            ),
        ],
      ),
    );
  }
}

const _monthsEn = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const _monthsAr = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', //
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
];

String monthYearLabel(YearMonth value, {required bool english}) {
  final month = value.month;
  if (month == null) return '${value.year}';
  return '${(english ? _monthsEn : _monthsAr)[month - 1]} ${value.year}';
}

/// Month and year in one dialog: a year dropdown and a grid of months.
Future<YearMonth?> showMonthYearPicker(
  BuildContext context, {
  required YearMonth? initial,
  required bool english,
  bool allowFutureYears = false,
  VoidCallback? onClear,
}) {
  final now = DateTime.now();
  var year = initial?.year ?? now.year;
  var month = initial?.month ?? now.month;
  final maxYear = allowFutureYears ? now.year + 6 : now.year;
  final years = <int>[for (var y = maxYear; y >= 1960; y--) y];
  if (!years.contains(year)) {
    years
      ..add(year)
      ..sort((a, b) => b.compareTo(a));
  }
  return showSiratiDialog<YearMonth>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) {
        final c = context.sirati;
        final l10n = AppLocalizations.of(context);
        return AlertDialog(
          title: Text(l10n.cvMonthYearTitle),
          content: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<int>(
                  key: const ValueKey('month-year-year'),
                  initialValue: year,
                  items: [
                    for (final y in years)
                      DropdownMenuItem(value: y, child: Text('$y')),
                  ],
                  onChanged: (y) => setDialogState(() => year = y ?? year),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var m = 1; m <= 12; m++)
                      ChoiceChip(
                        key: ValueKey('month-year-month-$m'),
                        label: Text((english ? _monthsEn : _monthsAr)[m - 1]),
                        selected: month == m,
                        selectedColor: c.primaryLight,
                        onSelected: (_) => setDialogState(() => month = m),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            if (onClear != null && initial != null)
              TextButton(
                key: const ValueKey('month-year-clear'),
                onPressed: () {
                  Navigator.of(context).pop();
                  onClear();
                },
                child: Text(l10n.sharedClear),
              ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              key: const ValueKey('month-year-done'),
              onPressed: () =>
                  Navigator.of(context).pop(YearMonth(year, month)),
              child: Text(l10n.cvMonthYearDone),
            ),
          ],
        );
      },
    ),
  );
}
