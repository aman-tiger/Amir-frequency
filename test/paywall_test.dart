import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qonversion_flutter/qonversion_flutter.dart';
import 'package:hertz_frequency/core/services/qonversion_service.dart';
import 'package:hertz_frequency/features/subscription/views/paywall_screen.dart';
import 'package:hertz_frequency/features/subscription/views/locked_screen.dart';
import 'package:hertz_frequency/features/onboarding/onboarding_copy.dart';

class FakeAccess extends QonversionService {
  bool active = false;
  bool restoreActive = false;
  int checks = 0;
  Completer<void>? refreshGate;
  @override
  bool get hasAccess => active;
  @override
  Future<void> updatePurchaseStatus() async {
    checks++;
    if (refreshGate != null) await refreshGate!.future;
  }

  @override
  Future<bool> restorePurchases() async {
    active = restoreActive;
    return active;
  }
}

class FakeNoCodes extends Fake implements NoCodes {
  final shown = StreamController<NoCodesScreenShownEvent>.broadcast(sync: true);
  final finished = StreamController<NoCodesFinishedEvent>.broadcast(sync: true);
  final actionFinished = StreamController<NoCodesActionFinishedEvent>.broadcast(
    sync: true,
  );
  final failed = StreamController<NoCodesScreenFailedToLoadEvent>.broadcast(
    sync: true,
  );
  final actionFailed = StreamController<NoCodesActionFailedEvent>.broadcast(
    sync: true,
  );
  final started = StreamController<NoCodesActionStartedEvent>.broadcast(
    sync: true,
  );
  int shows = 0;
  int loads = 0;
  Object? loadError;
  QNoCodeScreen? nextScreen;
  Completer<void>? configDelay;
  Completer<QNoCodeScreen>? delayedLoad;
  final List<String> calls = [];
  Map<String, String>? variables;
  @override
  Future<QNoCodeScreen> loadScreen(String contextKey) async {
    loads++;
    calls.add('load');
    if (loadError != null) throw loadError!;
    return delayedLoad != null
        ? delayedLoad!.future
        : nextScreen ??
              QNoCodeScreen(
                id: 'Q9SgP3MO',
                contextKey: contextKey,
                defaultSelectedProductId: 'year_premium',
              );
  }

  @override
  Future<void> close() async {}
  @override
  Stream<NoCodesScreenShownEvent> get screenShownStream => shown.stream;
  @override
  Stream<NoCodesFinishedEvent> get finishedStream => finished.stream;
  @override
  Stream<NoCodesActionFinishedEvent> get actionFinishedStream =>
      actionFinished.stream;
  @override
  Stream<NoCodesScreenFailedToLoadEvent> get screenFailedToLoadStream =>
      failed.stream;
  @override
  Stream<NoCodesActionFailedEvent> get actionFailedStream =>
      actionFailed.stream;
  @override
  Stream<NoCodesActionStartedEvent> get actionStartedStream => started.stream;
  @override
  Future<void> setScreenPresentationConfig(
    NoCodesPresentationConfig config, {
    String? contextKey,
  }) async {
    if (configDelay != null) await configDelay!.future;
  }

  @override
  Future<void> showScreen(
    String contextKey, {
    Map<String, String>? customVariables,
  }) async {
    calls.add('show');
    variables = customVariables;
    shows++;
  }

  Future<void> dispose() async {
    await Future.wait([
      shown.close(),
      finished.close(),
      actionFinished.close(),
      failed.close(),
      actionFailed.close(),
      started.close(),
    ]);
  }
}

