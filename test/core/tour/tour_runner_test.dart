import 'package:church_service_management_system/core/tour/tour.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late TourPreferences tourPrefs;
  late TourRunner runner;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    tourPrefs = TourPreferences(prefs);
    runner = TourRunner(preferences: tourPrefs);
  });

  tearDown(() {
    runner.dispose();
  });

  Widget buildHarness({
    required Size size,
    required double textScale,
    required void Function(BuildContext context) onReady,
  }) {
    return MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(textScale),
      ),
      child: MaterialApp(
        home: TourRegistryScope(
          child: Scaffold(
            body: Builder(
              builder: (context) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TourTarget(
                        id: 'target_1',
                        child: ElevatedButton(
                          onPressed: () {},
                          child: const Text('Target 1'),
                        ),
                      ),
                      const SizedBox(height: 24),
                      TourTarget(
                        id: 'target_2',
                        child: ElevatedButton(
                          onPressed: () {},
                          child: const Text('Target 2'),
                        ),
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton(
                        key: const Key('start_tour_btn'),
                        onPressed: () => onReady(context),
                        child: const Text('Start'),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  final sizes = [
    const Size(320, 642),
    const Size(360, 640),
    const Size(390, 844),
  ];
  final scales = [1.0, 1.3, 2.0];

  for (final size in sizes) {
    for (final scale in scales) {
      testWidgets(
        'renders without overflow at ${size.width.toInt()}x${size.height.toInt()} scale $scale',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          const tour = ScreenTour(
            screenId: 'test_screen',
            steps: [
              TourStepDef(
                targetId: 'target_1',
                titleAr: 'الخطوة الأولى',
                bodyAr: 'هذا نص تجريبي طويل نسبياً للتحقق من عدم وجود تجاوز في الشاشة.',
              ),
            ],
          );

          await tester.pumpWidget(
            buildHarness(
              size: size,
              textScale: scale,
              onReady: (ctx) => runner.enqueue(ctx, tour, role: 'servant'),
            ),
          );

          await tester.tap(find.byKey(const Key('start_tour_btn')));
          await tester.pumpAndSettle();

          expect(find.text('تخطي الجولة'), findsOneWidget);
          expect(find.text('الخطوة الأولى'), findsOneWidget);

          final skipBox = tester.getSize(find.text('تخطي الجولة'));
          expect(skipBox.width, greaterThan(0));

          await tester.tap(find.text('تخطي الجولة'));
          await tester.pumpAndSettle();
          expect(runner.isRunning, isFalse);
        },
      );
    }
  }

  testWidgets('marks seen at start and Replay clears & re-runs', (tester) async {
    const tour = ScreenTour(
      screenId: 'home',
      steps: [
        TourStepDef(
          targetId: 'target_1',
          titleAr: 'مرحباً',
          bodyAr: 'وصف الخطوة',
        ),
      ],
    );

    late BuildContext capturedContext;
    await tester.pumpWidget(
      buildHarness(
        size: const Size(390, 844),
        textScale: 1.0,
        onReady: (ctx) {
          capturedContext = ctx;
          runner.enqueue(ctx, tour, role: 'admin');
        },
      ),
    );

    await tester.tap(find.byKey(const Key('start_tour_btn')));
    await tester.pumpAndSettle();

    expect(tourPrefs.isSeen('home', 'admin'), isTrue);

    await tester.tap(find.text('تخطي الجولة'));
    await tester.pumpAndSettle();

    // Enqueue again without forceReplay -> should not run.
    await runner.enqueue(capturedContext, tour, role: 'admin');
    await tester.pumpAndSettle();
    expect(runner.isRunning, isFalse);

    // Enqueue with forceReplay -> should run.
    await runner.enqueue(
      capturedContext,
      tour,
      role: 'admin',
      forceReplay: true,
    );
    await tester.pumpAndSettle();
    expect(find.text('مرحباً'), findsOneWidget);

    await tester.tap(find.text('تخطي الجولة'));
    await tester.pumpAndSettle();
  });


  testWidgets('manual replay request starts once when automatic tours are disabled', (tester) async {
    const tour = ScreenTour(
      screenId: 'manual_replay',
      steps: [
        TourStepDef(
          targetId: 'target_1',
          titleAr: 'إعادة الجولة',
          bodyAr: 'تبدأ الجولة بطلب يدوي حتى عند إيقاف التلقائي.',
        ),
      ],
    );

    await tourPrefs.setAutoToursEnabled(false);
    await tourPrefs.requestReplayNextTour();

    await tester.pumpWidget(
      buildHarness(
        size: const Size(390, 844),
        textScale: 1.0,
        onReady: (ctx) => runner.enqueue(ctx, tour, role: 'admin'),
      ),
    );

    await tester.tap(find.byKey(const Key('start_tour_btn')));
    await tester.pumpAndSettle();

    expect(find.text('إعادة الجولة'), findsOneWidget);
    expect(tourPrefs.isSeen('manual_replay', 'admin'), isTrue);

    await tester.tap(find.text('تخطي الجولة'));
    await tester.pumpAndSettle();

    await runner.enqueue(
      tester.element(find.byKey(const Key('start_tour_btn'))),
      tour,
      role: 'admin',
    );
    await tester.pumpAndSettle();
    expect(runner.isRunning, isFalse);
  });


  testWidgets('system Back closes the active tour without popping the screen', (tester) async {
    const tour = ScreenTour(
      screenId: 'system_back_test',
      steps: [
        TourStepDef(
          targetId: 'target_1',
          titleAr: 'اختبار الرجوع',
          bodyAr: 'زر الرجوع يغلق الجولة فقط.',
        ),
      ],
    );

    await tester.pumpWidget(
      buildHarness(
        size: const Size(390, 844),
        textScale: 1.0,
        onReady: (ctx) => runner.enqueue(ctx, tour, role: 'admin'),
      ),
    );

    await tester.tap(find.byKey(const Key('start_tour_btn')));
    await tester.pumpAndSettle();

    expect(find.text('اختبار الرجوع'), findsOneWidget);
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();

    expect(runner.isRunning, isFalse);
    expect(find.text('اختبار الرجوع'), findsNothing);
    expect(find.byKey(const Key('start_tour_btn')), findsOneWidget);
  });

  testWidgets('queues automatic tours with a cooldown after the active tour', (tester) async {
    const firstTour = ScreenTour(
      screenId: 'queue_first',
      steps: [
        TourStepDef(
          targetId: 'target_1',
          titleAr: 'الجولة الأولى',
          bodyAr: 'تظهر الجولة الأولى قبل الثانية.',
        ),
      ],
    );
    const secondTour = ScreenTour(
      screenId: 'queue_second',
      steps: [
        TourStepDef(
          targetId: 'target_2',
          titleAr: 'الجولة الثانية',
          bodyAr: 'تبدأ بعد انتهاء مهلة الفصل بين الجولات.',
        ),
      ],
    );

    late BuildContext capturedContext;
    await tester.pumpWidget(
      buildHarness(
        size: const Size(390, 844),
        textScale: 1.0,
        onReady: (ctx) {
          capturedContext = ctx;
          runner.enqueue(ctx, firstTour, role: 'admin');
        },
      ),
    );

    await tester.tap(find.byKey(const Key('start_tour_btn')));
    await tester.pumpAndSettle();
    expect(find.text('الجولة الأولى'), findsOneWidget);

    await runner.enqueue(capturedContext, secondTour, role: 'admin');
    await tester.tap(find.text('تخطي الجولة'));
    await tester.pumpAndSettle();

    await tester.pump(const Duration(milliseconds: 450));
    expect(runner.isRunning, isFalse);
    expect(find.text('الجولة الثانية'), findsNothing);

    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(runner.isRunning, isTrue);
    expect(find.text('الجولة الثانية'), findsOneWidget);

    await tester.tap(find.text('تخطي الجولة'));
    await tester.pumpAndSettle();
  });

  testWidgets('Esc key closes active tour', (tester) async {
    const tour = ScreenTour(
      screenId: 'esc_test',
      steps: [
        TourStepDef(
          targetId: 'target_1',
          titleAr: 'اختبار الهروب',
          bodyAr: 'اضغط Esc للإغلاق',
        ),
      ],
    );

    await tester.pumpWidget(
      buildHarness(
        size: const Size(390, 844),
        textScale: 1.0,
        onReady: (ctx) => runner.enqueue(ctx, tour, role: 'servant'),
      ),
    );

    await tester.tap(find.byKey(const Key('start_tour_btn')));
    await tester.pumpAndSettle();
    expect(find.text('اختبار الهروب'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(runner.isRunning, isFalse);
    expect(find.text('اختبار الهروب'), findsNothing);
  });

  testWidgets('skips missing target and step exception gracefully',
      (tester) async {
    Object? capturedError;
    final errorRunner = TourRunner(
      preferences: tourPrefs,
      onStepError: (err, _) => capturedError = err,
    );
    addTearDown(errorRunner.dispose);

    final tour = ScreenTour(
      screenId: 'skip_test',
      steps: [
        const TourStepDef(
          targetId: 'non_existent_target',
          titleAr: 'مفقود',
          bodyAr: 'لن يظهر',
        ),
        TourStepDef(
          targetId: 'target_1',
          titleAr: 'خطأ',
          bodyAr: 'لن يظهر بسبب الخطأ',
          beforeStep: () => throw StateError('boom'),
        ),
        const TourStepDef(
          targetId: 'target_2',
          titleAr: 'الهدف الصحيح',
          bodyAr: 'تم الوصول بنجاح',
        ),
      ],
    );

    await tester.pumpWidget(
      buildHarness(
        size: const Size(390, 844),
        textScale: 1.0,
        onReady: (ctx) => errorRunner.enqueue(ctx, tour, role: 'servant'),
      ),
    );

    await tester.tap(find.byKey(const Key('start_tour_btn')));
    await tester.pumpAndSettle();

    expect(capturedError, isA<StateError>());
    expect(find.text('الهدف الصحيح'), findsOneWidget);

    await tester.tap(find.text('تخطي الجولة'));
    await tester.pumpAndSettle();
  });
}
