import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/ats_scanner/application/saved_analysis_cvs.dart';
import 'package:sirati/features/ats_scanner/presentation/cv_analysis/analysis_form_sections.dart';
import 'package:sirati/features/ats_scanner/presentation/cv_analysis_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/generated_cv.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/lively_icon.dart';
import 'package:sirati/shared/widgets/motion.dart';

import '../../support/contrast_probe.dart';

final _easternDigits = RegExp('[٠-٩۰-۹]');

class _FakeFilePicker extends FilePicker {
  _FakeFilePicker(this.result);

  FilePickerResult? result;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async =>
      result;
}

Widget _app(
  ThemeData theme,
  Widget home, {
  bool arabic = false,
  bool reduceMotion = false,
  double textScale = 1.0,
}) =>
    ProviderScope(
      child: MaterialApp(
        theme: theme,
        locale: Locale(arabic ? 'ar' : 'en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduceMotion,
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: home,
      ),
    );

void main() {
  setUp(() {
    AppLocale.languageCode.value = 'en';
    LivelyIcon.debugResetTurns();
  });
  tearDown(() => AppLocale.languageCode.value = 'en');

  for (final (mode, theme) in [
    ('light', AppTheme.lightFor(arabic: false)),
    ('dark', AppTheme.darkFor(arabic: false)),
  ]) {
    testWidgets('analysis form texts are AA in $mode mode', (tester) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_app(theme, const CvAnalysisScreen()));
      await tester.pumpAndSettle();
      expectAllTextAa('analysis form $mode');
    });

    testWidgets('selected-file tile is AA in $mode mode', (tester) async {
      await tester.pumpWidget(_app(
        theme,
        Scaffold(
          body: AppCard(
            child: SelectedFileTile(
              fileName: 'Sara_Backend_CV_2026.pdf',
              fileSizeBytes: 253952,
              onRemove: () {},
            ),
          ),
        ),
      ));
      await tester.pump();
      expectAllTextAa('file tile $mode');
      expectAllIconsAa('file tile $mode');
    });
  }

  testWidgets('upload zone is announced as a button', (tester) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(_app(
      AppTheme.lightFor(arabic: false),
      Scaffold(body: UploadDropZone(onTap: () => taps++)),
    ));
    expect(
      tester.getSemantics(find.byType(UploadDropZone)),
      isSemantics(isButton: true, hasTapAction: true),
    );
    await tester.tap(find.byType(UploadDropZone));
    expect(taps, 1);
    handle.dispose();
  });

  test('formatUploadFileSize formats byte ranges with Latin digits', () {
    expect(formatUploadFileSize(-5), '0 B');
    expect(formatUploadFileSize(0), '0 B');
    expect(formatUploadFileSize(512), '512 B');
    expect(formatUploadFileSize(1024), '1 KB');
    expect(formatUploadFileSize(253952), '248 KB');
    expect(formatUploadFileSize(1572864), '1.5 MB');
  });

  group('Liquid Glass PDF upload dropzone', () {
    testWidgets(
        'renders GlassSurface with LivelyIcon, morphs to ready-file state with haptic, and removes cleanly',
        (tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      FilePicker.platform = _FakeFilePicker(
        FilePickerResult([
          PlatformFile(
            name: 'Nadia_Product_CV_2026.pdf',
            size: 312320,
            bytes: Uint8List.fromList([1, 2, 3]),
          ),
        ]),
      );

      final haptics = <String?>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add(call.arguments as String?);
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await tester.pumpWidget(_app(
        AppTheme.lightFor(arabic: false),
        const CvAnalysisScreen(initialSource: AnalysisCvSource.upload),
      ));
      await tester.pumpAndSettle();

      final glassFinder = find.byKey(CvAnalysisScreen.dropzoneGlassKey);
      expect(glassFinder, findsOneWidget);
      final glass = tester.widget<GlassSurface>(glassFinder);
      expect(glass.borderRadius, AppRadius.cardAll);
      expect(glass.elevated, isTrue);
      expect(glass.showBorder, isTrue);

      // Wrapped in PressScale with MotionMorph and calm LivelyIcon emblem.
      expect(
        find.ancestor(of: glassFinder, matching: find.byType(PressScale)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: glassFinder, matching: find.byType(MotionMorph)),
        findsOneWidget,
      );
      final lively = tester.widget<LivelyIcon>(
        find.descendant(of: glassFinder, matching: find.byType(LivelyIcon)),
      );
      expect(lively.icon, Icons.upload_file_rounded);
      expect(lively.life, IconLife.float);
      expect(lively.plays, 1);

      // Tap dropzone to pick file -> haptic + MotionMorph into ready state.
      await tester.tap(find.byKey(const ValueKey('ats-source-upload-drop')));
      await tester.pumpAndSettle();

      expect(haptics, contains('HapticFeedbackType.lightImpact'));
      expect(
        find.byKey(const ValueKey('ats-source-upload-file-Nadia_Product_CV_2026.pdf')),
        findsOneWidget,
      );
      expect(find.textContaining('Nadia_Product_CV_2026.pdf'), findsOneWidget);
      expect(find.textContaining('305 KB'), findsOneWidget);

      final screenContext = tester.element(find.byType(CvAnalysisScreen));
      final checkIcon = tester.widget<Icon>(
        find.descendant(
          of: glassFinder,
          matching: find.byIcon(Icons.check_circle_rounded),
        ),
      );
      expect(checkIcon.color, screenContext.sirati.success);

      // Remove file -> morphs back to empty dropzone.
      await tester.tap(find.descendant(
        of: glassFinder,
        matching: find.byIcon(Icons.close),
      ));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ats-source-upload-drop')),
        findsOneWidget,
      );
    });

    testWidgets('respects reduced motion without running animations',
        (tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      FilePicker.platform = _FakeFilePicker(
        FilePickerResult([
          PlatformFile(
            name: 'Omar_Data_Resume.pdf',
            size: 1572864,
            bytes: Uint8List.fromList([4, 5, 6]),
          ),
        ]),
      );

      await tester.pumpWidget(_app(
        AppTheme.darkFor(arabic: false),
        const CvAnalysisScreen(
          initialSource: AnalysisCvSource.upload,
        ),
        reduceMotion: true,
      ));
      await tester.pump();

      expect(tester.hasRunningAnimations, isFalse);
      expect(find.byKey(CvAnalysisScreen.dropzoneGlassKey), findsOneWidget);
      expect(find.byType(AnimatedSwitcher), findsNothing);
      expect(find.byType(AnimatedSize), findsNothing);
      expect(
        tester.state<LivelyIconState>(find.byType(LivelyIcon)).isMoving,
        isFalse,
      );

      await tester.tap(find.byKey(const ValueKey('ats-source-upload-drop')));
      await tester.pump();

      // Reduced motion snaps immediately: dropzone is gone and ready-file is
      // mounted on the very first frame without AnimatedSwitcher/AnimatedSize.
      expect(find.byType(UploadDropZone), findsNothing);
      expect(find.byType(AnimatedSwitcher), findsNothing);
      expect(find.byType(AnimatedSize), findsNothing);
      expect(
        find.byKey(
            const ValueKey('ats-source-upload-file-Omar_Data_Resume.pdf')),
        findsOneWidget,
      );
      expect(find.textContaining('1.5 MB'), findsOneWidget);
    });

    for (final arabic in [false, true]) {
      for (final dark in [false, true]) {
        final mode = '${arabic ? 'ar' : 'en'} ${dark ? 'dark' : 'light'}';

        testWidgets(
            '$mode: dropzone & ready-file state pass strict AA and zero overflow at 320px + 2.0x text scale',
            (tester) async {
          AppLocale.languageCode.value = arabic ? 'ar' : 'en';
          tester.view.physicalSize = const Size(320, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          FilePicker.platform = _FakeFilePicker(
            FilePickerResult([
              PlatformFile(
                name: 'Senior_Staff_Flutter_Architect_Resume_2026.pdf',
                size: 1887437,
                bytes: Uint8List.fromList([7, 8, 9]),
              ),
            ]),
          );

          final errors = <FlutterErrorDetails>[];
          final previousHandler = FlutterError.onError;
          FlutterError.onError = errors.add;
          addTearDown(() => FlutterError.onError = previousHandler);

          final theme = dark
              ? AppTheme.darkFor(arabic: arabic)
              : AppTheme.lightFor(arabic: arabic);

          await tester.pumpWidget(_app(
            theme,
            const CvAnalysisScreen(initialSource: AnalysisCvSource.upload),
            arabic: arabic,
            textScale: 2.0,
          ));
          await tester.pumpAndSettle();

          expect(errors, isEmpty, reason: '$mode empty dropzone overflow');
          expectAllTextAa('$mode empty dropzone 320px 2.0x');
          expectAllIconsAa('$mode empty dropzone 320px 2.0x');

          // Select file and verify ready-file state at 320px + 2.0x.
          await tester.ensureVisible(
            find.byKey(const ValueKey('ats-source-upload-drop')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('ats-source-upload-drop')));
          await tester.pumpAndSettle();

          expect(errors, isEmpty, reason: '$mode ready-file overflow');
          expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
          expect(find.textContaining('1.8 MB'), findsOneWidget);
          expectAllTextAa('$mode ready-file 320px 2.0x');
          expectAllIconsAa('$mode ready-file 320px 2.0x');

          for (final paragraph
              in tester.allRenderObjects.whereType<RenderParagraph>()) {
            final text = paragraph.text.toPlainText();
            expect(
              _easternDigits.hasMatch(text),
              isFalse,
              reason: '"$text" ($mode)',
            );
          }
        });
      }
    }

    testWidgets(
      'picking a file cancels any late initialCvId prefill switch to paste',
      (tester) async {
        final completer = Completer<GeneratedCv>();
        FilePicker.platform = _FakeFilePicker(
          FilePickerResult([
            PlatformFile(
              name: 'Omar_Data_Resume.pdf',
              size: 1572864,
              bytes: Uint8List.fromList([1, 2, 3]),
            ),
          ]),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              analysisSavedCvProvider(42).overrideWith((_) => completer.future),
            ],
            child: MaterialApp(
              theme: AppTheme.lightFor(arabic: false),
              locale: const Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: const CvAnalysisScreen(initialCvId: 42),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('ats-source-upload-drop')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('ats-source-upload-file-Omar_Data_Resume.pdf')),
          findsOneWidget,
        );

        completer.complete(
          GeneratedCv.fromJson({
            'id': 42,
            'target_job_title': 'Data Analyst',
            'generated_markdown': 'Late prefill resume body',
            'ai_status': 'completed',
            'score_total': 88,
          }),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('ats-source-upload-file-Omar_Data_Resume.pdf')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('ats-input-resume-text')), findsNothing);
      },
    );
  });
}
