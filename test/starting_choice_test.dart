import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hertz_frequency/core/services/audio_service.dart';
import 'package:hertz_frequency/core/services/qonversion_service.dart';
import 'package:hertz_frequency/core/services/storage_service.dart';
import 'package:hertz_frequency/features/home/controllers/home_controller.dart';
import 'package:hertz_frequency/features/home/views/main_shell.dart';
import 'package:hertz_frequency/main.dart' show AudioAccessMiddleware;

class StartingAccess extends QonversionService {
  StartingAccess(this.active);
  final bool active;
  @override
  bool get hasAccess => active;
}

class StartingAudio extends AudioService {
  String? selectedTrack;
  @override
  // The test adapter intentionally allocates no native player.
  // ignore: must_call_super
  void onInit() {}
  @override
  // ignore: must_call_super
  void onClose() {}
  @override
  Future<void> setFrequency(
    double targetFreq, {
    String? name,
    String? trackId,
  }) async {
    selectedTrack = trackId;
  }
}

void main() {
  setUp(() => Get.testMode = true);
  tearDown(Get.reset);
  for (final goal in ['speaker-check', 'frequencies', 'focus', 'wind-down']) {
    testWidgets(
      'active access opens the saved $goal starting choice without autoplay',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'primary_goal': goal,
          'session_context': 'before-bed',
          'preferred_sound_id': goal == 'focus'
              ? 'laser_focus'
              : 'velvet_night',
        });
        Get.put<QonversionService>(StartingAccess(true));
        Get.put<StorageService>(StorageService()..hasPurchased.value = true);
        final audio = StartingAudio();
        Get.put<AudioService>(audio);
        final home = Get.put(HomeController());
        final shell = Get.put(MainShellController());
        await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));
        await tester.pump();
        expect(shell.currentIndex.value, goal == 'speaker-check' ? 3 : 2);
        if (goal == 'focus' || goal == 'wind-down') {
          expect(
            home.selectedCategory.value?.id,
            goal == 'focus' ? 'mental_focus' : 'deep_rest',
          );
          expect(
            audio.selectedTrack,
            goal == 'focus' ? 'laser_focus' : 'velvet_night',
          );
        } else {
          expect(audio.selectedTrack, isNull);
        }
        expect(audio.isPlaying.value, isFalse);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'saved choices and a local purchased flag cannot bypass inactive entitlement',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'primary_goal': 'focus',
        'preferred_sound_id': 'laser_focus',
      });
      Get.put<QonversionService>(StartingAccess(false));
      Get.put<StorageService>(StorageService()..hasPurchased.value = true);
      final audio = StartingAudio();
      Get.put<AudioService>(audio);
      final shell = Get.put(MainShellController());
      await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));
      await tester.pump();
      expect(audio.selectedTrack, isNull);
      expect(shell.currentIndex.value, 0);
      expect(AudioAccessMiddleware().redirect('/main')?.name, '/locked');
      await tester.pumpWidget(const SizedBox());
    },
  );
  test('main deep link accepts only a verified active entitlement', () {
    expect(AudioAccessMiddleware().redirect('/main')?.name, '/locked');
    Get.put<QonversionService>(StartingAccess(true));
    expect(AudioAccessMiddleware().redirect('/main'), isNull);
  });
}
