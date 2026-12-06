import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hertz_frequency/core/services/analytics_service.dart';
import 'package:qonversion_flutter/qonversion_flutter.dart';
import 'package:just_audio/just_audio.dart';
import 'package:hertz_frequency/core/services/qonversion_service.dart';
import 'package:hertz_frequency/core/services/audio_service.dart';
import 'package:hertz_frequency/features/subscription/models/paywall_presentation_policy.dart';
import 'support/paywall_products.dart';

class FakeQonversion extends Fake implements Qonversion {
  Map<String, QEntitlement> entitlements = {};
  bool fails = false;
  Map<String, dynamic> policy = {};
  bool eligibilityFails = false;
  QPurchaseResult? purchaseResult;
  final productMap = {
    'weekly_premium': paywallProduct('weekly_premium'),
    'year_premium': paywallProduct('year_premium', trial: true),
  };
  @override
  Future<Map<String, QProduct>> products() async => productMap;
  @override
  Future<Map<String, QEligibility>> checkTrialIntroEligibility(
    List<String> ids,
  ) async {
    if (eligibilityFails) throw StateError('eligibility offline');
    return {'year_premium': const QEligibility(QEligibilityStatus.eligible)};
  }

  @override
  Future<QRemoteConfig> remoteConfig({String? contextKey}) async {
    expect(contextKey, 'main_paywall');
    return QRemoteConfig.fromJson({
      'payload': policy,
      'source': {
        'id': 'test',
        'name': 'test',
        'type': 'unknown',
        'assignmentType': 'unknown',
      },
    });
  }

  @override
  Future<QPurchaseResult> purchaseWithResult(
    QProduct product, {
    QPurchaseOptions? purchaseOptions,
  }) async => purchaseResult!;
  @override
  Future<Map<String, QEntitlement>> checkEntitlements() async {
    if (fails) throw StateError('offline');
    return entitlements;
  }

  @override
  Future<Map<String, QEntitlement>> restore() => checkEntitlements();
}

class DeferredQonversion extends FakeQonversion {
  final requests = <Completer<Map<String, QEntitlement>>>[];
  @override
  Future<Map<String, QEntitlement>> checkEntitlements() {
    final request = Completer<Map<String, QEntitlement>>();
    requests.add(request);
    return request.future;
  }
}

QEntitlement entitlement({
  bool active = true,
  bool trial = false,
  bool canceled = false,
  DateTime? expiration,
}) => QEntitlement(
  'premium',
  'year_premium',
  canceled ? QEntitlementRenewState.canceled : QEntitlementRenewState.willRenew,
  QEntitlementSource.appStore,
  DateTime.now(),
  expiration ?? DateTime.now().add(const Duration(days: 1)),
  active,
  0,
  trial ? DateTime.now() : null,
  null,
  null,
  null,
  QEntitlementGrantType.purchase,
  null,
  [],
);

class CountingPlayer extends Fake implements AudioPlayer {
  int plays = 0;
  AudioSource? source;
  final playbackEvents = StreamController<bool>.broadcast(sync: true);
  @override
  Stream<bool> get playingStream => playbackEvents.stream;
  @override
  Stream<int?> get currentIndexStream => const Stream.empty();
  @override
  Stream<ProcessingState> get processingStateStream => const Stream.empty();
  @override
  ProcessingState get processingState => ProcessingState.ready;
  @override
  Stream<PlaybackEvent> get playbackEventStream => const Stream.empty();
  @override
  Future<void> seek(Duration? position, {int? index}) async {}
  @override
  Future<void> pause() async {
    playbackEvents.add(false);
  }

  @override
  AudioSource? get audioSource => source;
  @override
  Future<void> setLoopMode(LoopMode mode) async {}
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> setShuffleModeEnabled(bool enabled) async {}
  @override
  Future<void> stop() async {
    playbackEvents.add(false);
  }

  @override
  Future<void> dispose() => playbackEvents.close();
  int sources = 0;
  @override
  Future<void> play() async {
    plays++;
    playbackEvents.add(true);
  }

