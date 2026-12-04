import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:hertz_frequency/core/data/audio_assets.dart';
import 'package:hertz_frequency/core/data/tracks_data.dart';
import 'package:hertz_frequency/core/models/track_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'CRITICAL every resolved audio path is bundled; aliases preserve exact bytes',
    () async {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final bundled = manifest.listAssets().toSet();
      for (final track in TracksData.getAllTracks()) {
        final resolved = AudioAssets.forTrack(track.id);
        expect(bundled, contains(resolved), reason: track.id);
        expect(
          File(resolved).readAsBytesSync(),
          File('assets/audio/${track.id}.wav').readAsBytesSync(),
          reason: track.id,
        );
      }
      expect(bundled, contains('assets/audio/water_eject_4s.mp3'));
      expect(() => AudioAssets.forTrack('../../unknown'), throwsArgumentError);
    },
  );
  test(
    'catalog identities are unique and category ownership is consistent',
    () {
      final categories = TracksData.getAllCategories();
      final tracks = TracksData.getAllTracks();
      expect(categories, isNotEmpty);
      expect(tracks, isNotEmpty);
      expect(
        categories.map((category) => category.id).toSet(),
        hasLength(categories.length),
      );
      expect(tracks.map((track) => track.id).toSet(), hasLength(tracks.length));

      for (final category in categories) {
        expect(category.tracks, isNotEmpty, reason: category.id);
        for (final track in category.tracks) {
          expect(track.categoryId, category.id, reason: track.id);
          expect(track.frequency.isFinite, isTrue, reason: track.id);
          expect(track.frequency, greaterThan(0), reason: track.id);
          expect(TracksData.getTrackById(track.id)?.id, track.id);
        }
      }
      expect(TracksData.getTrackById('missing-track'), isNull);
      expect(TracksData.getCategoryById('missing-category'), isNull);
    },
  );

  test('every catalog track resolves to a nonempty PCM WAV asset', () {
    for (final track in TracksData.getAllTracks()) {
      final asset = File('assets/audio/${track.id}.wav');
      expect(asset.existsSync(), isTrue, reason: track.id);
      final bytes = asset.readAsBytesSync();
      expect(bytes.length, greaterThan(44), reason: track.id);
      expect(
        String.fromCharCodes(bytes.sublist(0, 4)),
        'RIFF',
        reason: track.id,
      );
      expect(
        String.fromCharCodes(bytes.sublist(8, 12)),
        'WAVE',
        reason: track.id,
      );

      final header = ByteData.sublistView(bytes);
      var offset = 12;
      var hasFormat = false;
      var hasSamples = false;
      while (offset + 8 <= bytes.length) {
        final chunk = String.fromCharCodes(bytes.sublist(offset, offset + 4));
        final length = header.getUint32(offset + 4, Endian.little);
        expect(
          offset + 8 + length,
          lessThanOrEqualTo(bytes.length),
          reason: '${track.id}: truncated $chunk',
        );
        if (chunk == 'fmt ') {
          expect(length, greaterThanOrEqualTo(16), reason: track.id);
          expect(
            header.getUint16(offset + 8, Endian.little),
            1,
            reason: '${track.id}: expected PCM',
          );
          expect(
            header.getUint16(offset + 10, Endian.little),
            anyOf(1, 2),
            reason: track.id,
          );
          expect(
            header.getUint32(offset + 12, Endian.little),
            greaterThan(0),
            reason: track.id,
          );
          hasFormat = true;
        }
        if (chunk == 'data' && length > 0) hasSamples = true;
        offset += 8 + length + (length.isOdd ? 1 : 0);
      }
      expect(hasFormat && hasSamples, isTrue, reason: track.id);
    }
  });

  test('catalog track identity survives persistence round trip', () {
    for (final track in TracksData.getAllTracks()) {
      final restored = Track.fromJson(track.toJson());
      expect(restored.toJson(), track.toJson(), reason: track.id);
    }
  });
}
