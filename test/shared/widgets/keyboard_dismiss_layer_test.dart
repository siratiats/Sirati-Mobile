import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/storage/preference_store.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/cv_builder/application/cv_draft_store.dart';
import 'package:sirati/features/cv_builder/domain/cv_form_data.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/services/cv_api_service.dart';
import 'package:sirati/shared/services/cv_api_service_provider.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/auth_hero_page.dart';
import 'package:sirati/shared/widgets/keyboard_dismiss_layer.dart';

class _FakeDraftStore extends CvDraftStore {
  _FakeDraftStore() : super(const PreferenceStore());

  @override
  Future<SavedCvDraft?> read({required int stepCount}) async => null;

  @override
  Future<void> save(CvFormData data, {required int step}) async {}

  @override
  Future<void> clear() async {}
}

class _FakeCvApi extends CvApiService {}

Widget _buildTestApp({
  required Widget home,
  Locale locale = const Locale('en'),
  List<NavigatorObserver> navigatorObservers = const [],
  GlobalKey<NavigatorState>? navigatorKey,
}) {
  final arabic = locale.languageCode == 'ar';
  final direction = arabic ? TextDirection.rtl : TextDirection.ltr;
  return MaterialApp(
    navigatorKey: navigatorKey,
    theme: AppTheme.lightFor(arabic: arabic),
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    navigatorObservers: navigatorObservers,
    builder: (context, child) => Directionality(
      textDirection: direction,
      child: KeyboardDismissLayer(
        child: child ?? const SizedBox.shrink(),
      ),
    ),
    home: home,
  );
}

