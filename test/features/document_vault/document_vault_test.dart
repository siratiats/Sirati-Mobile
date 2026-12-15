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
import 'package:sirati/features/document_vault/domain/vault_share_name.dart';
import 'package:sirati/features/document_vault/presentation/document_vault_screen.dart';
import 'package:sirati/features/document_vault/presentation/vault_folder_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/theme/vault_folder_palette.dart';
import 'package:sirati/shared/widgets/icons/icon_3d.dart';

class _FakeVaultApiService extends VaultApiService {
  _FakeVaultApiService(
    this._overview, {
    this.files = const [],
    this.downloadBytes,
  }) : super(apiClient: ApiClient());

  final VaultOverview _overview;
  final List<VaultFile> files;
  final Uint8List? downloadBytes;

  @override
  Future<VaultOverview> getOverview() async => _overview;

  @override
  Future<({List<VaultFile> files, bool canUseVault})> listFiles(
    int folderId, {
    String sort = 'newest',
  }) async =>
      (files: files, canUseVault: _overview.accessPolicy == VaultAccessPolicy.pro);

  @override
  Future<Uint8List> downloadFileBytes(int fileId) async =>
      downloadBytes ?? Uint8List(0);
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

  test('vaultShareFilename satisfies cross-platform safety & idempotency invariants', () {
    final samples = <String>[
      '',
      '   ',
      '...',
      '../etc/passwd',
      'شهادة القيادة 2026',
      'Résumé_Été_İstanbul',
      'file\x00with\ncontrol\tchars:?"<>|/*',
      'A' * 400,
      'شهادة' * 60,
      '///___///',
    ];
    final exts = <String>['pdf', '.PDF', '', 'a/b', 'DOCX', 'verylongextension'];

    for (var i = 0; i < samples.length; i++) {
      for (final ext in exts) {
        final file = VaultFile(
          id: i + 1,
          folderId: 1,
          displayName: samples[i],
          originalFilename: 'orig.pdf',
          mimeType: 'application/pdf',
          extension: ext,
          sizeBytes: 1024,
          source: 'upload',
        );
        final out = vaultShareFilename(file);
        expect(out.length, lessThanOrEqualTo(90), reason: 'too long: $out');
        expect(out, isNot(startsWith('.')), reason: 'leading dot: $out');
        expect(RegExp(r'[\x00-\x1F\x7F/\\:*?"<>|]').hasMatch(out), isFalse,
            reason: 'unsafe char in: $out');
        expect(RegExp(r'^[^.].*\.[a-z0-9]{1,8}$').hasMatch(out), isTrue,
            reason: 'bad format: $out');

        // Idempotent when fed back in as displayName
        final roundTrip = vaultShareFilename(VaultFile(
          id: file.id,
          folderId: file.folderId,
          displayName: out,
          originalFilename: file.originalFilename,
          mimeType: file.mimeType,
          extension: ext,
          sizeBytes: file.sizeBytes,
          source: file.source,
        ));
        expect(roundTrip, out, reason: 'not idempotent for: $out');
      }
    }

    // Pure Arabic and ASCII names are preserved verbatim
    final arabicPdf = VaultFile(
      id: 7,
      folderId: 1,
      displayName: 'شهادة التحول الرقمي',
      originalFilename: 'x.pdf',
      mimeType: 'application/pdf',
      extension: 'pdf',
      sizeBytes: 100,
      source: 'upload',
    );
    expect(vaultShareFilename(arabicPdf), 'شهادة التحول الرقمي.pdf');
  });

  testWidgets('VaultFolderScreen blocks empty/non-PDF bytes and shares valid PDF with matching override',
      (tester) async {
    const folder = VaultFolder(
      id: 1,
      isSystem: false,
      systemKey: null,
      name: 'الشهادات',
      nameAr: null,
      nameEn: null,
      icon: 'certificate',
      color: 'green',
      filesCount: 1,
      sortOrder: 0,
    );
    const pdfFile = VaultFile(
      id: 11,
      folderId: 1,
      displayName: 'شهادة القيادة',
      originalFilename: 'lead.pdf',
      mimeType: 'application/pdf',
      extension: 'pdf',
      sizeBytes: 1200,
      source: 'upload',
    );
    final proOverview = VaultOverview(
      accessPolicy: VaultAccessPolicy.pro,
      usedBytes: 1200,
      quotaBytes: 150 * 1024 * 1024,
      maxFileBytes: 10 * 1024 * 1024,
      filesCount: 1,
      maxFiles: 100,
      foldersCount: 1,
      maxFolders: 20,
      retentionDays: 365,
      systemFolder: folder,
      folders: const [folder],
    );

    // 1. Empty bytes must NEVER invoke OS share sheet.
    var shareCalls = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vaultApiServiceProvider.overrideWithValue(
            _FakeVaultApiService(
              proOverview,
              files: const [pdfFile],
              downloadBytes: Uint8List(0),
            ),
          ),
          vaultShareProvider.overrideWithValue(
            (files, {required fileNameOverrides, subject, sharePositionOrigin}) async {
              shareCalls++;
            },
          ),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: AppTheme.light,
          home: const VaultFolderScreen(
            folder: folder,
            accessPolicy: VaultAccessPolicy.pro,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('شهادة القيادة'));
    await tester.pumpAndSettle();
    expect(shareCalls, 0);

    // 2. Valid %PDF- bytes invoke share with matching override & payload bytes.
    Uint8List? sharedBytes;
    String? sharedOverride;
    Rect? sharedOrigin;
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          vaultApiServiceProvider.overrideWithValue(
            _FakeVaultApiService(
              proOverview,
              files: const [pdfFile],
              downloadBytes: Uint8List.fromList('%PDF-1.4\n%%EOF'.codeUnits),
            ),
          ),
          vaultShareProvider.overrideWithValue(
            (files, {required fileNameOverrides, subject, sharePositionOrigin}) async {
              shareCalls++;
              sharedBytes = await files.single.readAsBytes();
              sharedOverride = fileNameOverrides.single;
              sharedOrigin = sharePositionOrigin;
            },
          ),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: AppTheme.light,
          home: const VaultFolderScreen(
            folder: folder,
            accessPolicy: VaultAccessPolicy.pro,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('شهادة القيادة'));
    await tester.pumpAndSettle();

    expect(shareCalls, 1);
    expect(sharedOverride, 'شهادة القيادة.pdf');
    expect(isValidVaultDownloadBytes(sharedBytes!, extension: 'pdf'), isTrue);
    expect(sharedOrigin, isNotNull);
    expect(sharedOrigin!.isEmpty, isFalse);
  });
}
