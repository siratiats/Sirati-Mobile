import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/shared/layout/adaptive_layout.dart';

void main() {
  Future<AdaptiveLayout> pumpAdaptiveLayout(
    WidgetTester tester, {
    required Size size,
    List<DisplayFeature> displayFeatures = const <DisplayFeature>[],
  }) async {
    late AdaptiveLayout resolved;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(
            size: size,
            displayFeatures: displayFeatures,
          ),
          child: Builder(
            builder: (context) {
              resolved = AdaptiveLayout.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    return resolved;
  }

  group('AdaptiveLayout breakpoints and invariants', () {
    testWidgets('classifies canonical device sizes correctly', (tester) async {
      final cases = <({
        Size size,
        WindowSizeClass sizeClass,
        bool rail,
        bool masterDetail,
        int columns,
        double maxWidth,
      })>[
        (
          size: const Size(320, 568),
          sizeClass: WindowSizeClass.compact,
          rail: false,
          masterDetail: false,
          columns: 1,
          maxWidth: double.infinity,
        ),
        (
          size: const Size(390, 844),
          sizeClass: WindowSizeClass.compact,
          rail: false,
          masterDetail: false,
          columns: 1,
          maxWidth: double.infinity,
        ),
        (
          size: const Size(780, 840),
          sizeClass: WindowSizeClass.medium,
          rail: true,
          masterDetail: false,
          columns: 2,
          maxWidth: 680,
        ),
        (
          size: const Size(1180, 820),
          sizeClass: WindowSizeClass.expanded,
          rail: true,
          masterDetail: true,
          columns: 3,
          maxWidth: 960,
        ),
      ];

      for (final testCase in cases) {
        final layout = await pumpAdaptiveLayout(tester, size: testCase.size);
        expect(layout.size, testCase.size);
        expect(layout.width, testCase.size.width);
        expect(layout.height, testCase.size.height);
        expect(layout.sizeClass, testCase.sizeClass);
        expect(layout.isCompact, testCase.sizeClass == WindowSizeClass.compact);
        expect(layout.isMedium, testCase.sizeClass == WindowSizeClass.medium);
        expect(
          layout.isExpanded,
          testCase.sizeClass == WindowSizeClass.expanded,
        );
        expect(layout.useNavigationRail, testCase.rail);
        expect(layout.useMasterDetail, testCase.masterDetail);
        expect(layout.gridColumns, testCase.columns);
        expect(layout.contentMaxWidth, testCase.maxWidth);
      }
    });

    testWidgets('enforces exact boundary transitions at 599/600 and 839/840',
        (tester) async {
      final at599 = await pumpAdaptiveLayout(tester, size: const Size(599, 800));
      expect(at599.sizeClass, WindowSizeClass.compact);
      expect(at599.isCompact, isTrue);
      expect(at599.useNavigationRail, isFalse);
      expect(at599.useMasterDetail, isFalse);
      expect(at599.gridColumns, 1);
      expect(at599.contentMaxWidth, double.infinity);

      final at599Point99 =
          await pumpAdaptiveLayout(tester, size: const Size(599.99, 800));
      expect(at599Point99.sizeClass, WindowSizeClass.compact);
      expect(at599Point99.useNavigationRail, isFalse);

      final at600 = await pumpAdaptiveLayout(tester, size: const Size(600, 800));
      expect(at600.sizeClass, WindowSizeClass.medium);
      expect(at600.isMedium, isTrue);
      expect(at600.useNavigationRail, isTrue);
      expect(at600.useMasterDetail, isFalse);
      expect(at600.gridColumns, 2);
      expect(at600.contentMaxWidth, 680);

      final at839 = await pumpAdaptiveLayout(tester, size: const Size(839, 800));
      expect(at839.sizeClass, WindowSizeClass.medium);
      expect(at839.isMedium, isTrue);
      expect(at839.useNavigationRail, isTrue);
      expect(at839.useMasterDetail, isFalse);
      expect(at839.gridColumns, 2);
      expect(at839.contentMaxWidth, 680);

      final at839Point99 =
          await pumpAdaptiveLayout(tester, size: const Size(839.99, 800));
      expect(at839Point99.sizeClass, WindowSizeClass.medium);
      expect(at839Point99.useMasterDetail, isFalse);

      final at840 = await pumpAdaptiveLayout(tester, size: const Size(840, 800));
      expect(at840.sizeClass, WindowSizeClass.expanded);
      expect(at840.isExpanded, isTrue);
      expect(at840.useNavigationRail, isTrue);
      expect(at840.useMasterDetail, isTrue);
      expect(at840.gridColumns, 3);
      expect(at840.contentMaxWidth, 960);
    });

    test('monotonicity and mutual exclusivity invariants across arbitrary widths',
        () {
      var prevColumns = 0;
      for (final width in <double>[
        100,
        320,
        480,
        599.5,
        600,
        720,
        839.5,
        840,
        1024,
        1440,
        2560,
      ]) {
        final layout = AdaptiveLayout(size: Size(width, 900));
        final activeFlags = [
          layout.isCompact,
          layout.isMedium,
          layout.isExpanded,
        ].where((flag) => flag).length;
        expect(activeFlags, 1, reason: 'width=$width must match one sizeClass');
        expect(
          layout.gridColumns,
          greaterThanOrEqualTo(prevColumns),
          reason: 'gridColumns must be monotonic with width',
        );
        prevColumns = layout.gridColumns;
        expect(layout.useNavigationRail, width >= 600);
        expect(layout.useMasterDetail, width >= 840);
        if (layout.useMasterDetail) {
          expect(layout.useNavigationRail, isTrue);
        }
      }
    });
  });

  group('AdaptiveLayout.verticalHingeBounds', () {
    testWidgets('returns null when there are no display features',
        (tester) async {
      final layout =
          await pumpAdaptiveLayout(tester, size: const Size(780, 840));
      expect(layout.verticalHingeBounds, isNull);
    });

    testWidgets('detects vertical hinge splitting left-right', (tester) async {
      const hingeBounds = Rect.fromLTWH(380, 0, 20, 840);
      final layout = await pumpAdaptiveLayout(
        tester,
        size: const Size(780, 840),
        displayFeatures: const <DisplayFeature>[
          DisplayFeature(
            bounds: hingeBounds,
            type: DisplayFeatureType.hinge,
            state: DisplayFeatureState.postureHalfOpened,
          ),
        ],
      );
      expect(layout.verticalHingeBounds, hingeBounds);
    });

    testWidgets('detects zero-width vertical fold splitting left-right',
        (tester) async {
      const foldBounds = Rect.fromLTWH(390, 0, 0, 840);
      final layout = await pumpAdaptiveLayout(
        tester,
        size: const Size(780, 840),
        displayFeatures: const <DisplayFeature>[
          DisplayFeature(
            bounds: foldBounds,
            type: DisplayFeatureType.fold,
            state: DisplayFeatureState.postureHalfOpened,
          ),
        ],
      );
      expect(layout.verticalHingeBounds, foldBounds);
    });

    testWidgets('ignores horizontal hinges and non-fold display features',
        (tester) async {
      final layout = await pumpAdaptiveLayout(
        tester,
        size: const Size(780, 840),
        displayFeatures: const <DisplayFeature>[
          DisplayFeature(
            bounds: Rect.fromLTWH(0, 410, 780, 20),
            type: DisplayFeatureType.hinge,
            state: DisplayFeatureState.postureHalfOpened,
          ),
          DisplayFeature(
            bounds: Rect.fromLTWH(380, 0, 12, 60),
            type: DisplayFeatureType.cutout,
            state: DisplayFeatureState.unknown,
          ),
          DisplayFeature(
            bounds: Rect.fromLTWH(380, 0, 10, 840),
            type: DisplayFeatureType.unknown,
            state: DisplayFeatureState.unknown,
          ),
        ],
      );
      expect(layout.verticalHingeBounds, isNull);
    });
  });

  void setViewport(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  group('FoldAwareSubScreen', () {
    testWidgets('confines child to one sub-screen without crossing hinge',
        (tester) async {
      setViewport(tester, const Size(780, 840));
      const hingeBounds = Rect.fromLTWH(380, 0, 20, 840);
      const childKey = Key('fold-child');

      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: MediaQueryData(
              size: Size(780, 840),
              displayFeatures: <DisplayFeature>[
                DisplayFeature(
                  bounds: hingeBounds,
                  type: DisplayFeatureType.hinge,
                  state: DisplayFeatureState.postureHalfOpened,
                ),
              ],
            ),
            child: FoldAwareSubScreen(
              anchorPoint: Offset(100, 100),
              child: SizedBox.expand(key: childKey),
            ),
          ),
        ),
      );

      expect(find.byType(DisplayFeatureSubScreen), findsOneWidget);
      final leftRect = tester.getRect(find.byKey(childKey));
      expect(leftRect.left, 0);
      expect(leftRect.right, lessThanOrEqualTo(hingeBounds.left));

      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: MediaQueryData(
              size: Size(780, 840),
              displayFeatures: <DisplayFeature>[
                DisplayFeature(
                  bounds: hingeBounds,
                  type: DisplayFeatureType.hinge,
                  state: DisplayFeatureState.postureHalfOpened,
                ),
              ],
            ),
            child: FoldAwareSubScreen(
              anchorPoint: Offset(600, 100),
              child: SizedBox.expand(key: childKey),
            ),
          ),
        ),
      );

      final rightRect = tester.getRect(find.byKey(childKey));
      expect(rightRect.left, greaterThanOrEqualTo(hingeBounds.right));
      expect(rightRect.right, 780);
    });
  });

  group('AdaptiveContentWidth', () {
    Future<Rect> pumpContentBox(
      WidgetTester tester, {
      required Size viewportSize,
      double? maxWidth,
      EdgeInsetsGeometry? padding,
    }) async {
      setViewport(tester, viewportSize);
      const boxKey = Key('adaptive-box');
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: MediaQueryData(size: viewportSize),
            child: AdaptiveContentWidth(
              maxWidth: maxWidth,
              padding: padding,
              child: const SizedBox(
                key: boxKey,
                width: double.infinity,
                height: 100,
              ),
            ),
          ),
        ),
      );
      return tester.getRect(find.byKey(boxKey));
    }

    testWidgets('stays full-width on compact screens', (tester) async {
      final rect = await pumpContentBox(
        tester,
        viewportSize: const Size(390, 844),
      );
      expect(rect.left, 0);
      expect(rect.width, 390);
    });

    testWidgets('centers and constrains to 680 on medium screens',
        (tester) async {
      final rect = await pumpContentBox(
        tester,
        viewportSize: const Size(780, 840),
      );
      expect(rect.width, 680);
      expect(rect.left, 50);
      expect(rect.right, 730);
    });

    testWidgets('centers and constrains to 960 on expanded screens',
        (tester) async {
      final rect = await pumpContentBox(
        tester,
        viewportSize: const Size(1180, 820),
      );
      expect(rect.width, 960);
      expect(rect.left, 110);
      expect(rect.right, 1070);
    });

    testWidgets('respects custom maxWidth and padding overrides',
        (tester) async {
      final rect = await pumpContentBox(
        tester,
        viewportSize: const Size(1180, 820),
        maxWidth: 600,
        padding: const EdgeInsets.symmetric(horizontal: 20),
      );
      expect(rect.width, 560);
      expect(rect.left, 310);
      expect(rect.right, 870);
    });
  });
}
