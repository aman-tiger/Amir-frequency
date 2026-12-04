import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../models/track_model.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:audio_session/audio_session.dart';
import 'storage_service.dart';
import 'qonversion_service.dart';
import 'analytics_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AudioService extends GetxService with WidgetsBindingObserver {
  AudioService({
    AudioPlayer? player,
    bool Function()? accessCheck,
    Future<void> Function()? configureSession,
  }) : _injectedPlayer = player,
       _accessCheck = accessCheck,
       _sessionOverride = configureSession;
  final AudioPlayer? _injectedPlayer;
  final bool Function()? _accessCheck;
  final Future<void> Function()? _sessionOverride;
  late final AudioPlayer _player = _injectedPlayer ?? AudioPlayer();
  Worker? _accessWorker;
  bool _firstAudioReported = false;
  bool get _hasAccess =>
      _accessCheck?.call() ??
      (Get.isRegistered<QonversionService>() &&
          Get.find<QonversionService>().hasAccess);

  Future<void> _clearLockedSource() async {
    _waterEjectTimer?.cancel();
    isWaterEjecting.value = false;
    waterEjectRemainingSeconds.value = 0;
    stopTimer();
    _stopViz();
    await _player.stop();
    // Empty the native queue so notification/lock-screen Play cannot resume it.
    await _player.setAudioSource(ConcatenatingAudioSource(children: []));
    isPlaying.value = false;
  }

  final RxBool isPlaying = false.obs;
  final RxDouble binauralFrequency = 3.5.obs;
  final RxDouble carrierFrequency = 300.0.obs;
  final RxDouble volume = 1.0.obs;
  final RxList<int> oneCycleData = <int>[].obs;
  final RxString currentTrackName = 'Velvet Night'.obs;
  final RxList<Track> playlist = <Track>[].obs;
  final RxInt remainingSeconds = 0.obs;
  final RxString currentTrackId = 'velvet_night'.obs;
  final RxBool isWaterEjecting = false.obs;
  final RxInt waterEjectRemainingSeconds = 0.obs;
  final RxInt waterEjectTotalSeconds = 0.obs;

  Timer? _sleepTimer;
  Timer? _waterEjectTimer;
  Timer? _vizTimer;
  Future<void>? _initialization;
  bool _initialized = false;

  // This field is no longer needed as we create fresh sources to avoid background handler crashes
  // ConcatenatingAudioSource _playlistSource;

  // Backup state for restoring after water ejection
  double? _prevVolume;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    if (Get.isRegistered<QonversionService>()) {
      _accessWorker = ever(Get.find<QonversionService>().accessActive, (
        bool active,
      ) {
        if (!active) unawaited(_clearLockedSource());
      });
    }
    unawaited(_initAudio());
  }

  Future<void> _initAudio() => _initialization ??= _configureAudio();

  Future<void> _configureAudio() async {
    try {
      await _prepareSession();

      _player.playingStream.listen((playing) {
        if (playing && !_hasAccess) {
          unawaited(_clearLockedSource());
          return;
        }
        isPlaying.value = playing;
        if (playing) {
          if (!_firstAudioReported) {
            _firstAudioReported = true;
            unawaited(_logFirstAudio());
          }
          _startViz();
          if (remainingSeconds.value > 0) {
            _resumeSleepTimer();
          }
        } else {
          _stopViz();
          _pauseSleepTimer();
        }
      });

      _player.currentIndexStream.listen((index) {
        if (isWaterEjecting.value) return;

        // Use playlist.isNotEmpty as the source of truth for multi-track mode
        if (playlist.isNotEmpty && index != null && index < playlist.length) {
          final track = playlist[index];
          currentTrackName.value = track.name;
          currentTrackId.value = track.id;
          binauralFrequency.value = track.frequency;
        }
      });

      _player.setLoopMode(LoopMode.one);
      await _player.setVolume(volume.value);

      // Pre-load Velvet Night as the initial source
      if (_hasAccess) {
        await setFrequency(3.5, name: 'Velvet Night', trackId: 'velvet_night');
      }

      _initialized = true;
    } catch (e) {
      debugPrint('AudioService init error: $e');
    }
  }

  Future<void> _prepareSession() async {
    if (_sessionOverride != null) {
      await _sessionOverride();
      return;
    }
    final session = await AudioSession.instance;
    debugPrint('AudioService: Configuring AudioSession...');
    await session.configure(
      const AudioSessionConfiguration(
        avAudioSessionCategory: AVAudioSessionCategory.playback,
        avAudioSessionCategoryOptions: AVAudioSessionCategoryOptions.none,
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
    if (_hasAccess) await session.setActive(true);
    debugPrint('AudioService: AudioSession active.');
  }

  Future<void> _logFirstAudio() async {
    if (!Get.isRegistered<AnalyticsService>()) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final productId = Get.isRegistered<QonversionService>()
          ? Get.find<QonversionService>().activeProductId
          : null;
      Get.find<AnalyticsService>().logEvent(
        'First_Audio_After_Entitlement',
        parameters: {
          'variant': 'guided-v1',
          'paywall_version': 'Q9SgP3MO',
          'primary_goal': prefs.getString('primary_goal') ?? 'unknown',
          'platform': GetPlatform.isIOS ? 'ios' : 'android',
          if (productId != null) 'product_id': productId,
          'track_id': currentTrackId.value,
        },
      );
    } catch (_) {
      // Analytics failures must never affect listening or entitlement enforcement.
    }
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

  bool _warnIfWaterEjecting() {
    if (isWaterEjecting.value) {
      Get.snackbar(
        'water_eject'.tr,
        'water_eject_warning'.tr,
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.redAccent.withValues(alpha: 0.8),
        colorText: Colors.white,
        margin: const EdgeInsets.all(20),
        duration: const Duration(seconds: 2),
      );
      return true;
    }
    return false;
  }

  Future<void> playFrequency(
    double targetFreq, {
    String? name,
    String? trackId,
    List<Track>? newPlaylist,
  }) async {
    if (!_hasAccess || _warnIfWaterEjecting()) return;
    if (newPlaylist != null) {
      playlist.assignAll(newPlaylist);

      // Rebuild AudioSource playlist
      final List<AudioSource> sources = newPlaylist.map((t) {
        // Detect numeric IDs (timestamps from favorites) and use custom_freq engine
        final isNumeric = double.tryParse(t.id) != null;
        final assetName = (isNumeric || t.id.isEmpty) ? 'custom_freq' : t.id;

        return AudioSource.asset(
          'assets/audio/$assetName.wav',
          tag: MediaItem(
            id: t.id,
            album: 'Frequencies',
            title: t.name,
            artist: 'HertzGen',
          ),
        );
      }).toList();

      // Create a fresh source instead of mutating the active one to avoid background handler crashes
      final newSource = ConcatenatingAudioSource(children: sources);

      // Disable shuffle during source swaps to prevent RangeErrors in background handler
      await _player.setShuffleModeEnabled(false);

      // Stop player and load new source for maximum stability
      await _player.stop();
      await _player.setAudioSource(newSource);
      if (!_hasAccess) {
        await _clearLockedSource();
        return;
      }

      // Find index of the requested track
      int index = newPlaylist.indexWhere((t) => t.id == trackId);
      if (index == -1) {
        index = newPlaylist.indexWhere(
          (t) => (t.frequency - targetFreq).abs() < 0.1,
        );
      }

      if (index != -1) {
        // Update metadata manually before seek for immediate UI response
        final track = newPlaylist[index];
        currentTrackName.value = track.name;
        currentTrackId.value = track.id;
        binauralFrequency.value = track.frequency;

        await _player.seek(Duration.zero, index: index);
      }
    } else {
      playlist.clear(); // Clear playlist when switching to single track
      // Disable shuffle during source swaps
      await _player.setShuffleModeEnabled(false);
      await setFrequency(targetFreq, name: name, trackId: trackId);
    }

    await startPlayback();
  }

  Future<void> startPlayback() async {
    if (!_hasAccess) return;
    try {
      if (!_initialized) {
        await _initAudio();
      }
      if (!_initialized || !_hasAccess) {
        await _clearLockedSource();
        return;
      }
      if (!isPlaying.value) {
        if (_player.audioSource == null ||
            (_player.audioSource is ConcatenatingAudioSource &&
                (_player.audioSource as ConcatenatingAudioSource)
                    .children
                    .isEmpty)) {
          await setFrequency(
            binauralFrequency.value,
            name: currentTrackName.value,
            trackId: currentTrackId.value,
          );
        }
        if (!_hasAccess) {
          await _clearLockedSource();
          return;
        }
        await _prepareSession();
        if (!_hasAccess) {
          await _clearLockedSource();
          return;
        }
        unawaited(_playSafely());
      }
    } catch (e) {
      debugPrint('AudioService startPlayback error: $e');
    }
  }

  Future<void> _playSafely() async {
    if (!_hasAccess) return;
    try {
      await _player.play();
    } catch (error) {
      debugPrint('Audio playback failed: $error');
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
    if (!_hasAccess || _warnIfWaterEjecting()) return;
    if (playlist.isNotEmpty && playlist.first.categoryId == 'favourites') {
      final storage = Get.find<StorageService>();
      final favs = storage.favorites
          .map(
            (f) => Track(
              id: f['id'],
              name: f['name'],
              frequency: f['frequency'],
              categoryId: 'favourites',
            ),
          )
          .toList();

      int index = favs.indexWhere(
        (t) => t.frequency == binauralFrequency.value,
      );
      if (index != -1 && index + 1 < favs.length) {
        final nextTrack = favs[index + 1];
        playFrequency(
          nextTrack.frequency,
          name: nextTrack.name,
          trackId: nextTrack.id,
          newPlaylist: favs,
        );
        return;
      }
    }

    if (_player.hasNext) {
      _player.seekToNext();
    }
  }

  void skipToPrevious() {
    if (!_hasAccess || _warnIfWaterEjecting()) return;
    if (playlist.isNotEmpty && playlist.first.categoryId == 'favourites') {
      final storage = Get.find<StorageService>();
      final favs = storage.favorites
          .map(
            (f) => Track(
              id: f['id'],
              name: f['name'],
              frequency: f['frequency'],
              categoryId: 'favourites',
            ),
          )
          .toList();

      int index = favs.indexWhere(
        (t) => t.frequency == binauralFrequency.value,
      );
      if (index > 0) {
        final prevTrack = favs[index - 1];
        playFrequency(
          prevTrack.frequency,
          name: prevTrack.name,
          trackId: prevTrack.id,
          newPlaylist: favs,
        );
        return;
      }
    }

    if (_player.hasPrevious) {
      _player.seekToPrevious();
    }
  }

  Future<void> setFrequency(
    double targetFreq, {
    String? name,
    String? trackId,
  }) async {
    if (!_hasAccess || _warnIfWaterEjecting()) return;
    binauralFrequency.value = targetFreq;
    if (name != null) {
      currentTrackName.value = name;
    }
    if (trackId != null) {
      currentTrackId.value = trackId;
    }
    try {
      // Detect numeric IDs (timestamps from favorites) and use custom_freq engine
      final isNumeric = trackId != null && double.tryParse(trackId) != null;
      final assetId = (trackId == null || trackId.isEmpty || isNumeric)
          ? 'custom_freq'
          : trackId;
      String n = name ?? 'Custom Frequency';

      final source = AudioSource.asset(
        'assets/audio/$assetId.wav',
        tag: MediaItem(
          id: trackId ?? 'custom_freq',
          album: 'Frequencies',
          title: n,
          artist: 'HertzGen',
        ),
      );

      // Stop player before loading single source for stability
      await _player.stop();
      await _player.setAudioSource(source);
      if (!_hasAccess) {
        await _clearLockedSource();
        return;
      }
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
    _sleepTimer?.cancel();
    _sleepTimer = null;
    if (minutes <= 0) {
      remainingSeconds.value = 0;
      return;
    }

    remainingSeconds.value = minutes * 60;
    if (isPlaying.value) {
      _resumeSleepTimer();
    }
  }

  void _resumeSleepTimer() {
    _sleepTimer?.cancel();
    if (remainingSeconds.value <= 0) return;

    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (remainingSeconds.value > 0) {
        remainingSeconds.value--;
      } else {
        stopTimer();
        stopPlayback();
      }
    });
  }

  void _pauseSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
  }

  void stopTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    remainingSeconds.value = 0;
  }

  Future<void> startWaterEjection(int seconds) async {
    if (!_hasAccess || isWaterEjecting.value) return;

    _prevVolume = volume.value;

    isWaterEjecting.value = true;
    waterEjectTotalSeconds.value = seconds;
    waterEjectRemainingSeconds.value = seconds;

    // Start timer IMMEDIATELY for responsive UI
    _waterEjectTimer?.cancel();
    _waterEjectTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!isPlaying.value) return;

      if (waterEjectRemainingSeconds.value > 0) {
        waterEjectRemainingSeconds.value--;
      } else {
        stopWaterEjection();
      }
    });

    try {
      // 1. Prepare Audio Engine
      if (!_initialized) await _initAudio();

      // Force stop any current playback for a clean source swap
      await _player.stop();

      // 2. Configure Source
      final source = AudioSource.asset(
        'assets/audio/water_eject_4s.mp3',
        tag: const MediaItem(
          id: 'water_eject',
          album: 'Utilities',
          title: 'Water Eject',
          artist: 'HertzGen',
        ),
      );

      // 3. Load and Play
      await _player.setAudioSource(source, preload: true);
      await _player.setLoopMode(LoopMode.one);
      await _player.setVolume(1.0);

      await _prepareSession();

      // Check again after asynchronous source/session loading.
      if (!_hasAccess || !isWaterEjecting.value) {
        await _clearLockedSource();
        return;
      }
      unawaited(_playSafely());

      // RACE CONDITION FIX: If the timer or user already stopped the process while we were loading,
      // do not overwrite the transition metadata (like Velvet Night) with 150Hz.
      if (!isWaterEjecting.value) return;

      // 4. Update state variables AFTER successful play setup
      volume.value = 1.0;
      binauralFrequency.value = 150.0;
      currentTrackName.value = 'Water Eject';
      currentTrackId.value = 'water_eject';

      // Double tap on volume to ensure it's maxed out
      await _player.setVolume(1.0);
    } catch (e) {
      debugPrint('AudioService water eject audio error (timer continuing): $e');
    }
  }

  Future<void> stopWaterEjection() async {
    _waterEjectTimer?.cancel();
    _waterEjectTimer = null;
    isWaterEjecting.value = false;
    waterEjectRemainingSeconds.value = 0;

    // Immediately set UI to Velvet Night so it never shows "Water Eject" after finishing
    binauralFrequency.value = 3.5;
    currentTrackName.value = 'Velvet Night';
    currentTrackId.value = 'velvet_night';
    playlist.clear();

    // Start Velvet Night audio
    await playFrequency(
      3.5,
      name: 'Velvet Night',
      trackId: 'velvet_night',
      newPlaylist: null,
    );

    // Restore volume
    if (_prevVolume != null) {
      setVolume(_prevVolume!);
    } else {
      setVolume(0.8);
    }
  }

  @override
  void onClose() {
    _accessWorker?.dispose();
    _waterEjectTimer?.cancel();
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
