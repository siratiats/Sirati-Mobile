import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Partial user answers persisted for an in-progress [EnhancementGapsSheet]
/// session, keyed per `analysisId`.
class EnhancementGapsDraft {
  const EnhancementGapsDraft({
    this.inputs = const {},
    this.selectedKeywords = const [],
    this.transferableSkills = const [],
  });

  /// Map of `gap.id` -> trimmed text entered in the gap's text field.
  final Map<String, String> inputs;

  /// Selected keyword chips for `keywords_confirm` gaps.
  final List<String> selectedKeywords;

  /// Selected transferable-skill chips for `career_pivot_confirm` gaps.
  final List<String> transferableSkills;

  bool get isEmpty =>
      inputs.values.every((value) => value.trim().isEmpty) &&
      selectedKeywords.isEmpty &&
      transferableSkills.isEmpty;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'inputs': inputs,
        'selected_keywords': selectedKeywords,
        'transferable_skills': transferableSkills,
      };

  static EnhancementGapsDraft? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);

    final rawInputs = map['inputs'];
    final inputs = <String, String>{};
    if (rawInputs is Map) {
      for (final entry in rawInputs.entries) {
        final key = entry.key.toString().trim();
        final value = entry.value?.toString() ?? '';
        if (key.isNotEmpty && value.trim().isNotEmpty) {
          inputs[key] = value;
        }
      }
    }

    List<String> stringList(Object? value) {
      if (value is! List) return const [];
      return value
          .where((item) => item != null)
          .map((item) => item.toString().trim())
          .where((item) => item.isNotEmpty)
          .toList();
    }

    final draft = EnhancementGapsDraft(
      inputs: inputs,
      selectedKeywords: stringList(map['selected_keywords']),
      transferableSkills: stringList(map['transferable_skills']),
    );
    return draft.isEmpty ? null : draft;
  }
}

/// `SharedPreferences`-backed store for resumable gap-filling wizard drafts.
class EnhancementGapsDraftStore {
  const EnhancementGapsDraftStore();

  static String storageKey(int analysisId) =>
      'enhancement_gaps_draft_$analysisId';

  Future<EnhancementGapsDraft?> load(int analysisId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey(analysisId));
      if (raw == null || raw.isEmpty) return null;
      return EnhancementGapsDraft.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<void> save(int analysisId, EnhancementGapsDraft draft) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (draft.isEmpty) {
        await prefs.remove(storageKey(analysisId));
        return;
      }
      await prefs.setString(storageKey(analysisId), jsonEncode(draft.toJson()));
    } catch (_) {
      // Best-effort draft persistence; never disrupt user flow.
    }
  }

  Future<void> clear(int analysisId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(storageKey(analysisId));
    } catch (_) {
      // Best-effort cleanup.
    }
  }
}
