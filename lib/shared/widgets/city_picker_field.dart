import 'package:flutter/material.dart';
import 'package:sirati/core/utils/bidi_text.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/city.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/app_sheet.dart';
import 'package:sirati/shared/widgets/form_fields.dart';

/// Searchable canonical Saudi city selector used on register + profile screens.
class CityPickerField extends StatelessWidget {
  final List<City> cities;
  final City? value;
  final ValueChanged<City?> onChanged;

  /// Called with the typed search query when the user picks "enter manually"
  /// from an empty search result; [onChanged] has already received `other`.
  final ValueChanged<String>? onManualEntry;
  final bool english;
  final bool enabled;
  final bool loading;
  final bool allowClear;
  final String? errorText;
  final String? hintText;

  const CityPickerField({
    super.key,
    required this.cities,
    required this.value,
    required this.onChanged,
    required this.english,
    this.onManualEntry,
    this.enabled = true,
    this.loading = false,
    this.allowClear = true,
    this.errorText,
    this.hintText,
  });

  Future<void> _openPicker(BuildContext context) async {
    if (!enabled || loading) return;

    final selected = await showGlassBottomSheet<City?>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      builder: (ctx) => _CityPickerSheet(
        cities: cities,
        selected: value,
        english: english,
        allowClear: allowClear,
      ),
    );

