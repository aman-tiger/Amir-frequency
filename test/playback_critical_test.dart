import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hertz_frequency/core/data/tracks_data.dart';
import 'package:hertz_frequency/core/services/audio_service.dart';
import 'support/fake_audio_player.dart';

void main() {
  setUp(() {
    Get.testMode = true;
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(Get.reset);

  AudioService audio(FakeAudioPlayer player, {bool Function()? access}) =>
      Get.put(
        AudioService(
          player: player,
          accessCheck: access ?? () => true,
          configureSession: () async {},
        ),
      );

  testWidgets('prepared first session has Next without autoplay', (
    tester,
  ) async {
    final player = FakeAudioPlayer();
    final service = audio(player);
    await tester.pump();
    final queue = TracksData.getAllCategories().first.tracks;
    await service.setFrequency(
      queue.first.frequency,
      trackId: queue.first.id,
      newPlaylist: queue,
    );
    expect(service.hasNext, isTrue);
    expect(service.hasPrevious, isFalse);
    expect(player.plays, 0);
    await service.skipToNext();
    expect(service.currentTrackId.value, queue[1].id);
    expect(service.hasPrevious, isTrue);
    expect(player.plays, 1);
    await service.skipToPrevious();
    expect(service.currentTrackId.value, queue.first.id);
    expect(service.hasPrevious, isFalse);
  });

  testWidgets('fresh Player has a catalog queue before first Play', (
    tester,
  ) async {
    final player = FakeAudioPlayer();
    final service = audio(player);
    await tester.pump();
    expect(player.loaded, isEmpty);
    expect(player.plays, 0);
    expect(service.hasNext, isTrue);
    await service.skipToNext();
    expect(service.currentTrackId.value, service.playlist[1].id);
    expect(player.plays, 1);
  });

  testWidgets('CRITICAL latest track wins while a previous source is loading', (
    tester,
  ) async {
    final player = FakeAudioPlayer();
    final service = audio(player);
    await tester.pump();
    final gate = player.loadGate = Completer<void>();
    final first = service.playFrequency(3.5, trackId: 'velvet_night');
    await tester.pump();
    final second = service.playFrequency(18, trackId: 'laser_focus');
    final third = service.playFrequency(6, trackId: 'tranquil_stream');
    gate.complete();
    await Future.wait([first, second, third]);
    expect(service.currentTrackId.value, 'tranquil_stream');
    expect(player.plays, 1);
    expect(player.loaded, hasLength(2));
    expect(service.isLoading.value, isFalse);
  });

  testWidgets('CRITICAL Stop during load prevents delayed autoplay', (
    tester,
  ) async {
    final player = FakeAudioPlayer();
    final service = audio(player);
    await tester.pump();
    final gate = player.loadGate = Completer<void>();
    final loading = service.playFrequency(3.5, trackId: 'velvet_night');
    await tester.pump();
    final stopping = service.stopPlayback();
    gate.complete();
    await Future.wait([loading, stopping]);
    expect(player.plays, 0);
    expect(service.isPlaying.value, isFalse);
    expect(service.isLoading.value, isFalse);
  });

  testWidgets('CRITICAL access revoked during load never starts sound', (
    tester,
  ) async {
    var allowed = true;
    final player = FakeAudioPlayer();
    final service = audio(player, access: () => allowed);
    await tester.pump();
    final gate = player.loadGate = Completer<void>();
    final loading = service.playFrequency(3.5, trackId: 'velvet_night');
    await tester.pump();
    allowed = false;
    gate.complete();
    await loading;
    expect(player.plays, 0);
  });

  testWidgets('CRITICAL load failure is visible and a retry succeeds', (
    tester,
  ) async {
    final player = FakeAudioPlayer()..failLoad = true;
    final service = audio(player);
    await tester.pump();
    await service.playFrequency(3.5, trackId: 'velvet_night');
    expect(service.playbackError.value, 'playback_error');
    expect(player.plays, 0);
    player.failLoad = false;
    await service.startPlayback();
    expect(service.playbackError.value, isEmpty);
    expect(player.plays, 1);
  });

  testWidgets(
    'CRITICAL failed session initialization can retry without duplicate listeners',
    (tester) async {
      var attempts = 0;
      final player = FakeAudioPlayer();
      final service = Get.put(
        AudioService(
          player: player,
          accessCheck: () => true,
          configureSession: () async {
            if (++attempts == 1) throw StateError('session unavailable');
          },
        ),
      );
      await tester.pump();
      await service.startPlayback();
      expect(attempts, 2);
      expect(player.plays, 1);
      expect(service.isPlaying.value, isTrue);
    },
  );

  testWidgets(
    'CRITICAL Water Cancel stops with no replacement music or volume jump',
    (tester) async {
      final player = FakeAudioPlayer();
      final service = audio(player);
      await tester.pump();
      await service.setVolume(0.3);
      await service.startWaterEjection(15);
      expect(service.isWaterEjecting.value, isTrue);
      expect(player.lastVolume, 0.3);
      expect(player.plays, 1);
      await service.stopWaterEjection();
      expect(player.plays, 1);
      expect(service.isPlaying.value, isFalse);
      expect(service.isWaterEjecting.value, isFalse);
      expect((player.source as ConcatenatingAudioSource).children, isEmpty);
      await tester.pump(const Duration(seconds: 20));
      expect(player.plays, 1);
    },
  );

  testWidgets('CRITICAL Water Cancel during load cannot resume stale source', (
    tester,
  ) async {
    final player = FakeAudioPlayer();
    final service = audio(player);
    await tester.pump();
    final gate = player.loadGate = Completer<void>();
    final loading = service.startWaterEjection(30);
    await tester.pump();
    final stopping = service.stopWaterEjection();
    gate.complete();
    await Future.wait([loading, stopping]);
    expect(player.plays, 0);
    expect(service.isWaterEjecting.value, isFalse);
  });

  testWidgets(
    'CRITICAL invalid asset IDs never become arbitrary source paths',
    (tester) async {
      final player = FakeAudioPlayer();
      final service = audio(player);
      await tester.pump();
      for (final id in ['../../other', 'unknown', '123456']) {
        await service.playFrequency(5, trackId: id);
      }
      expect(player.loaded, isEmpty);
      expect(player.plays, 0);
      expect(service.playbackError.value, isNotEmpty);
    },
  );

  testWidgets(
    'MEDIUM exact queue identity is used for tracks sharing a frequency',
    (tester) async {
      final player = FakeAudioPlayer();
      final service = audio(player);
      await tester.pump();
      final tracks = [
        'gentle_meadow',
        'heart_resonance',
        'laser_focus',
      ].map((id) => TracksData.getTrackById(id)!).toList();
      await service.playFrequency(
        5,
        trackId: 'heart_resonance',
        newPlaylist: tracks,
      );
      expect(service.hasPrevious, isTrue);
      await service.skipToPrevious();
      expect(service.currentTrackId.value, 'gentle_meadow');
      expect(service.hasPrevious, isFalse);
      await service.skipToNext();
      expect(service.currentTrackId.value, 'heart_resonance');
      await service.skipToNext();
      expect(service.hasNext, isFalse);
    },
  );

  testWidgets('MEDIUM playback failure and invalid volume are handled', (
    tester,
  ) async {
    final player = FakeAudioPlayer()..failPlay = true;
    final service = audio(player);
    await tester.pump();
    await service.startPlayback();
    await tester.pump();
    expect(service.playbackError.value, isNotEmpty);
    await service.setVolume(double.nan);
    expect(service.volume.value.isFinite, isTrue);
    await service.setVolume(20);
    expect(player.lastVolume, 1);
    await service.setVolume(-1);
    expect(player.lastVolume, 0);
  });

  testWidgets(
    'CRITICAL listening timer expires at zero and handles delayed callbacks',
    (tester) async {
      var now = DateTime.utc(2026, 12, 4);
      final player = FakeAudioPlayer();
      final service = Get.put(
        AudioService(
          player: player,
          accessCheck: () => true,
          configureSession: () async {},
          now: () => now,
        ),
      );
      await tester.pump();
      await service.startPlayback();
      service.setTimer(1);
      now = now.add(const Duration(seconds: 60));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(service.remainingSeconds.value, 0);
      expect(service.isPlaying.value, isFalse);
    },
  );

  testWidgets(
    'CRITICAL paused timer does not count an hour away as listening',
    (tester) async {
      var now = DateTime.utc(2026, 12, 4);
      final player = FakeAudioPlayer();
      final service = Get.put(
        AudioService(
          player: player,
          accessCheck: () => true,
          configureSession: () async {},
          now: () => now,
        ),
      );
      await tester.pump();
      await service.startPlayback();
      service.setTimer(1);
      now = now.add(const Duration(seconds: 10));
      await service.togglePlay();
      expect(service.remainingSeconds.value, 50);
      now = now.add(const Duration(hours: 1));
      await tester.pump(const Duration(seconds: 2));
      expect(service.remainingSeconds.value, 50);
      await service.togglePlay();
      now = now.add(const Duration(seconds: 50));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(service.isPlaying.value, isFalse);
    },
  );

  testWidgets('CRITICAL concurrent requests share one session initialization', (
    tester,
  ) async {
    final player = FakeAudioPlayer();
    var attempts = 0;
    final gate = Completer<void>();
    final service = Get.put(
      AudioService(
        player: player,
        accessCheck: () => true,
        configureSession: () {
          attempts++;
          return gate.future;
        },
      ),
    );
    final first = service.startPlayback();
    final second = service.playFrequency(18, trackId: 'laser_focus');
    gate.complete();
    await Future.wait([first, second]);
    expect(attempts, 1);
    expect(player.plays, 1);
    expect(service.currentTrackId.value, 'laser_focus');
  });

  testWidgets(
    'CRITICAL disposal during source loading never starts audio and disposes once',
    (tester) async {
      final player = FakeAudioPlayer();
      final service = audio(player);
      await tester.pump();
      final gate = player.loadGate = Completer<void>();
      final loading = service.startPlayback();
      await tester.pump();
      service.onClose();
      service.onClose();
      gate.complete();
      await loading;
      expect(player.plays, 0);
      expect(player.disposals, 1);
    },
  );

  testWidgets(
    'MEDIUM Water stops at duration and clears failed loading state',
    (tester) async {
      var now = DateTime.utc(2026, 12, 4);
      final player = FakeAudioPlayer();
      final service = Get.put(
        AudioService(
          player: player,
          accessCheck: () => true,
          configureSession: () async {},
          now: () => now,
        ),
      );
      await tester.pump();
      await service.startWaterEjection(15);
      now = now.add(const Duration(seconds: 15));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(service.isWaterEjecting.value, isFalse);
      expect(player.plays, 1);
      player.failLoad = true;
      await service.startWaterEjection(30);
      expect(service.isWaterEjecting.value, isFalse);
      expect(service.isLoading.value, isFalse);
      expect(service.playbackError.value, isNotEmpty);
    },
  );
}
