import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/network/api_client.dart';
import 'package:sirati/core/routing/app_router.dart';
import 'package:sirati/core/routing/app_routes.dart';
import 'package:sirati/features/document_vault/data/vault_api_service.dart';
import 'package:sirati/features/document_vault/domain/vault_models.dart';
import 'package:sirati/features/document_vault/presentation/document_vault_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/theme/vault_folder_palette.dart';
import 'package:sirati/shared/widgets/icons/icon_3d.dart';

class _FakeVaultApiService extends VaultApiService {
  _FakeVaultApiService(this._overview) : super(apiClient: ApiClient());

  final VaultOverview _overview;

  @override
  Future<VaultOverview> getOverview() async => _overview;
}

double _contrastRatio(Color a, Color b) {
  final l1 = a.computeLuminance();
  final l2 = b.computeLuminance();
  final light = math.max(l1, l2);
  final dark = math.min(l1, l2);
  return (light + 0.05) / (dark + 0.05);
}

void main() {
  test('VaultAccessPolicy enforces pro, frozen, and free invariants', () {
    expect(VaultAccessPolicy.pro.canWrite, isTrue);
    expect(VaultAccessPolicy.pro.canDownload, isTrue);
    expect(VaultAccessPolicy.pro.canDelete, isTrue);

    expect(VaultAccessPolicy.frozen.canWrite, isFalse);
    expect(VaultAccessPolicy.frozen.canDownload, isFalse);
    expect(VaultAccessPolicy.frozen.canDelete, isTrue);

    expect(VaultAccessPolicy.free.canWrite, isFalse);
    expect(VaultAccessPolicy.free.canDownload, isFalse);
    expect(VaultAccessPolicy.free.canDelete, isFalse);
  });

  test('VaultFolderPalette meets strict WCAG AA (>= 4.5:1) in Light & Dark', () {
    for (final isDark in [false, true]) {
      for (final colorKey in VaultFolder.availableColors) {
        final pair = VaultFolderPalette.colorsFor(colorKey, isDark: isDark);
        final ratio = _contrastRatio(pair.fg, pair.bg);
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason:
              'Folder color "$colorKey" (isDark=$isDark) failed strict AA: $ratio',
        );
      }
    }
  });

  test('AppRouter parses documentVault and savedCvsFolder routes', () {
    final vault = AppRouter.parse(AppRoutes.documentVault);
    expect(vault.unknown, isFalse);
    expect(vault.name, AppRoutes.documentVault);

    final saved = AppRouter.parse(AppRoutes.savedCvsFolder);
    expect(saved.unknown, isFalse);
    expect(saved.name, AppRoutes.savedCvsFolder);
  });

  testWidgets(
      'DocumentVaultScreen pins undeletable My CVs folder and renders frozen banner',
      (tester) async {
    final overview = VaultOverview(
      accessPolicy: VaultAccessPolicy.frozen,
      usedBytes: 5 * 1024 * 1024,
      quotaBytes: 150 * 1024 * 1024,
      maxFileBytes: 10 * 1024 * 1024,
      filesCount: 2,
      maxFiles: 100,
      foldersCount: 1,
      maxFolders: 20,
      retentionDays: 365,
      frozenSince: DateTime.now().toUtc().subtract(const Duration(days: 5)),
      deleteAfter: DateTime.now().toUtc().add(const Duration(days: 360)),
      systemFolder: const VaultFolder(
        id: null,
        isSystem: true,
        systemKey: 'my_cvs',
        name: 'سيرتي الذاتية',
        nameAr: 'سيرتي الذاتية',
        nameEn: 'My CVs',
        icon: 'document',
        color: 'teal',
        filesCount: 3,
        sortOrder: -1,
      ),
      folders: const [
        VaultFolder(
          id: 42,
          isSystem: false,
          systemKey: null,
          name: 'الشهادات',
          nameAr: null,
          nameEn: null,
          icon: 'certificate',
          color: 'green',
          filesCount: 2,
          sortOrder: 0,
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vaultApiServiceProvider.overrideWithValue(
            _FakeVaultApiService(overview),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: AppTheme.light,
          home: const DocumentVaultScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Pinned system folder is present and has NO overflow menu.
    expect(find.byKey(DocumentVaultScreen.systemFolderKey), findsOneWidget);
    expect(find.text('سيرتي الذاتية'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(DocumentVaultScreen.systemFolderKey),
        matching: find.byType(PopupMenuButton<String>),
      ),
      findsNothing,
    );

    // Custom folder renders with its overflow menu.
    expect(find.byKey(const ValueKey('vault-folder-42')), findsOneWidget);
    expect(find.byKey(const ValueKey('vault-folder-menu-42')), findsOneWidget);

    // Frozen retention countdown banner is visible.
    expect(find.byKey(DocumentVaultScreen.frozenBannerKey), findsOneWidget);
  });

  testWidgets('All 17 SiratiIcon3d WebP assets bundle and load cleanly',
      (tester) async {
    for (final icon in SiratiIcon3d.values) {
      final data = await rootBundle.load(icon.assetPath);
      expect(
        data.lengthInBytes,
        greaterThan(100),
        reason: 'Asset ${icon.assetPath} missing or empty',
      );
    }
    for (final key in VaultFolder.availableIcons) {
      final mapped = SiratiIcon3d.forVaultIconKey(key);
      final data = await rootBundle.load(mapped.assetPath);
      expect(data.lengthInBytes, greaterThan(100));
    }
  });
}
