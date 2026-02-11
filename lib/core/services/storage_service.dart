import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StorageService extends GetxService {
  SharedPreferences? _prefs;
  final RxList<Map<String, dynamic>> favorites = <Map<String, dynamic>>[].obs;
  final RxBool hasPurchased = false.obs;
  final RxBool hasCompletedOnboarding = false.obs;
  final RxString languageCode = 'en'.obs;
  final RxString countryCode = 'US'.obs;
  bool _initialized = false;

  Future<StorageService> init() async {
    if (_initialized) return this;
    
    try {
      _prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 3));
      _loadFavorites();
      _loadSubscriptionStatus();
      _loadOnboardingStatus();
      _loadLanguage();
      _initialized = true;
    } catch (e) {
      debugPrint('StorageService init error: $e');
    }
    return this;
  }

  void _loadFavorites() {
    try {
      final String? favoritesString = _prefs?.getString('favorites');
      if (favoritesString != null) {
        final List<dynamic> decoded = jsonDecode(favoritesString);
        favorites.value = decoded.cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('Error loading favorites: $e');
    }
  }

  Future<void> addFavorite(double frequency, String name) async {
    final Map<String, dynamic> fav = {
      'frequency': frequency,
      'name': name,
      'id': DateTime.now().millisecondsSinceEpoch.toString(),
    };
    favorites.add(fav);
    await _saveFavorites();
  }

  Future<void> removeFavorite(String id) async {
    favorites.removeWhere((item) => item['id'] == id);
    await _saveFavorites();
  }

  Future<void> _saveFavorites() async {
    try {
      await _prefs?.setString('favorites', jsonEncode(favorites.toList()));
    } catch (e) {
      debugPrint('Error saving favorites: $e');
    }
  }

  bool isFavorite(double frequency) {
    return favorites.any((item) => item['frequency'] == frequency);
  }

  void _loadSubscriptionStatus() {
    try {
      hasPurchased.value = _prefs?.getBool('has_purchased') ?? false;
    } catch (e) {
      debugPrint('Error loading subscription: $e');
    }
  }

  Future<void> setSubscriptionStatus(bool purchased) async {
    hasPurchased.value = purchased;
    try {
      await _prefs?.setBool('has_purchased', purchased);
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
      languageCode.value = _prefs?.getString('language_code') ?? 'en';
      countryCode.value = _prefs?.getString('country_code') ?? 'US';
    } catch (e) {
      debugPrint('Error loading language: $e');
    }
  }

  Future<void> setLanguage(String langCode, String cntryCode) async {
    languageCode.value = langCode;
    countryCode.value = cntryCode;
    try {
      await _prefs?.setString('language_code', langCode);
      await _prefs?.setString('country_code', cntryCode);
    } catch (e) {
      debugPrint('Error saving language: $e');
    }
  }
}
