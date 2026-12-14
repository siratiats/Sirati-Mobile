import 'package:flutter/material.dart';

/// Light & Hybrid-Dark folder icon palettes for Sirati Document Vault.
///
/// Lives in `lib/shared/theme/` so widget code stays free of raw `Color`
/// literals (`app_metrics_test.dart`) and every glyph/surface pair holds
/// strict WCAG AA contrast.
abstract final class VaultFolderPalette {
  static ({Color bg, Color fg}) colorsFor(String key, {required bool isDark}) {
    if (isDark) {
      return switch (key) {
        'green' => (bg: const Color(0xFF173126), fg: const Color(0xFF74DFA4)),
        'blue' => (bg: const Color(0xFF172A40), fg: const Color(0xFF72B5FF)),
        'purple' => (bg: const Color(0xFF281F3D), fg: const Color(0xFFC2A3FF)),
        'amber' => (bg: const Color(0xFF332814), fg: const Color(0xFFF2C96B)),
        'rose' => (bg: const Color(0xFF381D22), fg: const Color(0xFFFF9B9E)),
        'slate' => (bg: const Color(0xFF252A31), fg: const Color(0xFFCBD2D9)),
        _ => (bg: const Color(0xFF123230), fg: const Color(0xFF49C5B5)), // teal
      };
    }

    return switch (key) {
      'green' => (bg: const Color(0xFFD9F3E5), fg: const Color(0xFF1B7A4B)),
      'blue' => (bg: const Color(0xFFDCEBFA), fg: const Color(0xFF1661B3)),
      'purple' => (bg: const Color(0xFFEAE2FA), fg: const Color(0xFF6634C7)),
      'amber' => (bg: const Color(0xFFFBF0D5), fg: const Color(0xFF8F5D08)),
      'rose' => (bg: const Color(0xFFFCE2E5), fg: const Color(0xFFB33043)),
      'slate' => (bg: const Color(0xFFE6EAEE), fg: const Color(0xFF3B4752)),
      _ => (bg: const Color(0xFFD8F3EF), fg: const Color(0xFF006A60)), // teal
    };
  }

  /// Swatch preview dot color for the folder creation picker.
  static Color swatchFor(String key, {required bool isDark}) =>
      colorsFor(key, isDark: isDark).fg;
}