void main() {
  setUp(() {
    Get.testMode = true;
    SharedPreferences.setMockInitialValues({});
    OnboardingCopy.register();
  });
  tearDown(Get.reset);
  Future<void> open(
    WidgetTester tester,
    FakeAccess service,
    FakeNoCodes native,
  ) async {
    Get.put<QonversionService>(service);
    await tester.pumpWidget(
      GetMaterialApp(
        locale: const Locale('en', 'US'),
        initialRoute: '/paywall',
        getPages: [
          GetPage(
            name: '/paywall',
            page: () => PaywallScreen(noCodes: native, service: service),
          ),
          GetPage(name: '/locked', page: () => const LockedScreen()),
          GetPage(
            name: '/main',
            page: () => const Scaffold(body: Text('ACTIVE CONTENT')),
          ),
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> cleanup(WidgetTester tester, FakeNoCodes native) async {
    await tester.pumpWidget(const SizedBox());
    await native.dispose();
  }

  test(
    'preloading is deduplicated, never presents, and keeps the default product',
    () async {
      final native = FakeNoCodes()..delayedLoad = Completer<QNoCodeScreen>();
      final service = QonversionService(noCodes: native);
      final first = service.preloadPaywall();
      final second = service.preloadPaywall();
      expect(identical(first, second), isTrue);
      expect(native.loads, 1);
      expect(native.shows, 0);
      native.delayedLoad!.complete(
        const QNoCodeScreen(
          id: 'Q9SgP3MO',
          contextKey: 'final_screen',
          defaultSelectedProductId: 'year_premium',
        ),
      );
      final screen = await first;
      await second;
      expect(screen.defaultSelectedProductId, 'year_premium');
      await service.showNoCodesPaywall(
        customVariables: {'primary_goal': 'focus'},
      );
      expect(native.loads, 1);
      expect(native.shows, 1);
      expect(native.variables, {'primary_goal': 'focus'});
      service.onClose();
      await native.dispose();
    },
  );
  test(
    'failed preloading can retry and a foreign context is rejected',
    () async {
      final native = FakeNoCodes()..loadError = StateError('offline');
      final service = QonversionService(noCodes: native);
      await service.warmUpPaywall();
      expect(native.shows, 0);
      native.loadError = null;
      native.nextScreen = const QNoCodeScreen(
        id: 'other',
        contextKey: 'unrelated',
      );
      await expectLater(service.preloadPaywall(), throwsStateError);
      native.nextScreen = null;
      final screen = await service.preloadPaywall();
      expect(screen.contextKey, 'final_screen');
      expect(native.loads, 3);
      service.onClose();
      await native.dispose();
    },
  );
  testWidgets('a screen dismissed during load is never presented later', (
    tester,
  ) async {
    final native = FakeNoCodes()..delayedLoad = Completer<QNoCodeScreen>();
    await open(tester, FakeAccess(), native);
    expect(native.shows, 0);
    await tester.pumpWidget(const SizedBox());
    native.delayedLoad!.complete(
      const QNoCodeScreen(id: 'Q9SgP3MO', contextKey: 'final_screen'),
    );
    await tester.pump();
    expect(native.shows, 0);
    await native.dispose();
  });
  testWidgets(
    'unavailable screen fails before native presentation and Retry works',
    (tester) async {
      final native = FakeNoCodes()..loadError = StateError('offline');
      await open(tester, FakeAccess(), native);
      expect(native.shows, 0);
      expect(find.text('Retry'), findsOneWidget);
      native.loadError = null;
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(native.shows, 1);
      expect(native.calls, ['load', 'load', 'show']);
      await cleanup(tester, native);
    },
  );
  testWidgets(
    'presentation configuration timeout leaves a usable Retry screen',
    (tester) async {
      final native = FakeNoCodes()..configDelay = Completer<void>();
      await open(tester, FakeAccess(), native);
      await tester.pump(const Duration(seconds: 11));
      expect(find.text('Retry'), findsOneWidget);
      expect(native.shows, 0);
      native.configDelay!.complete();
      native.configDelay = null;
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(native.shows, 1);
      await cleanup(tester, native);
    },
  );
  testWidgets('dismiss does not wait for an in-flight entitlement check', (
    tester,
  ) async {
    final service = FakeAccess()..refreshGate = Completer<void>();
    final native = FakeNoCodes();
    await open(tester, service, native);
    native.actionFinished.add(const NoCodesActionFinishedEvent());
    await tester.pump();
    expect(service.checks, 1);
    native.finished.add(const NoCodesFinishedEvent());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(Get.currentRoute, '/main');
    expect(service.hasAccess, isFalse);
    service.refreshGate!.complete();
    await tester.pump();
    expect(Get.currentRoute, '/main');
    await cleanup(tester, native);
  });
  testWidgets(
    'Close is visible by default and dismiss opens Home without granting access',
    (tester) async {
      final service = FakeAccess();
      final native = FakeNoCodes();
      await open(tester, service, native);
      expect(find.text('Close'), findsOneWidget);
      native.finished.add(const NoCodesFinishedEvent());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(Get.currentRoute, '/main');
      expect(service.hasAccess, isFalse);
      expect(Get.arguments, {'browseOnly': true});
      expect(service.checks, 0);
      expect(native.shows, 1); // no auto-reopen loop
      await cleanup(tester, native);
    },
  );
  testWidgets('action finished cannot unlock; dismiss opens browse-only Home', (
    tester,
  ) async {
    final service = FakeAccess();
    final native = FakeNoCodes();
    await open(tester, service, native);
    native.actionFinished.add(const NoCodesActionFinishedEvent());
    await tester.pump();
    expect(Get.currentRoute, '/paywall');
    native.finished.add(const NoCodesFinishedEvent());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(Get.currentRoute, '/main');
    expect(service.hasAccess, isFalse);
    await cleanup(tester, native);
  });
  testWidgets(
    'confirmed entitlement opens main once for simultaneous callbacks',
    (tester) async {
      final service = FakeAccess()..active = true;
      final native = FakeNoCodes();
      await open(tester, service, native);
      native.actionFinished.add(const NoCodesActionFinishedEvent());
      native.finished.add(const NoCodesFinishedEvent());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(Get.currentRoute, '/main');
      expect(service.checks, 1);
      expect(find.text('ACTIVE CONTENT'), findsOneWidget);
      await cleanup(tester, native);
    },
  );
  testWidgets(
    'load failure provides Retry and Restore; retry keeps one set of listeners',
    (tester) async {
      final service = FakeAccess();
      final native = FakeNoCodes();
      await open(tester, service, native);
      native.failed.add(const NoCodesScreenFailedToLoadEvent());
      await tester.pump();
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Restore purchases'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(native.shows, 2);
      native.finished.add(const NoCodesFinishedEvent());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(service.checks, 0);
      expect(Get.currentRoute, '/main');
      await cleanup(tester, native);
    },
  );
  testWidgets(
    'load timeout cannot grant audio access and hardware Back opens Home',
    (tester) async {
      final service = FakeAccess();
      final native = FakeNoCodes();
      await open(tester, service, native);
      await tester.pump(const Duration(seconds: 21));
      expect(find.text('Retry'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(Get.currentRoute, '/main');
      expect(service.hasAccess, isFalse);
      await cleanup(tester, native);
    },
  );
  testWidgets(
    'Restore with no active entitlement stays locked; confirmed restore unlocks',
    (tester) async {
      final service = FakeAccess();
      final native = FakeNoCodes();
      await open(tester, service, native);
      native.failed.add(const NoCodesScreenFailedToLoadEvent());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Restore purchases'));
      await tester.pump();
      expect(Get.currentRoute, '/paywall');
      service.restoreActive = true;
      await tester.tap(find.text('Restore purchases'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(Get.currentRoute, '/main');
      await cleanup(tester, native);
    },
  );
}