  @override
  Future<Duration?> setAudioSource(
    AudioSource source, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async {
    sources++;
    this.source = source;
    return null;
  }
}

class RecordingAnalytics extends AnalyticsService {
  final events = <String>[];
  @override
  void logEvent(String name, {Map<String, dynamic>? parameters}) {
    events.add(name);
  }
}

void main() {
  setUp(
    () => SharedPreferences.setMockInitialValues({'primary_goal': 'focus'}),
  );
  tearDown(Get.reset);
  test(
    'custom paywall consumes the SDK remote flag with a visible default',
    () async {
      final sdk = FakeQonversion();
      final service = QonversionService(client: sdk);
      expect(service.customPaywallCloseVisible, isTrue);
      await service.refreshPresentationPolicy();
      expect(service.customPaywallCloseVisible, isTrue);
      sdk.policy = {'paywall_close_visible': false};
      await service.refreshPresentationPolicy();
      expect(service.customPaywallCloseVisible, isFalse);
      expect(
        service.paywallCloseVisible,
        isTrue,
      ); // Legacy NoCodes capability fallback.
      sdk.policy = {'paywall_close_visible': true};
      await service.refreshPresentationPolicy();
      expect(service.customPaywallCloseVisible, isTrue);
      service.onClose();
    },
  );
  test(
    'custom paywall store metadata loads; unknown eligibility never advertises a trial',
    () async {
      final sdk = FakeQonversion();
      final service = QonversionService(client: sdk);
      final known = await service.loadPaywallCatalog();
      expect(known.hasVerifiedTrial(known.products.last), isTrue);
      sdk.eligibilityFails = true;
      final unknown = await service.loadPaywallCatalog();
      expect(unknown.hasVerifiedTrial(unknown.products.last), isFalse);
      expect(unknown.products.map((p) => p.qonversionId), [
        'weekly_premium',
        'year_premium',
      ]);
      service.onClose();
    },
  );
  for (final status in QPurchaseResultStatus.values) {
    test(
      'custom purchase SDK result $status respects verified entitlement',
      () async {
        final sdk = FakeQonversion()
          ..purchaseResult = QPurchaseResult(
            status: status,
            entitlements: {'premium': entitlement()},
            isFallbackGenerated: false,
            source: QPurchaseResultSource.api,
          );
        final service = QonversionService(client: sdk);
        await service.purchaseForPaywall(paywallProduct('year_premium'));
        expect(service.hasAccess, status == QPurchaseResultStatus.success);
        service.onClose();
      },
    );
  }
  test(
    'remote Close defaults safely; unsupported native dismiss cannot be hidden',
    () {
      for (final payload in <Map<String, dynamic>>[
        {},
        {'paywall_close_visible': null},
        {'paywall_close_visible': 'false'},
        {'paywall_close_visible': true},
      ]) {
        final policy = PaywallPresentationPolicy.fromPayload(payload);
        expect(policy.requestedCloseVisible, isTrue);
        expect(policy.closeVisible, isTrue);
      }
      final futurePolicy = PaywallPresentationPolicy.fromPayload({
        'paywall_close_visible': false,
      });
      expect(futurePolicy.requestedCloseVisible, isFalse);
      expect(
        futurePolicy.closeVisible,
        isTrue,
      ); // Honest capability fallback, not a fake implementation.
    },
  );
  for (final kind in [
    'none',
    'inactive',
    'active',
    'trial',
    'canceled-renewal',
    'expired',
  ]) {
    test('SDK entitlement policy: $kind', () async {
      final sdk = FakeQonversion();
      if (kind != 'none') {
        sdk.entitlements = {
          'premium': entitlement(
            active: kind != 'inactive',
            trial: kind == 'trial',
            canceled: kind == 'canceled-renewal',
            expiration: kind == 'expired'
                ? DateTime.now().subtract(const Duration(days: 1))
                : null,
          ),
        };
      }
      final service = QonversionService(client: sdk);
      await service.updatePurchaseStatus();
      expect(
        service.hasAccess,
        ['active', 'trial', 'canceled-renewal'].contains(kind),
      );
      service.onClose();
    });
  }
  test(
    'offline never unlocks a new user; retains verified unexpired session',
    () async {
      final sdk = FakeQonversion()..fails = true;
      final service = QonversionService(client: sdk);
      await service.updatePurchaseStatus();
      expect(service.hasAccess, isFalse);
      sdk.fails = false;
      sdk.entitlements = {'premium': entitlement()};
      await service.updatePurchaseStatus();
      sdk.fails = true;
      await service.updatePurchaseStatus();
      expect(service.hasAccess, isTrue);
      service.onClose();
    },
  );
  for (final status in [
    QPurchaseResultStatus.pending,
    QPurchaseResultStatus.userCanceled,
    QPurchaseResultStatus.error,
  ]) {
    test('$status with stale entitlements cannot unlock a new user', () {
      final service = QonversionService();
      expect(
        service.handlePurchaseResult(
          QPurchaseResult(
            status: status,
            entitlements: {'premium': entitlement()},
            isFallbackGenerated: false,
            source: QPurchaseResultSource.api,
          ),
        ),
        isFalse,
      );
      expect(service.hasAccess, isFalse);
      service.onClose();
    });
  }
  test('confirmed trial unlocks; missing active entitlement does not', () {
    final service = QonversionService();
    expect(
      service.handlePurchaseResult(
        QPurchaseResult(
          status: QPurchaseResultStatus.success,
          entitlements: {'premium': entitlement(trial: true)},
          isFallbackGenerated: false,
          source: QPurchaseResultSource.api,
        ),
      ),
      isTrue,
    );
    expect(
      service.handlePurchaseResult(
        const QPurchaseResult(
          status: QPurchaseResultStatus.success,
          entitlements: {},
          isFallbackGenerated: false,
          source: QPurchaseResultSource.api,
        ),
      ),
      isFalse,
    );
    service.onClose();
  });
  test('restore requires active SDK entitlement', () async {
    final sdk = FakeQonversion();
    final service = QonversionService(client: sdk);
    expect(await service.restorePurchases(), isFalse);
    sdk.entitlements = {'premium': entitlement()};
    expect(await service.restorePurchases(), isTrue);
    service.onClose();
  });
  testWidgets(
    'active audio plays; entitlement revocation stops and empties the native queue',
    (tester) async {
      final analytics = RecordingAnalytics();
      Get.put<AnalyticsService>(analytics);
      final sdk = FakeQonversion()..entitlements = {'premium': entitlement()};
      final service = Get.put(QonversionService(client: sdk));
      await service.updatePurchaseStatus();
      final player = CountingPlayer();
      final audio = Get.put(
        AudioService(player: player, configureSession: () async {}),
      );
      await tester.pump();
      await audio.playFrequency(18, trackId: 'laser_focus');
      await tester.pump();
      expect(player.plays, 1);
      expect(audio.isPlaying.value, isTrue);
      expect(analytics.events, ['First_Audio_After_Entitlement']);
      sdk.entitlements = {};
      await service.updatePurchaseStatus();
      await tester.pump();
      expect(audio.isPlaying.value, isFalse);
      expect(player.source, isA<ConcatenatingAudioSource>());
      expect((player.source as ConcatenatingAudioSource).children, isEmpty);
      await audio.startPlayback();
      expect(player.plays, 1);
      await Get.delete<AudioService>(force: true);
      service.onClose();
    },
  );
  test('late entitlement results cannot undo a newer revocation', () async {
    final sdk = DeferredQonversion();
    final service = QonversionService(client: sdk);
    final older = service.updatePurchaseStatus();
    final newer = service.updatePurchaseStatus();
    sdk.requests[1].complete({});
    await newer;
    sdk.requests[0].complete({'premium': entitlement()});
    await older;
    expect(service.hasAccess, isFalse);
    service.onClose();
  });
  test('a stale refresh cannot undo a confirmed purchase', () async {
    final sdk = DeferredQonversion();
    final service = QonversionService(client: sdk);
    final refresh = service.updatePurchaseStatus();
    service.handlePurchaseResult(
      QPurchaseResult(
        status: QPurchaseResultStatus.success,
        entitlements: {'premium': entitlement()},
        isFallbackGenerated: false,
        source: QPurchaseResultSource.api,
      ),
    );
    sdk.requests.single.complete({});
    await refresh;
    expect(service.hasAccess, isTrue);
    service.onClose();
  });
  test('entitlement refresh after disposal is ignored', () async {
    final sdk = DeferredQonversion();
    final service = QonversionService(client: sdk);
    final refresh = service.updatePurchaseStatus();
    service.onClose();
    sdk.requests.single.complete({'premium': entitlement()});
    await refresh;
    expect(service.hasAccess, isFalse);
  });
  test(
    'paid service entry points leave native audio untouched without Premium',
    () async {
      final player = CountingPlayer();
      final audio = AudioService(player: player, accessCheck: () => false);
      audio.currentTrackId.value = 'laser_focus';
      audio.binauralFrequency.value = 18;
      audio.playlist.clear();
      await audio.playFrequency(18, trackId: 'laser_focus');
      await audio.setFrequency(18, trackId: 'laser_focus');
      await audio.startPlayback();
      await audio.togglePlay();
      await audio.skipToNext();
      await audio.skipToPrevious();
      expect(player.plays, 0);
      expect(player.sources, 0);
      expect(audio.isWaterEjecting.value, isFalse);
      expect(audio.isPlaying.value, isFalse);
    },
  );
}
