import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import '../models/track_model.dart';
import 'package:just_audio/just_audio.dart';
import 'package:audio_session/audio_session.dart';

class AudioService extends GetxService {
  final AudioPlayer _player = AudioPlayer();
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
  Timer? _vizTimer;
  bool _initialized = false;

  // Backup state for restoring after water ejection
  double? _prevBinauralFreq;
  double? _prevVolume;
  String? _prevTrackName;
  String? _prevTrackId;
  bool _prevWasPlaying = false;

  @override
  void onInit() {
    super.onInit();
    _initAudio();
  }

  Future<void> _initAudio() async {
    if (_initialized) return;

    try {
      final session = await AudioSession.instance;
      await session.configure(
        AudioSessionConfiguration(
          avAudioSessionCategory: AVAudioSessionCategory.playback,
          avAudioSessionCategoryOptions:
              AVAudioSessionCategoryOptions.mixWithOthers,
          avAudioSessionMode: AVAudioSessionMode.defaultMode,
          avAudioSessionRouteSharingPolicy:
              AVAudioSessionRouteSharingPolicy.defaultPolicy,
          androidAudioAttributes: const AndroidAudioAttributes(
            contentType: AndroidAudioContentType.music,
            flags: AndroidAudioFlags.none,
            usage: AndroidAudioUsage.media,
          ),
          androidAudioFocusGainType: AndroidAudioFocusGainType.gain,
          androidWillPauseWhenDucked: true,
        ),
      );

      _player.playingStream.listen((playing) {
        isPlaying.value = playing;
        if (playing) {
          _startViz();
        } else {
          _stopViz();
        }
      });

      _player.setLoopMode(LoopMode.one);
      await _player.setVolume(volume.value);

      _initialized = true;
    } catch (e) {
      debugPrint('AudioService init error: $e');
    }
  }

  void _startViz() {
    _stopViz();
    _vizTimer = Timer.periodic(const Duration(milliseconds: 30), (timer) {
      if (!isPlaying.value) {
        _stopViz();
        return;
      }
      // Generate some dummy sine data for visualization
      final List<int> data = List.generate(441, (index) {
        return (32767 * 0.5 * math.sin(2 * math.pi * index / 441)).toInt();
      });
      oneCycleData.value = data;
    });
  }

  void _stopViz() {
    _vizTimer?.cancel();
    _vizTimer = null;
    oneCycleData.clear();
  }

  Future<void> playFrequency(
    double targetFreq, {
    String? name,
    String? trackId,
    List<Track>? newPlaylist,
  }) async {
    if (newPlaylist != null) {
      playlist.assignAll(newPlaylist);
    }

    await setFrequency(targetFreq, name: name, trackId: trackId);
    startPlayback();
  }

  void startPlayback() {
    try {
      if (!_initialized) {
        _initAudio();
      }
      if (!isPlaying.value) {
        _player.play();
      }
    } catch (e) {
      debugPrint('AudioService startPlayback error: $e');
    }
  }

  void stopPlayback() {
    try {
      if (isPlaying.value) {
        _player.stop();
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

  Future<void> setFrequency(
    double targetFreq, {
    String? name,
    String? trackId,
  }) async {
    binauralFrequency.value = targetFreq;
    if (name != null) {
      currentTrackName.value = name;
    }
    if (trackId != null) {
      currentTrackId.value = trackId;
    }
    try {
      // Load corresponding audio file
      String assetPath = 'assets/audio/$trackId.wav';
      if (trackId == null) {
        // Find a track by frequency if trackId is null (fallback)
        final track = playlist.firstWhere(
          (t) => (t.frequency - targetFreq).abs() < 0.1,
          orElse: () => Track(
            id: 'velvet_night',
            name: 'Velvet Night',
            frequency: 3.5,
            categoryId: 'deep_rest',
          ),
        );
        assetPath = 'assets/audio/${track.id}.wav';
      }

      await _player.setAsset(assetPath);
      await _player.setVolume(volume.value);
    } catch (e) {
      debugPrint('AudioService setFrequency error: $e');
    }
  }

  void setCarrierFrequency(double carrier) {
    carrierFrequency.value = carrier;
    // Static asset doesn't support changing carrier on the fly
    // This is a limitation of playing from assets.
  }

  void setVolume(double vol) {
    volume.value = vol;
    try {
      _player.setVolume(vol);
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

  Future<void> startWaterEjection(int seconds) async {
    if (isWaterEjecting.value) return;

    // Save current state
    _prevBinauralFreq = binauralFrequency.value;
    _prevVolume = volume.value;
    _prevTrackName = currentTrackName.value;
    _prevTrackId = currentTrackId.value;
    _prevWasPlaying = isPlaying.value;

    isWaterEjecting.value = true;
    waterEjectRemainingSeconds.value = seconds;

    // Water ejection uses 165Hz square wave track
    await setFrequency(165.0, name: 'Water Eject', trackId: 'water_eject');
    setVolume(1.0);
    startPlayback();

    _waterEjectTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (waterEjectRemainingSeconds.value > 0) {
        waterEjectRemainingSeconds.value--;
      } else {
        stopWaterEjection();
      }
    });
  }

  Future<void> stopWaterEjection() async {
    _waterEjectTimer?.cancel();
    _waterEjectTimer = null;
    isWaterEjecting.value = false;
    waterEjectRemainingSeconds.value = 0;

    // Restore previous state
    if (_prevBinauralFreq != null) {
      await setFrequency(
        _prevBinauralFreq!,
        name: _prevTrackName,
        trackId: _prevTrackId,
      );
      if (_prevVolume != null) {
        setVolume(_prevVolume!);
      }

      if (!_prevWasPlaying) {
        stopPlayback();
      }
    } else {
      stopPlayback();
    }
  }

  @override
  void onClose() {
    stopTimer();
    _stopViz();
    try {
      _player.dispose();
    } catch (e) {
      debugPrint('AudioService dispose error: $e');
    }
    super.onClose();
  }
}