void main() {
  group('KeyboardDismissLayer invariants', () {
    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      final platformLabel =
          platform == TargetPlatform.android ? 'Android' : 'iOS';
      for (final locale in [const Locale('en'), const Locale('ar')]) {
        final dirLabel = locale.languageCode == 'ar' ? 'RTL' : 'LTR';

        testWidgets(
          '$platformLabel/$dirLabel: tapping focused TextField keeps focus; '
          'tapping blank space, margin, or label unfocuses and hides TextInput '
          'when insets > 0',
          variant: TargetPlatformVariant.only(platform),
          (tester) async {
            final focusNode = FocusNode();
            addTearDown(focusNode.dispose);

            const fieldKey = ValueKey('field');
            const blankSpaceKey = ValueKey('blank-space');
            const labelKey = ValueKey('non-interactive-label');
            const outerPaddingKey = ValueKey('outer-padding');

            await tester.pumpWidget(
              _buildTestApp(
                locale: locale,
                home: Scaffold(
                  body: Padding(
                    key: outerPaddingKey,
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('Field Label', key: labelKey),
                        const SizedBox(height: 12),
                        TextField(key: fieldKey, focusNode: focusNode),
                        const Expanded(
                          child: SizedBox.expand(key: blankSpaceKey),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            // Focus the field by tapping it.
            await tester.tap(find.byKey(fieldKey));
            await tester.pump();
            expect(focusNode.hasFocus, isTrue);

            // Tapping the already-focused TextField keeps focus.
            await tester.tap(find.byKey(fieldKey));
            await tester.pump();
            expect(focusNode.hasFocus, isTrue);

            // Tapping blank space unfocuses it.
            await tester.tap(find.byKey(blankSpaceKey), warnIfMissed: false);
            await tester.pump();
            expect(focusNode.hasFocus, isFalse);

            // Refocus and tap non-interactive label text -> unfocuses.
            await tester.tap(find.byKey(fieldKey));
            await tester.pump();
            expect(focusNode.hasFocus, isTrue);
            await tester.tap(find.byKey(labelKey));
            await tester.pump();
            expect(focusNode.hasFocus, isFalse);

            // Refocus and tap margin area -> unfocuses and sends TextInput.hide
            // when viewInsets.bottom > 0.
            tester.view.viewInsets = const FakeViewPadding(bottom: 280);
            addTearDown(tester.view.resetViewInsets);

            final channelCalls = <String>[];
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
                .setMockMethodCallHandler(SystemChannels.textInput,
                    (call) async {
              channelCalls.add(call.method);
              return null;
            });
            addTearDown(() {
              TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
                  .setMockMethodCallHandler(SystemChannels.textInput, null);
            });

            await tester.tap(find.byKey(fieldKey));
            await tester.pump();
            expect(focusNode.hasFocus, isTrue);
            channelCalls.clear();

            await tester.tapAt(const Offset(6, 6));
            await tester.pump();
            expect(focusNode.hasFocus, isFalse);
            expect(channelCalls, contains('TextInput.hide'));
          },
        );
      }
    }

    for (final locale in [const Locale('en'), const Locale('ar')]) {
      final dirLabel = locale.languageCode == 'ar' ? 'RTL' : 'LTR';

      testWidgets(
        '$dirLabel: tapping sibling FilledButton while TextField is focused '
        'fires onPressed cleanly without being swallowed',
        (tester) async {
          final focusNode = FocusNode();
          addTearDown(focusNode.dispose);
          var buttonTapCount = 0;

          await tester.pumpWidget(
            _buildTestApp(
              locale: locale,
              home: Scaffold(
                body: Column(
                  children: [
                    TextField(
                      key: const ValueKey('input'),
                      focusNode: focusNode,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      key: const ValueKey('submit'),
                      onPressed: () => buttonTapCount++,
                      child: const Text('Continue'),
                    ),
                  ],
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(const ValueKey('input')));
          await tester.pump();
          expect(focusNode.hasFocus, isTrue);

          await tester.tap(find.byKey(const ValueKey('submit')));
          await tester.pump();
          expect(
            buttonTapCount,
            1,
            reason: 'KeyboardDismissLayer must not swallow sibling button taps',
          );
        },
      );
    }

    testWidgets(
      'Android: collapsing IME via system back/chevron (viewInsets > 0 -> 0) '
      'unfocuses active TextField',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        addTearDown(tester.view.resetViewInsets);

        final focusNode = FocusNode();
        addTearDown(focusNode.dispose);

        await tester.pumpWidget(
          _buildTestApp(
            home: Scaffold(
              body: TextField(
                key: const ValueKey('android-field'),
                focusNode: focusNode,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Focus field and simulate Android soft keyboard opening.
        await tester.tap(find.byKey(const ValueKey('android-field')));
        await tester.pump();
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pump();
        expect(focusNode.hasFocus, isTrue);

        // Simulate Android system back / chevron collapsing IME natively.
        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.pump();
        expect(
          focusNode.hasFocus,
          isFalse,
          reason:
              'Collapsing the Android IME natively must clear active focus so the keyboard does not re-pop later',
        );
      },
    );
  });

  group('KeyboardDismissNavigatorObserver invariants', () {
    testWidgets(
      'push, pop, replace, remove, and user gesture unfocus outgoing field '
      'while preserving autofocus: true on incoming route',
      (tester) async {
        final navKey = GlobalKey<NavigatorState>();
        final focusA = FocusNode();
        final focusB = FocusNode();
        final focusC = FocusNode();
        final focusD = FocusNode();
        addTearDown(() {
          focusA.dispose();
          focusB.dispose();
          focusC.dispose();
          focusD.dispose();
        });

        final channelCalls = <String>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.textInput, (call) async {
          channelCalls.add(call.method);
          return null;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.textInput, null);
        });

        await tester.pumpWidget(
          _buildTestApp(
            navigatorKey: navKey,
            navigatorObservers: [KeyboardDismissNavigatorObserver()],
            home: Scaffold(
              body: TextField(key: const ValueKey('field-a'), focusNode: focusA),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Focus field on Route A.
        await tester.tap(find.byKey(const ValueKey('field-a')));
        await tester.pump();
        expect(focusA.hasFocus, isTrue);

        // 1. Push Route B (no autofocus) -> Route A unfocused.
        unawaited(
          navKey.currentState!.push(
            MaterialPageRoute<void>(
              builder: (_) => Scaffold(
                body: TextField(
                  key: const ValueKey('field-b'),
                  focusNode: focusB,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(focusA.hasFocus, isFalse);
        expect(focusB.hasFocus, isFalse);

        // 2. Focus field on Route B while keyboard insets are open, then pop ->
        // Route B unfocused and TextInput.hide sent for orphaned IME.
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        addTearDown(tester.view.resetViewInsets);
        await tester.tap(find.byKey(const ValueKey('field-b')));
        await tester.pump();
        expect(focusB.hasFocus, isTrue);
        channelCalls.clear();

        navKey.currentState!.pop();
        await tester.pumpAndSettle();
        expect(focusB.hasFocus, isFalse);
        expect(focusA.hasFocus, isFalse);
        expect(
          channelCalls,
          contains('TextInput.hide'),
          reason: 'didPop while insets > 0 must send TextInput.hide',
        );
        tester.view.resetViewInsets();

        // 3. Focus Route A, then push Route C with autofocus: true ->
        // Route A unfocused AND Route C receives autofocus without race.
        await tester.tap(find.byKey(const ValueKey('field-a')));
        await tester.pump();
        expect(focusA.hasFocus, isTrue);
        channelCalls.clear();

        unawaited(
          navKey.currentState!.push(
            CupertinoPageRoute<void>(
              builder: (_) => Scaffold(
                body: TextField(
                  key: const ValueKey('field-c'),
                  focusNode: focusC,
                  autofocus: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(focusA.hasFocus, isFalse);
        expect(
          focusC.hasFocus,
          isTrue,
          reason: 'didPush must not break autofocus: true on incoming route',
        );
        // Verify TextInput.hide was not invoked after TextInput.show.
        final lastShow = channelCalls.lastIndexOf('TextInput.show');
        final lastHide = channelCalls.lastIndexOf('TextInput.hide');
        if (lastShow != -1 && lastHide != -1) {
          expect(lastHide, lessThan(lastShow));
        }

        // 4. Interactive back gesture start (didStartUserGesture) unfocuses.
        await tester.dragFrom(const Offset(5, 300), const Offset(80, 0));
        await tester.pump();
        expect(focusC.hasFocus, isFalse);
        // Finish canceling the drag so Route C stays on top.
        await tester.pumpAndSettle();

        // Refocus Route C, then pushReplacement to Route D -> Route C unfocused.
        await tester.tap(find.byKey(const ValueKey('field-c')));
        await tester.pump();
        expect(focusC.hasFocus, isTrue);

        unawaited(
          navKey.currentState!.pushReplacement(
            MaterialPageRoute<void>(
              builder: (_) => Scaffold(
                body: TextField(
                  key: const ValueKey('field-d'),
                  focusNode: focusD,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(focusC.hasFocus, isFalse);
        expect(focusD.hasFocus, isFalse);

        // 5. Focus Route D, then pushAndRemoveUntil -> Route D unfocused.
        await tester.tap(find.byKey(const ValueKey('field-d')));
        await tester.pump();
        expect(focusD.hasFocus, isTrue);

        unawaited(
          navKey.currentState!.pushAndRemoveUntil(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: SizedBox.shrink()),
            ),
            (_) => false,
          ),
        );
        await tester.pumpAndSettle();
        expect(focusD.hasFocus, isFalse);
      },
    );
  });

  group('ScrollViewKeyboardDismissBehavior.onDrag invariants', () {
    testWidgets(
      'dragging AuthHeroPage dismisses active TextField focus',
      (tester) async {
        final focusNode = FocusNode();
        addTearDown(focusNode.dispose);

        await tester.pumpWidget(
          _buildTestApp(
            home: Scaffold(
              body: AuthHeroPage(
                size: AuthHeroSize.regular,
                title: 'Sign in',
                subtitle: 'Welcome back',
                card: Column(
                  children: [
                    TextField(
                      key: const ValueKey('auth-field'),
                      focusNode: focusNode,
                    ),
                    const SizedBox(height: 900),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final scrollView = tester.widget<SingleChildScrollView>(
          find.byType(SingleChildScrollView),
        );
        expect(
          scrollView.keyboardDismissBehavior,
          ScrollViewKeyboardDismissBehavior.onDrag,
        );

        await tester.tap(find.byKey(const ValueKey('auth-field')));
        await tester.pump();
        expect(focusNode.hasFocus, isTrue);

        await tester.drag(
          find.byType(SingleChildScrollView),
          const Offset(0, -180),
        );
        await tester.pumpAndSettle();
        expect(focusNode.hasFocus, isFalse);
      },
    );

    testWidgets(
      'dragging CvGeneratorScreen form ListView dismisses active TextField focus',
      (tester) async {
        AppLocale.languageCode.value = 'en';
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              cvApiServiceProvider.overrideWithValue(_FakeCvApi()),
              cvDraftStoreProvider.overrideWithValue(_FakeDraftStore()),
            ],
            child: MaterialApp(
              theme: AppTheme.lightFor(arabic: false),
              locale: const Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: const CvGeneratorScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final listView = tester.widget<ListView>(find.byType(ListView).first);
        expect(
          listView.keyboardDismissBehavior,
          ScrollViewKeyboardDismissBehavior.onDrag,
        );

        final firstField = find.byType(TextField).first;
        final fieldFocusNode = tester
            .widget<EditableText>(
              find.descendant(
                of: firstField,
                matching: find.byType(EditableText),
              ),
            )
            .focusNode;

        await tester.tap(firstField);
        await tester.pump();
        expect(fieldFocusNode.hasFocus, isTrue);

        await tester.drag(find.byType(ListView).first, const Offset(0, -180));
        await tester.pumpAndSettle();
        expect(fieldFocusNode.hasFocus, isFalse);
      },
    );
  });
}
