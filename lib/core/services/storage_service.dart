import 'dart:convert';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding, Locale;
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_service.dart';
import '../data/tracks_data.dart';
import '../localization/locale_policy.dart';

class StorageService extends GetxService {
  StorageService({
    this.cloudRead,
    this.cloudWrite,
    this.enableCloudSync = true,
  });
  final Future<List<Map<String, dynamic>>?> Function()? cloudRead;
  final Future<void> Function(List<Map<String, dynamic>>)? cloudWrite;
  final bool enableCloudSync;
  SharedPreferences? _prefs;
  int _favoritesRevision = 0;
  final Set<String> _removedIds = {};
  Future<void> _saveTail = Future<void>.value();
  Future<void> _cloudSaveTail = Future<void>.value();
  String? _legacyBackup;
  Future<void> _localeSaveTail = Future<void>.value();
  static const _locales = LocalePolicy.supported;
  bool _closed = false;
  bool _cloudReady = false;
  final RxList<Map<String, dynamic>> favorites = <Map<String, dynamic>>[].obs;
  final RxBool hasPurchased = false.obs;
  final RxBool hasPreviouslyPurchased = false.obs;
  final RxBool hasCompletedOnboarding = false.obs;
  final RxString languageCode = 'en'.obs;
  final RxString countryCode = 'US'.obs;
  bool _initialized = false;

  Future<StorageService> init() async {
    if (_initialized) return this;

    try {
      _prefs = await SharedPreferences.getInstance().timeout(
        const Duration(seconds: 3),
      );
      _loadFavorites();
      _loadSubscriptionStatus();
      _loadOnboardingStatus();
      _loadLanguage();

      // Sync with cloud after local load
      if (enableCloudSync) unawaited(syncFavorites());

      _initialized = true;
    } catch (e) {
      debugPrint('StorageService init error: $e');
    }
    return this;
  }

  Future<void> syncFavorites() async {
    try {
      final revision = _favoritesRevision;
      // 1. Wait for FirebaseService to be registered
      FirebaseService? firebaseSync;
      int attempts = 0;
      while (cloudRead == null &&
          firebaseSync == null &&
          attempts < 10 &&
          !_closed) {
        if (Get.isRegistered<FirebaseService>()) {
          firebaseSync = Get.find<FirebaseService>();
          break;
        }
        await Future.delayed(const Duration(milliseconds: 500));
        attempts++;
      }

      if (_closed) return;
      if (firebaseSync == null && cloudRead == null) {
        debugPrint(
          'StorageService Cloud Sync Error: FirebaseService not ready after timeout.',
        );
        return;
      }

      // 2. Fetch from cloud
      final cloudFavs =
          await (cloudRead?.call() ?? firebaseSync!.fetchFavoritesFromCloud());
      // Unknown/error is not an empty server list. Never overwrite it blindly.
      if (_closed || cloudFavs == null) return;
      if (revision != _favoritesRevision) {
        unawaited(syncFavorites());
        return;
      }
      _cloudReady = true;
      final local = {for (final item in favorites) item['id'] as String: item};
      for (final item in normalizeFavorites(cloudFavs)) {
        final id = item['id'] as String;
        if (!_removedIds.contains(id)) local.putIfAbsent(id, () => item);
      }
      favorites.assignAll(local.values);
      await _saveFavorites();
      await flushCloudWrites();
    } catch (e) {
      debugPrint('StorageService Cloud Sync Error: $e');
    }
  }

  void _loadFavorites() {
    final original = _prefs?.getString('favorites');
    try {
      final String? favoritesString = original;
      _removedIds.addAll(_prefs?.getStringList('favorite_removed_ids') ?? []);
      if (favoritesString != null) {
        final raw = jsonDecode(favoritesString);
        final normalized = normalizeFavorites(raw);
        if (raw is! List || normalized.length != raw.length) {
          _legacyBackup = favoritesString;
        }
        favorites.assignAll(normalized);
      }
    } catch (e) {
      _legacyBackup = original;
      debugPrint('Error loading favorites: $e');
    }
  }

  Future<void> addFavorite(
    double frequency,
    String name, {
    String? trackId,
  }) async {
    if (!frequency.isFinite || frequency <= 0 || _closed) return;
    final catalog = trackId == null ? null : TracksData.getTrackById(trackId);
    final id = catalog?.id ?? trackId ?? 'custom:$frequency';
    if (favorites.any((item) => item['id'] == id)) return;
    final Map<String, dynamic> fav = {
      'frequency': catalog?.frequency ?? frequency,
      'name': catalog?.name ?? name,
      'id': id,
      'assetId': catalog?.id,
    };
    _removedIds.remove(id);
    _favoritesRevision++;
    favorites.add(fav);
    await _saveFavorites();
  }

  Future<void> removeFavorite(String id) async {
    _favoritesRevision++;
    _removedIds.add(id);
    favorites.removeWhere((item) => item['id'] == id);
    await _saveFavorites();
  }

  Future<void> _saveFavorites() async {
    final snapshot = favorites
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    final removed = _removedIds.toList();
    final next = _saveTail.then((_) async {
      if (_legacyBackup != null &&
          !(_prefs?.containsKey('favorites_legacy_backup') ?? false)) {
        await _prefs?.setString('favorites_legacy_backup', _legacyBackup!);
      }
      await _prefs?.setString('favorites', jsonEncode(snapshot));
      await _prefs?.setStringList('favorite_removed_ids', removed);
      if (!_cloudReady) return;
      // Local durability must never wait for a slow cloud request. Cloud writes
      // still remain ordered so an older snapshot cannot finish last.
      _cloudSaveTail = _cloudSaveTail
          .then((_) async {
            if (_closed) return;
            if (cloudWrite != null) {
              await cloudWrite!(snapshot);
            } else if (enableCloudSync && Get.isRegistered<FirebaseService>()) {
              await Get.find<FirebaseService>().syncFavoritesToCloud(snapshot);
            }
          })
          .catchError((Object e) {
            debugPrint('Favorite cloud sync failed: $e');
          });
    });
    _saveTail = next.catchError((Object e) {
      debugPrint('Error saving favorites: $e');
    });
    await _saveTail;
  }

