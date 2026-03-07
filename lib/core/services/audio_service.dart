import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import '../models/track_model.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:audio_session/audio_session.dart';

class AudioService extends GetxService with WidgetsBindingObserver {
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
  final Completer<void> _initCompleter = Completer<void>();
  bool _initialized = false;

  final ConcatenatingAudioSource _playlistSource = ConcatenatingAudioSource(
    children: [],
  );

  // Backup state for restoring after water ejection
  double? _prevBinauralFreq;
  double? _prevVolume;
  String? _prevTrackName;
  String? _prevTrackId;
  bool _prevWasPlaying = false;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    _initAudio();
  }

  Future<void> _initAudio() async {
    if (_initialized) return _initCompleter.future;

    try {
      final session = await AudioSession.instance;
      debugPrint('AudioService: Configuring AudioSession...');
      await session.configure(
        const AudioSessionConfiguration(
          avAudioSessionCategory: AVAudioSessionCategory.playback,
          avAudioSessionCategoryOptions:
              AVAudioSessionCategoryOptions.allowBluetooth,
          avAudioSessionMode: AVAudioSessionMode.defaultMode,
          avAudioSessionRouteSharingPolicy:
              AVAudioSessionRouteSharingPolicy.defaultPolicy,
          androidAudioAttributes: AndroidAudioAttributes(
            contentType: AndroidAudioContentType.music,
            flags: AndroidAudioFlags.none,
            usage: AndroidAudioUsage.media,
          ),
          androidAudioFocusGainType: AndroidAudioFocusGainType.gain,
          androidWillPauseWhenDucked: true,
        ),
      );

      // Explicitly set the session as active for iOS
      debugPrint('AudioService: Activating AudioSession...');
      await session.setActive(true);
      debugPrint('AudioService: AudioSession active.');

      _player.playingStream.listen((playing) {
        isPlaying.value = playing;
        if (playing) {
          _startViz();
        } else {
          _stopViz();
        }
      });

      _player.currentIndexStream.listen((index) {
        if (index != null && index < playlist.length) {
          final track = playlist[index];
          currentTrackName.value = track.name;
          currentTrackId.value = track.id;
          binauralFrequency.value = track.frequency;
        }
      });

      _player.setLoopMode(LoopMode.one);
      await _player.setVolume(volume.value);

      _initialized = true;
      _initCompleter.complete();
    } catch (e) {
      debugPrint('AudioService init error: $e');
      if (!_initCompleter.isCompleted) {
        _initCompleter.completeError(e);
      }
    }
    return _initCompleter.future;
  }

  void _startViz() {
    _stopViz();
    _vizTimer = Timer.periodic(const Duration(milliseconds: 30), (timer) {
      if (!isPlaying.value) {
        _stopViz();
        return;
      }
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

      // Rebuild AudioSource playlist
      final List<AudioSource> sources = newPlaylist.map((t) {
        return AudioSource.asset(
          'assets/audio/${t.id}.wav',
          tag: MediaItem(
            id: t.id,
            album: 'Frequencies',
            title: t.name,
            artist: 'HertzGen',
          ),
        );
      }).toList();

      await _playlistSource.clear();
      await _playlistSource.addAll(sources);

      if (_player.audioSource != _playlistSource) {
        await _player.setAudioSource(_playlistSource);
      }

      // Find index of the requested track
      int index = newPlaylist.indexWhere((t) => t.id == trackId);
      if (index == -1) {
        index = newPlaylist.indexWhere(
          (t) => (t.frequency - targetFreq).abs() < 0.1,
        );
      }

      if (index != -1) {
        await _player.seek(Duration.zero, index: index);
      }
    } else {
      await setFrequency(targetFreq, name: name, trackId: trackId);
    }

    await startPlayback();
  }

  Future<void> startPlayback() async {
    try {
      if (!_initialized) {
        await _initAudio();
      }
      if (!isPlaying.value) {
        await _player.play();
      }
    } catch (e) {
      debugPrint('AudioService startPlayback error: $e');
    }
  }

  void stopPlayback() {
    try {
      _player.stop();
      stopTimer();
    } catch (e) {
      debugPrint('AudioService stopPlayback error: $e');
    }
  }

  void togglePlay() async {
    try {
      if (isPlaying.value) {
        await _player.pause();
      } else {
        await startPlayback();
      }
    } catch (e) {
      debugPrint('AudioService togglePlay error: $e');
    }
  }

  void skipToNext() {
    if (_player.hasNext) {
      _player.seekToNext();
    }
  }

  void skipToPrevious() {
    if (_player.hasPrevious) {
      _player.seekToPrevious();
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
      String id = trackId ?? 'custom_freq';
      String n = name ?? 'Custom Frequency';

      final source = AudioSource.asset(
        'assets/audio/$id.wav',
        tag: MediaItem(
          id: id,
          album: 'Frequencies',
          title: n,
          artist: 'HertzGen',
        ),
      );

      await _player.setAudioSource(source);
      await _player.setVolume(volume.value);
    } catch (e) {
      debugPrint('AudioService setFrequency error: $e');
    }
  }

  void setCarrierFrequency(double carrier) {
    carrierFrequency.value = carrier;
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

    _prevBinauralFreq = binauralFrequency.value;
    _prevVolume = volume.value;
    _prevTrackName = currentTrackName.value;
    _prevTrackId = currentTrackId.value;
    _prevWasPlaying = isPlaying.value;

    isWaterEjecting.value = true;
    waterEjectRemainingSeconds.value = seconds;

    await setFrequency(165.0, name: 'Water Eject', trackId: 'water_eject');
    setVolume(1.0);
    await startPlayback();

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
    WidgetsBinding.instance.removeObserver(this);
    stopTimer();
    _stopViz();
    _player.dispose();
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) {
      stopPlayback();
      _player.dispose();
    }
  }
}
