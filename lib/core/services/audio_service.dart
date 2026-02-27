import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import '../models/track_model.dart';
import 'package:sound_generator/sound_generator.dart';
import 'package:sound_generator/wave_types.dart';

class AudioService extends GetxService {
  final RxBool isPlaying = false.obs;
  final RxDouble binauralFrequency = 10.0.obs;
  final RxDouble carrierFrequency = 300.0.obs;
  final RxDouble volume = 1.0.obs;
  final RxList<int> oneCycleData = <int>[].obs;
  final RxString currentTrackName = 'Custom Frequency'.obs;
  final RxList<Track> playlist = <Track>[].obs;
  final RxInt remainingSeconds = 0.obs;
  final RxString currentTrackId = ''.obs;
  final RxBool isWaterEjecting = false.obs;
  final RxInt waterEjectRemainingSeconds = 0.obs;
  Timer? _sleepTimer;
  Timer? _waterEjectTimer;
  bool _initialized = false;

  // Backup state for restoring after water ejection
  double? _prevBinauralFreq;
  double? _prevCarrierFreq;
  double? _prevVolume;
  String? _prevTrackName;
  String? _prevTrackId;
  WaveTypes _prevWaveType = WaveTypes.sinusoidal;
  bool _prevWasPlaying = false;

  @override
  void onInit() {
    super.onInit();
    _initSoundGenerator();
  }

  Future<void> _initSoundGenerator() async {
    if (_initialized) return;

    try {
      await SoundGenerator.init(44100);
      _initialized = true;

      SoundGenerator.onIsPlayingChanged.listen((value) {
        isPlaying.value = value;
      });

      SoundGenerator.onOneCycleDataHandler.listen((value) {
        oneCycleData.value = value;
      });

      SoundGenerator.setAutoUpdateOneCycleSample(true);
      SoundGenerator.setFrequency(carrierFrequency.value);
      SoundGenerator.setBinauralFrequency(binauralFrequency.value);
      SoundGenerator.setVolume(volume.value);
      SoundGenerator.setWaveType(WaveTypes.sinusoidal);
    } catch (e) {
      debugPrint('AudioService init error: $e');
    }
  }

  void playFrequency(
    double targetFreq, {
    String? name,
    String? trackId,
    List<Track>? newPlaylist,
  }) {
    if (newPlaylist != null) {
      playlist.assignAll(newPlaylist);
    }
    setFrequency(targetFreq, name: name, trackId: trackId);
    // Always call startPlayback to ensure it's playing if it wasn't
    startPlayback();
  }

  void startPlayback() {
    try {
      if (!_initialized) {
        _initSoundGenerator();
      }
      if (!isPlaying.value) {
        SoundGenerator.play();
      }
    } catch (e) {
      debugPrint('AudioService startPlayback error: $e');
    }
  }

  void stopPlayback() {
    try {
      if (isPlaying.value) {
        SoundGenerator.stop();
        stopTimer();
      }
    } catch (e) {
      debugPrint('AudioService stopPlayback error: $e');
    }
  }

  void togglePlay() {
    try {
      if (isPlaying.value) {
        stopPlayback();
      } else {
        startPlayback();
      }
    } catch (e) {
      debugPrint('AudioService togglePlay error: $e');
    }
  }

  void setFrequency(double targetFreq, {String? name, String? trackId}) {
    binauralFrequency.value = targetFreq;
    if (name != null) {
      currentTrackName.value = name;
    }
    if (trackId != null) {
      currentTrackId.value = trackId;
    }
    try {
      SoundGenerator.setBinauralFrequency(targetFreq);
    } catch (e) {
      debugPrint('AudioService setFrequency error: $e');
    }
  }

  void setCarrierFrequency(double carrier) {
    carrierFrequency.value = carrier;
    try {
      SoundGenerator.setFrequency(carrier);
    } catch (e) {
      debugPrint('AudioService setCarrierFrequency error: $e');
    }
  }

  void setVolume(double vol) {
    volume.value = vol;
    try {
      SoundGenerator.setVolume(vol);
    } catch (e) {
      debugPrint('AudioService setVolume error: $e');
    }
  }

  void setTimer(int minutes) {
    stopTimer();
    if (minutes <= 0) return;

    remainingSeconds.value = minutes * 60;
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (remainingSeconds.value > 0) {
        remainingSeconds.value--;
      } else {
        stopTimer();
        stopPlayback();
      }
    });
  }

  void stopTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    remainingSeconds.value = 0;
  }

  void startWaterEjection(int seconds) {
    if (isWaterEjecting.value) return;

    // Save current state
    _prevBinauralFreq = binauralFrequency.value;
    _prevCarrierFreq = carrierFrequency.value;
    _prevVolume = volume.value;
    _prevTrackName = currentTrackName.value;
    _prevTrackId = currentTrackId.value;
    _prevWasPlaying = isPlaying.value;
    // Note: We don't have a waveType observable, but it's set to sinusoidal by default
    _prevWaveType = WaveTypes.sinusoidal;

    isWaterEjecting.value = true;
    waterEjectRemainingSeconds.value = seconds;

    // Water ejection uses 165Hz for optimal speaker cleaning
    // Using SQUAREWAVE for maximum physical speaker movement and "higher" intensity
    setFrequency(165.0);
    setVolume(1.0);
    SoundGenerator.setWaveType(WaveTypes.squareWave);
    startPlayback();

    _waterEjectTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (waterEjectRemainingSeconds.value > 0) {
        waterEjectRemainingSeconds.value--;
      } else {
        stopWaterEjection();
      }
    });
  }

  void stopWaterEjection() {
    _waterEjectTimer?.cancel();
    _waterEjectTimer = null;
    isWaterEjecting.value = false;
    waterEjectRemainingSeconds.value = 0;

    // Restore previous state
    if (_prevBinauralFreq != null) {
      setFrequency(
        _prevBinauralFreq!,
        name: _prevTrackName,
        trackId: _prevTrackId,
      );
      if (_prevVolume != null) {
        setVolume(_prevVolume!);
      }
      if (_prevCarrierFreq != null) {
        setCarrierFrequency(_prevCarrierFreq!);
      }

      SoundGenerator.setWaveType(_prevWaveType);

      if (!_prevWasPlaying) {
        stopPlayback();
      }
    } else {
      SoundGenerator.setWaveType(WaveTypes.sinusoidal);
      stopPlayback();
    }
  }

  @override
  void onClose() {
    stopTimer();
    try {
      SoundGenerator.release();
    } catch (e) {
      debugPrint('AudioService release error: $e');
    }
    super.onClose();
  }
}
