import 'package:amplitude_flutter/configuration.dart';
import 'package:amplitude_flutter/events/base_event.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:amplitude_flutter/amplitude.dart';
import 'package:get/get.dart';

class AnalyticsService extends GetxService {
  late FirebaseAnalytics _firebaseAnalytics;
  late Amplitude _amplitude;

  Future<AnalyticsService> init() async {
    _firebaseAnalytics = FirebaseAnalytics.instance;
    _amplitude = Amplitude(
      Configuration(apiKey: '309b81a00acd02121c8190c7a230e212'),
    );
    return this;
  }

  void logEvent(String name, {Map<String, dynamic>? parameters}) {
    final sanitizedParameters = parameters?.map((key, value) {
      if (value is String || value is num) {
        return MapEntry(key, value);
      }
      return MapEntry(key, value.toString());
    });

    _firebaseAnalytics.logEvent(
      name: name,
      parameters: sanitizedParameters?.cast<String, Object>(),
    );
    _amplitude.track(
      BaseEvent(
        name,
        eventProperties: sanitizedParameters?.map(
          (k, v) => MapEntry(k, v as Object),
        ),
      ),
    );
  }

  void logScreenView(String screenName) {
    _firebaseAnalytics.logScreenView(screenName: screenName);
    _amplitude.track(
      BaseEvent('screen_view', eventProperties: {'screen_name': screenName}),
    );
  }

  void setUserProperty(String name, String value) {
    _firebaseAnalytics.setUserProperty(name: name, value: value);
  }
}