    if (selected == null && value == null) return;
    if (selected is _ClearCity) {
      onChanged(null);
      return;
    }
    if (selected is _ManualCity) {
      onChanged(selected.other);
      onManualEntry?.call(selected.query);
      return;
    }
    if (selected != null) {
      onChanged(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final label = value?.label(english: english);
    final subtitle = value?.subtitle(english: english);
    final hasError = errorText != null && errorText!.isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: enabled && !loading ? () => _openPicker(context) : null,
          borderRadius: BorderRadius.circular(AppFormStyles.radius),
          child: InputDecorator(
            isEmpty: value == null,
            decoration: InputDecoration(
              filled: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              hintText: hintText ?? l10n.sharedCitySelectHint,
              prefixIcon: const Icon(Icons.location_on_outlined),
              suffixIcon: loading
                  ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: context.sirati.textHint,
                    ),
              enabled: enabled && !loading,
              errorText: hasError ? errorText : null,
              errorMaxLines: 100,
            ),
            child: value == null
                ? ExcludeSemantics(
                    child: Text(
                      ' ',
                      style: AppTypography.of(context, AppTypography.bodyLg),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        BidiText.hasArabic(label ?? '')
                            ? (label ?? '')
                            : BidiText.isolateLtr(label ?? ''),
                        textAlign: TextAlign.start,
                        style: AppTypography.of(context, AppTypography.bodyLg),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          BidiText.hasArabic(subtitle)
                              ? subtitle
                              : BidiText.isolateLtr(subtitle),
                          textAlign: TextAlign.start,
                          style: AppTypography.of(
                            context,
                            AppTypography.bodySm,
                            color: context.sirati.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _ClearCity extends City {
  const _ClearCity()
      : super(
          code: '__clear__',
          nameAr: '',
          nameEn: '',
          region: 'other',
        );
}

class _ManualCity extends City {
  final City other;
  final String query;

  _ManualCity(this.other, this.query)
      : super(
          code: other.code,
          nameAr: other.nameAr,
          nameEn: other.nameEn,
          region: other.region,
          provinceAr: other.provinceAr,
          provinceEn: other.provinceEn,
          synonyms: other.synonyms,
          sortOrder: other.sortOrder,
        );
}

class _CityPickerSheet extends StatefulWidget {
  final List<City> cities;
  final City? selected;
  final bool english;
  final bool allowClear;

  const _CityPickerSheet({
    required this.cities,
    required this.selected,
    required this.english,
    required this.allowClear,
  });

  @override
  State<_CityPickerSheet> createState() => _CityPickerSheetState();
}

class _CityPickerSheetState extends State<_CityPickerSheet> {
  final _query = TextEditingController();
  String _selectedRegion = 'all';

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<City> get _filtered {
    final q = _query.text.trim();
    final scoped = widget.cities.where((city) {
      if (_selectedRegion != 'all' &&
          !city.isOther &&
          city.region != _selectedRegion) {
        return false;
      }
      if (_selectedRegion != 'all' && city.isOther && q.isEmpty) {
        return false;
      }
      return city.matchesQuery(q);
    }).toList(growable: false);

    // When the user types a search query while a region chip is active and
    // finds no local match, auto-widen across all regions so existing cities
    // are never hidden behind a false "enter manually" prompt.
    if (scoped.isEmpty && q.isNotEmpty && _selectedRegion != 'all') {
      return widget.cities
          .where((city) => city.matchesQuery(q))
          .toList(growable: false);
    }

    return scoped;
  }

  City get _otherCity {
    for (final c in widget.cities) {
      if (c.isOther) return c;
    }
    return const City(
      code: 'other',
      nameAr: 'أخرى / خارج السعودية',
      nameEn: 'Other / Outside Saudi Arabia',
      region: 'other',
      sortOrder: 9999,
    );
  }

  Widget _noMatches(BuildContext context, AppLocalizations l10n) {
    final query = _query.text.trim();
    final other = _otherCity;
    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(
            l10n.sharedCityNoMatches,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.sirati.textSecondary),
          ),
        ),
        if (query.isNotEmpty)
          ListTile(
            leading:
                Icon(Icons.edit_outlined, color: context.sirati.primaryInk),
            title: Text(
              l10n.sharedCityEnterManually(
                BidiText.hasArabic(query) ? query : BidiText.isolateLtr(query),
              ),
              textAlign: TextAlign.start,
              style: AppTypography.of(
                context,
                AppTypography.bodyLg,
                color: context.sirati.primaryInk,
              ),
            ),
            onTap: () => Navigator.pop(context, _ManualCity(other, query)),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l10n = AppLocalizations.of(context);
    final filtered = _filtered;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final view = View.of(context);
    final topInset = view.padding.top / view.devicePixelRatio;
    final screenH = MediaQuery.sizeOf(context).height;
    final maxH =
        screenH - bottom - topInset - MediaQuery.paddingOf(context).bottom;
    final height = (screenH * 0.76).clamp(0.0, maxH < 0 ? 0.0 : maxH);

    final regions = <(String key, String label)>[
      ('all', l10n.sharedCityRegionAll),
      ('central', l10n.sharedCityRegionCentral),
      ('western', l10n.sharedCityRegionWestern),
      ('eastern', l10n.sharedCityRegionEastern),
      ('northern', l10n.sharedCityRegionNorthern),
      ('southern', l10n.sharedCityRegionSouthern),
    ];

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: SizedBox(
          height: height,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.sharedCitySheetTitle,
                        textAlign: TextAlign.start,
                        style: AppTextStyles.titleMd(c)
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (widget.allowClear && widget.selected != null)
                      TextButton(
                        onPressed: () =>
                            Navigator.pop(context, const _ClearCity()),
                        child: Text(l10n.sharedClear),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: AppTextFormField(
                  controller: _query,
                  onChanged: (_) => setState(() {}),
                  textAlign: TextAlign.start,
                  hintText: l10n.sharedCitySearchHint,
                  prefixIcon: const Icon(Icons.search_rounded),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: regions.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final (regionKey, regionLabel) = regions[index];
                    final isSelected = _selectedRegion == regionKey;
                    return InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => setState(() => _selectedRegion = regionKey),
                      child: Container(
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: isSelected ? c.primary : c.surfaceContainer,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: isSelected ? c.primary : c.border,
                          ),
                        ),
                        child: Text(
                          regionLabel,
                          style: AppTypography.of(
                            context,
                            AppTypography.bodySm,
                            color: isSelected ? c.onPrimary : c.textPrimary,
                          ).copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: filtered.isEmpty
                    ? _noMatches(context, l10n)
                    : ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) =>
                            Divider(height: 1, color: c.separator),
                        itemBuilder: (context, index) {
                          final city = filtered[index];
                          final selected = widget.selected?.code == city.code;
                          final subtitle = city.subtitle(english: widget.english);
                          final primaryLabel = city.label(english: widget.english);
                          return ListTile(
                            selected: selected,
                            selectedColor: c.primaryInk,
                            title: Text(
                              BidiText.hasArabic(primaryLabel)
                                  ? primaryLabel
                                  : BidiText.isolateLtr(primaryLabel),
                              textAlign: TextAlign.start,
                              style: AppTypography.of(
                                context,
                                AppTypography.bodyLg,
                                color: selected ? c.primaryInk : c.textPrimary,
                              ),
                            ),
                            subtitle: subtitle == null
                                ? null
                                : Text(
                                    BidiText.hasArabic(subtitle)
                                        ? subtitle
                                        : BidiText.isolateLtr(subtitle),
                                    textAlign: TextAlign.start,
                                    style: AppTypography.of(
                                      context,
                                      AppTypography.bodySm,
                                      color: c.textSecondary,
                                    ),
                                  ),
                            trailing: selected
                                ? Icon(
                                    Icons.check_rounded,
                                    color: c.primaryInk,
                                  )
                                : null,
                            onTap: () => Navigator.pop(context, city),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