  Future<void> flushCloudWrites() => _cloudSaveTail;

  bool isFavorite(double frequency, {String? trackId}) {
    if (trackId != null && trackId.isNotEmpty) {
      return favorites.any((item) => item['id'] == trackId);
    }
    return favorites.any((item) => item['frequency'] == frequency);
  }

  /// Preserve unknown legacy entries rather than silently dropping user data.
  /// Only unambiguous legacy matches migrate to a catalog identity.
  static List<Map<String, dynamic>> normalizeFavorites(Object? raw) {
    if (raw is! List) return [];
    final result = <String, Map<String, dynamic>>{};
    for (final value in raw) {
      if (value is! Map) continue;
      final frequency = value['frequency'];
      final id = value['id'];
      final name = value['name'];
      if (frequency is! num ||
          !frequency.isFinite ||
          frequency <= 0 ||
          id is! String ||
          id.isEmpty ||
          name is! String) {
        continue;
      }
      var track = TracksData.getTrackById(id);
      if (track == null && double.tryParse(id) != null) {
        final matches = TracksData.getAllTracks().where(
          (t) => t.frequency == frequency && t.name == name,
        );
        if (matches.length == 1) track = matches.single;
      }
      final key = track?.id ?? id;
      result[key] = {
        'id': key,
        'name': track?.name ?? name,
        'frequency': track?.frequency ?? frequency.toDouble(),
        'assetId': track?.id,
      };
    }
    return result.values.toList();
  }

  void _loadSubscriptionStatus() {
    try {
      hasPurchased.value = false; // Qonversion must verify on each cold launch.
      hasPreviouslyPurchased.value =
          _prefs?.getBool('has_previously_purchased') ?? false;
    } catch (e) {
      debugPrint('Error loading subscription: $e');
    }
  }

  Future<void> setSubscriptionStatus(bool purchased) async {
    hasPurchased.value = purchased;
    if (purchased) {
      hasPreviouslyPurchased.value = true;
    }
    try {
      await _prefs?.setBool('has_purchased', purchased);
      if (purchased) {
        await _prefs?.setBool('has_previously_purchased', true);
      }
    } catch (e) {
      debugPrint('Error saving subscription: $e');
    }
  }

  bool get isPremiumUser => hasPurchased.value;

  void _loadOnboardingStatus() {
    try {
      hasCompletedOnboarding.value =
          _prefs?.getBool('onboarding_completed') ?? false;
    } catch (e) {
      debugPrint('Error loading onboarding status: $e');
    }
  }

  Future<void> setOnboardingCompleted(bool completed) async {
    hasCompletedOnboarding.value = completed;
    try {
      await _prefs?.setBool('onboarding_completed', completed);
    } catch (e) {
      debugPrint('Error saving onboarding status: $e');
    }
  }

  Future<void> setUserEngaged(bool engaged) async {
    try {
      await _prefs?.setBool('user_engaged', engaged);
    } catch (e) {
      debugPrint('Error saving user engagement: $e');
    }
  }

  bool getUserEngagement() {
    try {
      return _prefs?.getBool('user_engaged') ?? false;
    } catch (e) {
      return false;
    }
  }

  bool shouldShowPaywall2() {
    return getUserEngagement();
  }

  void _loadLanguage() {
    try {
      final pair = _prefs?.getString('app_locale')?.split('_');
      if (pair != null &&
          pair.length == 2 &&
          _locales.contains(pair.join('_'))) {
        languageCode.value = pair[0];
        countryCode.value = pair[1];
        return;
      }
      final savedLanguage = _prefs?.getString('language_code');
      final savedCountry = _prefs?.getString('country_code');
      if (_locales.contains('${savedLanguage}_$savedCountry')) {
        languageCode.value = savedLanguage!;
        countryCode.value = savedCountry!;
        return;
      }
      List<Locale> preferred;
      try {
        preferred = WidgetsBinding.instance.platformDispatcher.locales;
      } catch (_) {
        // Storage-only tests may not have a widgets binding. Production startup
        // initializes one before StorageService.
        preferred = PlatformDispatcher.instance.locales;
      }
      final resolved = LocalePolicy.resolve(preferred);
      languageCode.value = resolved.languageCode;
      countryCode.value = resolved.countryCode!;
    } catch (e) {
      debugPrint('Error loading language: $e');
    }
  }

  Future<void> setLanguage(String langCode, String cntryCode) async {
    if (!_locales.contains('${langCode}_$cntryCode')) return;
    languageCode.value = langCode;
    countryCode.value = cntryCode;
    final next = _localeSaveTail.then((_) async {
      // Atomic pair is authoritative; keep old fields for backward compatibility.
      await _prefs?.setString('app_locale', '${langCode}_$cntryCode');
      await _prefs?.setString('language_code', langCode);
      await _prefs?.setString('country_code', cntryCode);
    });
    _localeSaveTail = next.catchError((Object e) {
      debugPrint('Error saving language: $e');
    });
    await _localeSaveTail;
  }

  @override
  void onClose() {
    _closed = true;
    super.onClose();
  }
}
