import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hertz_frequency/core/services/storage_service.dart';

Map<String, dynamic> favorite(String id, double frequency, String name) => {
  'id': id,
  'frequency': frequency,
  'name': name,
};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(Get.reset);

  test(
    'CRITICAL slow cloud writes never block saving new local favorites',
    () async {
      final gate = Completer<void>();
      final storage = await StorageService(
        enableCloudSync: false,
        cloudRead: () async => [],
        cloudWrite: (_) => gate.future,
      ).init();
      final syncing = storage.syncFavorites();
      await Future<void>.delayed(Duration.zero);
      await storage.addFavorite(18, 'Laser Focus', trackId: 'laser_focus');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('favorites'), contains('laser_focus'));
      gate.complete();
      await syncing;
      await storage.flushCloudWrites();
      storage.onClose();
    },
  );

  test(
    'CRITICAL malformed persisted data is backed up before replacement',
    () async {
      SharedPreferences.setMockInitialValues({'favorites': 'broken-json'});
      final storage = await StorageService(enableCloudSync: false).init();
      await storage.addFavorite(18, 'Laser Focus', trackId: 'laser_focus');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('favorites_legacy_backup'), 'broken-json');
      expect(jsonDecode(prefs.getString('favorites')!), hasLength(1));
      storage.onClose();
    },
  );

  test(
    'MEDIUM invalid locale is ignored and rapid language writes retain final pair',
    () async {
      final storage = await StorageService(enableCloudSync: false).init();
      await storage.setLanguage('zz', 'NO');
      expect(storage.languageCode.value, 'en');
      await Future.wait([
        storage.setLanguage('pt', 'BR'),
        storage.setLanguage('de', 'DE'),
      ]);
      final restored = await StorageService(enableCloudSync: false).init();
      expect(restored.languageCode.value, 'de');
      expect(restored.countryCode.value, 'DE');
      storage.onClose();
      restored.onClose();
    },
  );

  test(
    'CRITICAL favorites use IDs, preserving two tracks with the same frequency',
    () async {
      final storage = await StorageService(enableCloudSync: false).init();
      await storage.addFavorite(5, 'Gentle Meadow', trackId: 'gentle_meadow');
      await storage.addFavorite(
        5,
        'Heart Resonance',
        trackId: 'heart_resonance',
      );
      await storage.addFavorite(5, 'duplicate', trackId: 'heart_resonance');
      expect(storage.favorites, hasLength(2));
      await storage.removeFavorite('gentle_meadow');
      expect(storage.isFavorite(5, trackId: 'gentle_meadow'), isFalse);
      expect(storage.isFavorite(5, trackId: 'heart_resonance'), isTrue);
      final restored = await StorageService(enableCloudSync: false).init();
      expect(restored.favorites.single['id'], 'heart_resonance');
      storage.onClose();
      restored.onClose();
    },
  );

  test(
    'CRITICAL malformed entries do not destroy valid or unknown legacy favorites',
    () async {
      SharedPreferences.setMockInitialValues({
        'favorites': jsonEncode([
          favorite('1234', 3.5, 'Velvet Night'),
          favorite('unknown-legacy', 123, 'My sound'),
          {'id': 'broken', 'frequency': 'no', 'name': 'Bad'},
          null,
          favorite('velvet_night', 3.5, 'Velvet Night'),
        ]),
      });
      final storage = await StorageService(enableCloudSync: false).init();
      expect(storage.favorites.map((f) => f['id']), [
        'velvet_night',
        'unknown-legacy',
      ]);
      expect(storage.favorites.last['frequency'], 123.0);
      storage.onClose();
    },
  );

  test(
    'CRITICAL deleted favorites are not resurrected by stale cloud data',
    () async {
      final cloud = [favorite('velvet_night', 3.5, 'Velvet Night')];
      final writes = <List<Map<String, dynamic>>>[];
      final storage = await StorageService(
        enableCloudSync: false,
        cloudRead: () async => cloud,
        cloudWrite: (items) async {
          writes.add(items);
        },
      ).init();
      await storage.syncFavorites();
      await storage.removeFavorite('velvet_night');
      await storage.syncFavorites();
      expect(storage.favorites, isEmpty);
      expect(writes.last, isEmpty);
      final restarted = await StorageService(
        enableCloudSync: false,
        cloudRead: () async => cloud,
      ).init();
      await restarted.syncFavorites();
      expect(restarted.favorites, isEmpty);
      storage.onClose();
      restarted.onClose();
    },
  );

  test(
    'CRITICAL cloud failure never writes an assumed empty remote list',
    () async {
      var writes = 0;
      final storage = await StorageService(
        enableCloudSync: false,
        cloudRead: () async => null,
        cloudWrite: (_) async {
          writes++;
        },
      ).init();
      await storage.syncFavorites();
      await storage.addFavorite(3.5, 'Velvet Night', trackId: 'velvet_night');
      expect(writes, 0);
      final prefs = await SharedPreferences.getInstance();
      expect(jsonDecode(prefs.getString('favorites')!), hasLength(1));
      storage.onClose();
    },
  );

  test(
    'CRITICAL local removal while fetching cloud survives a late response',
    () async {
      final response = Completer<List<Map<String, dynamic>>?>();
      var reads = 0;
      final storage = await StorageService(
        enableCloudSync: false,
        cloudRead: () {
          reads++;
          if (reads == 1) return response.future;
          return Future.value([favorite('velvet_night', 3.5, 'Velvet Night')]);
        },
      ).init();
      await storage.addFavorite(3.5, 'Velvet Night', trackId: 'velvet_night');
      final sync = storage.syncFavorites();
      await storage.removeFavorite('velvet_night');
      response.complete([favorite('velvet_night', 3.5, 'Velvet Night')]);
      await sync;
      await Future<void>.delayed(Duration.zero);
      expect(storage.favorites, isEmpty);
      storage.onClose();
    },
  );

  test(
    'MEDIUM same-size different lists merge rather than discarding one side',
    () async {
      final storage = await StorageService(
        enableCloudSync: false,
        cloudRead: () async => [favorite('laser_focus', 18, 'Laser Focus')],
      ).init();
      await storage.addFavorite(3.5, 'Velvet Night', trackId: 'velvet_night');
      await storage.syncFavorites();
      expect(storage.favorites.map((f) => f['id']).toSet(), {
        'velvet_night',
        'laser_focus',
      });
      storage.onClose();
    },
  );

  test(
    'MEDIUM rapid mutations persist the final snapshot and locale pair',
    () async {
      final storage = await StorageService(enableCloudSync: false).init();
      await Future.wait([
        storage.addFavorite(3.5, 'Velvet Night', trackId: 'velvet_night'),
        storage.addFavorite(18, 'Laser Focus', trackId: 'laser_focus'),
        storage.removeFavorite('velvet_night'),
      ]);
      await storage.setLanguage('pt', 'BR');
      final restored = await StorageService(enableCloudSync: false).init();
      expect(restored.favorites.single['id'], 'laser_focus');
      expect(restored.languageCode.value, 'pt');
      expect(restored.countryCode.value, 'BR');
      storage.onClose();
      restored.onClose();
    },
  );
}
