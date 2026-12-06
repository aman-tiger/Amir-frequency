import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hertz_frequency/core/data/tracks_data.dart';
import 'package:hertz_frequency/core/services/audio_access_policy.dart';
import 'package:hertz_frequency/core/services/audio_service.dart';
import 'package:hertz_frequency/core/services/qonversion_service.dart';
import 'support/fake_audio_player.dart';

class _Access extends QonversionService {
  @override
  bool get hasAccess => accessActive.value;
}

List<String> sourceIds(AudioSource? source) {
  if (source is ConcatenatingAudioSource) {
    return source.children.expand(sourceIds).toList();
  }
  return source is UriAudioSource ? [(source.tag as MediaItem).id] : [];
}

void main() {
  setUp(() {
    Get.testMode = true;
    SharedPreferences.setMockInitialValues({'has_purchased': true});
  });
  tearDown(Get.reset);

  AudioService create(FakeAudioPlayer player, {DateTime Function()? now}) =>
      Get.put(
        AudioService(player: player, configureSession: () async {}, now: now),
      );

  test('free IDs are exactly the first three catalog sounds, plus Water', () {
    expect(
      TracksData.getAllTracks().take(3).map((t) => t.id).toSet(),
      AudioAccessPolicy.freeTrackIds,
    );
    expect(AudioAccessPolicy.isFree('water_eject'), isTrue);
    expect(AudioAccessPolicy.isFree('laser_focus'), isFalse);
    expect(AudioAccessPolicy.isFree('unknown'), isFalse);
  });

  for (final track in TracksData.getAllTracks()) {
    testWidgets('no entitlement: exact access for ${track.id}', (tester) async {
      final player = FakeAudioPlayer();
      final audio = create(player);
      await tester.pump();
      await audio.playFrequency(
        track.frequency,
        trackId: track.id,
        newPlaylist: TracksData.getAllTracks(),
      );
      final free = AudioAccessPolicy.freeTrackIds.contains(track.id);
      expect(audio.canPlayTrack(track.id), free);
      expect(player.plays, free ? 1 : 0);
      expect(
        sourceIds(player.source),
        free ? AudioAccessPolicy.freeTrackIds.toList() : isEmpty,
      );
    });
  }

  testWidgets(
    'native Next/Previous sees only free sources, including after retry',
    (tester) async {
      final player = FakeAudioPlayer();
      final audio = create(player);
      await tester.pump();
      await audio.startPlayback();
      expect(sourceIds(player.source), AudioAccessPolicy.freeTrackIds.toList());
      await audio.skipToNext();
      expect(audio.currentTrackId.value, 'peaceful_drift');
      await audio.skipToNext();
      expect(audio.currentTrackId.value, 'amber_glow');
      expect(audio.hasNext, isFalse);
      await audio.skipToNext();
      expect(audio.currentTrackId.value, 'amber_glow');
      player.indexEvents.add(
        0,
      ); // The same index stream used by native controls.
      expect(audio.currentTrackId.value, 'velvet_night');
      player.failLoad = true;
      await audio.playFrequency(
        4,
        trackId: 'peaceful_drift',
        newPlaylist: TracksData.getAllTracks(),
      );
      expect(audio.canRetry, isTrue);
      player.failLoad = false;
      await audio.startPlayback();
      expect(sourceIds(player.source), AudioAccessPolicy.freeTrackIds.toList());
    },
  );

  for (final seconds in [15, 30, 60]) {
    testWidgets(
      'Water $seconds works offline without SDK and keeps volume/timer',
      (tester) async {
        var now = DateTime(2026);
        final player = FakeAudioPlayer();
        final audio = create(player, now: () => now);
        await tester.pump();
        await audio.setVolume(.35);
        await audio.startWaterEjection(seconds);
        expect(sourceIds(player.source), ['water_eject']);
        expect(player.plays, 1);
        expect(player.lastVolume, .35);
        await audio.togglePlay();
        await tester.pump(const Duration(seconds: 5));
        expect(audio.waterEjectRemainingSeconds.value, seconds);
        await audio.togglePlay();
        now = now.add(Duration(seconds: seconds));
        await tester.pump(Duration(seconds: seconds));
        await tester.pump();
        expect(audio.isWaterEjecting.value, isFalse);
        expect(sourceIds(player.source), isEmpty);
      },
    );
  }

  for (final id in ['laser_focus', 'velvet_night', 'water_eject']) {
    testWidgets('SDK revocation of $id keeps only free playback/source queue', (
      tester,
    ) async {
      final access = Get.put<QonversionService>(_Access());
      access.accessActive.value = true;
      final player = FakeAudioPlayer();
      final audio = create(player);
      await tester.pump();
      if (id == 'water_eject') {
        await audio.startWaterEjection(15);
      } else {
        final track = TracksData.getTrackById(id)!;
        await audio.playFrequency(
          track.frequency,
          trackId: id,
          newPlaylist: TracksData.getAllTracks(),
        );
      }
      access.accessActive.value = false;
      await tester.pump();
      await tester.pump();
      expect(
        sourceIds(player.source),
        id == 'laser_focus'
            ? isEmpty
            : id == 'water_eject'
            ? ['water_eject']
            : AudioAccessPolicy.freeTrackIds.toList(),
      );
      expect(audio.isPlaying.value, id != 'laser_focus');
      if (id == 'laser_focus') {
        final plays = player.plays;
        player.playingEvents.add(true); // Stale system resume must be rejected.
        await tester.pump();
        expect(audio.isPlaying.value, isFalse);
        await audio.startPlayback();
        expect(player.plays, plays);
        await audio.playFrequency(3.5, trackId: 'velvet_night');
        expect(audio.isPlaying.value, isTrue);
      }
      await audio.stopPlayback();
    });
  }

  testWidgets(
    'revocation during paid load cannot autoplay; free load remains usable',
    (tester) async {
      final access = Get.put<QonversionService>(_Access());
      access.accessActive.value = true;
      final player = FakeAudioPlayer();
      final audio = create(player);
      await tester.pump();
      final gate = player.loadGate = Completer<void>();
      final pending = audio.playFrequency(18, trackId: 'laser_focus');
      await tester.pump();
      access.accessActive.value = false;
      gate.complete();
      await pending;
      await tester.pump();
      expect(player.plays, 0);
      expect(sourceIds(player.source), isEmpty);
      final freeGate = player.loadGate = Completer<void>();
      final free = audio.playFrequency(4, trackId: 'peaceful_drift');
      await tester.pump();
      freeGate.complete();
      await free;
      expect(player.plays, 1);
    },
  );
}
