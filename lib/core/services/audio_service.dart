import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:audio_session/audio_session.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/tracks_data.dart';
import '../data/audio_assets.dart';
import '../localization/track_labels.dart';
import '../models/track_model.dart';
import 'analytics_service.dart';
import 'playback_commands.dart';
import 'qonversion_service.dart';
import 'audio_access_policy.dart';

class AudioService extends GetxService with WidgetsBindingObserver {
  AudioService({
    AudioPlayer? player,
    bool Function()? accessCheck,
    Future<void> Function()? configureSession,
    DateTime Function()? now,
  }) : _injectedPlayer = player,
       _accessCheck = accessCheck,
       _sessionOverride = configureSession,
       _now = now ?? DateTime.now;

  final AudioPlayer? _injectedPlayer;
  final bool Function()? _accessCheck;
  final Future<void> Function()? _sessionOverride;
  final DateTime Function() _now;
  late final AudioPlayer _player = _injectedPlayer ?? AudioPlayer();
  final _commands = PlaybackCommands();
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  Worker? _accessWorker;
  Future<void>? _initialization;
  bool _initialized = false;
  bool _disposed = false;
  bool _firstAudioReported = false;
  int _intent = 0;
  Timer? _sleepTimer;
  Timer? _waterEjectTimer;
  DateTime? _sleepDeadline;
  DateTime? _waterDeadline;
  Track? _retryTrack;
  List<Track>? _retryQueue;
  bool get canRetry => _retryTrack != null;

  final RxBool isPlaying = false.obs;
  final RxBool isLoading = false.obs;
  final RxBool isBuffering = false.obs;
  final RxString playbackError = ''.obs;
  final RxDouble binauralFrequency = 3.5.obs;
  final RxDouble carrierFrequency = 300.0.obs;
  final RxDouble volume = 0.7.obs;
  final RxList<int> oneCycleData = <int>[].obs;
  final RxString currentTrackName = 'Velvet Night'.obs;
  final RxString currentTrackId = 'velvet_night'.obs;
  // Catalog metadata only: opening Player has a usable queue without loading or
  // playing any native source. Authorization is still checked before each load.
  final RxList<Track> playlist = TracksData.getAllTracks().obs;
  final RxInt preferredWaterSeconds = 15.obs;
  final RxInt remainingSeconds = 0.obs;
  final RxBool isWaterEjecting = false.obs;
  final RxInt waterEjectRemainingSeconds = 0.obs;
  final RxInt waterEjectTotalSeconds = 0.obs;

  bool get _hasAccess =>
      !_disposed &&
      (_accessCheck?.call() ??
          (Get.isRegistered<QonversionService>() &&
              Get.find<QonversionService>().hasAccess));

  bool canPlayTrack(String id) =>
      !_disposed && (AudioAccessPolicy.isFree(id) || _hasAccess);

  bool get canPlayCurrent => canPlayTrack(currentTrackId.value);

  Future<void> _onAccessRevoked() async {
    if (!canPlayCurrent) {
      await _clearLockedSource();
    } else if (!isWaterEjecting.value && _player.audioSource != null) {
      // Rebuild a premium queue before native Next can reach a locked source.
      final track = TracksData.getTrackById(currentTrackId.value);
      if (track != null) {
        await _loadTrack(
          track.frequency,
          track.id,
          playlist.toList(),
          play: isPlaying.value,
        );
      }
    }
  }

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    if (Get.isRegistered<QonversionService>()) {
      _accessWorker = ever(Get.find<QonversionService>().accessActive, (
        bool active,
      ) {
        if (!active) unawaited(_onAccessRevoked());
      });
    }
    // Configure only. Merely opening the app must not take audio focus or play.
    unawaited(_ensureInitialized().catchError((Object _) {}));
  }

  Future<void> _ensureInitialized() async {
    if (_initialized || _disposed) return;
    try {
      await (_initialization ??= _configureAudio());
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }

  Future<void> _configureAudio() async {
    if (_sessionOverride != null) {
      await _sessionOverride();
    } else {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
    }
    if (_disposed) return;
    await _player.setLoopMode(LoopMode.one);
    await _player.setVolume(volume.value);
    if (_disposed) return;
    _subscriptions.add(
      _player.playingStream.listen((playing) {
        if (_disposed) return;
        if (playing && !canPlayCurrent) {
          unawaited(_clearLockedSource());
          return;
        }
        isPlaying.value = playing;
        if (playing) {
          // This is a decorative shape, not a spectrum or medical measurement.
          oneCycleData.assignAll(
            List.generate(
              96,
              (i) => (16000 * math.sin(2 * math.pi * i / 96)).round(),
            ),
          );
          if (!_firstAudioReported &&
              _player.processingState == ProcessingState.ready) {
            _firstAudioReported = true;
            unawaited(_logFirstAudio());
          }
          if (_player.processingState == ProcessingState.ready) {
            _resumeSleepTimer();
            if (isWaterEjecting.value) _resumeWaterTimer();
          }
        } else {
          oneCycleData.clear();
          _captureRemaining();
          _sleepTimer?.cancel();
          _waterEjectTimer?.cancel();
        }
      }),
    );
    _subscriptions.add(
      _player.currentIndexStream.listen((index) {
        if (_disposed || isLoading.value || isWaterEjecting.value) return;
        if (index != null && index >= 0 && index < playlist.length) {
          _select(playlist[index]);
          if (!canPlayCurrent) unawaited(_clearLockedSource());
        }
      }),
    );
    _subscriptions.add(
      _player.processingStateStream.listen((state) {
        if (_disposed) return;
        isBuffering.value =
            state == ProcessingState.loading ||
            state == ProcessingState.buffering;
        if (state == ProcessingState.ready && isPlaying.value) {
          if (!_firstAudioReported) {
            _firstAudioReported = true;
            unawaited(_logFirstAudio());
          }
          _resumeSleepTimer();
          if (isWaterEjecting.value) _resumeWaterTimer();
        } else if (isBuffering.value) {
          _captureRemaining();
          _sleepTimer?.cancel();
          _waterEjectTimer?.cancel();
        }
        if (state == ProcessingState.completed) {
          isPlaying.value = false;
          _sleepTimer?.cancel();
        }
      }),
    );
    _subscriptions.add(
      _player.playbackEventStream.listen(
        (_) {},
        onError: (Object error, StackTrace stack) {
          if (!_disposed && error is! PlayerInterruptedException) {
            _fail();
          }
        },
      ),
    );
    _initialized = true;
  }

  void _select(Track track) {
    currentTrackId.value = track.id;
    currentTrackName.value = track.name;
    binauralFrequency.value = track.frequency;
  }

  Future<void> _activate() async {
    if (_sessionOverride != null) return;
    final session = await AudioSession.instance;
    if (!await session.setActive(true)) throw StateError('Audio focus denied');
  }

  void _fail() {
    _intent++;
    playbackError.value = 'playback_error';
    isLoading.value = false;
    isPlaying.value = false;
    _sleepTimer?.cancel();
    _waterEjectTimer?.cancel();
    isWaterEjecting.value = false;
    waterEjectRemainingSeconds.value = 0;
    isBuffering.value = false;
    unawaited(_player.stop().catchError((Object _) {}));
  }

  Future<void> _clearLockedSource() async {
    _intent++;
    isPlaying.value = false;
    isLoading.value = false;
    isWaterEjecting.value = false;
    waterEjectRemainingSeconds.value = 0;
    _waterEjectTimer?.cancel();
    stopTimer();
    oneCycleData.clear();
    await _commands.run((current) async {
      try {
        await _player.stop();
        await _player.setAudioSource(ConcatenatingAudioSource(children: []));
      } catch (_) {
        if (!_disposed) _fail();
      }
    });
  }

  AudioSource _source(Track track) => AudioSource.asset(
    AudioAssets.forTrack(track.id),
    tag: MediaItem(
      id: track.id,
      album: 'Frequencies',
      title: localizedTrackTitle(track.id, track.name),
      artist: 'HertzGen',
    ),
  );

  /// No arbitrary asset path or fake custom-frequency fallback. Legacy favorites
  /// may resolve by frequency only if that frequency identifies exactly one item.
  Track? _resolve(double frequency, String? id) {
    final track = id == null ? null : TracksData.getTrackById(id);
    if (track != null) return track;
    if (id != null && id.isNotEmpty && double.tryParse(id) == null) return null;
    final matches = TracksData.getAllTracks().where(
      (t) => t.frequency == frequency,
    );
    return matches.length == 1 ? matches.single : null;
  }

  Future<void> _loadTrack(
    double frequency,
    String? id,
    List<Track>? queue, {
    required bool play,
  }) async {
    if (_disposed || isWaterEjecting.value) return;
    final requested = _resolve(frequency, id);
    if (requested == null) {
      _retryTrack = null;
      _fail();
      playbackError.value = 'sound_unavailable';
      return;
    }
    if (!canPlayTrack(requested.id)) return;
    final tracks = queue == null
        ? <Track>[requested]
        : queue
              .map((t) => _resolve(t.frequency, t.id))
              .whereType<Track>()
              .where((track) => canPlayTrack(track.id))
              .toList();
    final index = tracks.indexWhere((t) => t.id == requested.id);
    if (index < 0) {
      _retryTrack = null;
      _fail();
      playbackError.value = 'sound_unavailable';
      return;
    }
    _retryTrack = requested;
    _retryQueue = queue == null ? null : tracks;
    final intent = ++_intent;
    isLoading.value = true;
    playbackError.value = '';
    await _commands.run((current) async {
      bool valid() =>
          current() && canPlayTrack(requested.id) && intent == _intent;
      try {
        await _ensureInitialized();
        if (!valid() || !_initialized) return;
        _select(requested);
        await _player.stop();
        if (!valid()) return;
        await _player.setShuffleModeEnabled(false);
        if (!valid()) return;
        final source = queue == null
            ? _source(requested)
            : ConcatenatingAudioSource(children: tracks.map(_source).toList());
        await _player.setAudioSource(
          source,
          initialIndex: queue == null ? null : index,
          initialPosition: Duration.zero,
        );
        if (!valid()) return;
        playlist.assignAll(queue == null ? <Track>[] : tracks);
        _select(requested);
        await _player.setVolume(volume.value);
        if (play && valid()) {
          await _activate();
          if (valid()) unawaited(_playSafely(intent));
        }
      } on PlayerInterruptedException {
        // Superseding source requests are not failures of the newer selection.
        if (valid()) _fail();
      } catch (_) {
        if (valid()) _fail();
      } finally {
        if (intent == _intent && !_disposed) isLoading.value = false;
      }
    });
  }

  Future<void> playFrequency(
    double targetFreq, {
    String? name,
    String? trackId,
    List<Track>? newPlaylist,
  }) => _loadTrack(targetFreq, trackId, newPlaylist, play: true);

  Future<void> setFrequency(
    double targetFreq, {
    String? name,
    String? trackId,
    List<Track>? newPlaylist,
  }) => _loadTrack(targetFreq, trackId, newPlaylist, play: false);

  Future<void> startPlayback() async {
    if (!canPlayCurrent || isLoading.value) return;
    if (playbackError.isNotEmpty) {
      final retry = _retryTrack;
      if (retry == null) return;
      await playFrequency(
        retry.frequency,
        trackId: retry.id,
        newPlaylist: _retryQueue,
      );
      return;
    }
    if (isWaterEjecting.value) {
      try {
        await _activate();
        unawaited(_playSafely(_intent));
      } catch (_) {
        _fail();
      }
      return;
    }
    final source = _player.audioSource;
    if (source == null ||
        playbackError.isNotEmpty ||
        (source is ConcatenatingAudioSource && source.children.isEmpty)) {
      await playFrequency(
        binauralFrequency.value,
        trackId: currentTrackId.value,
        newPlaylist: playlist.isEmpty
            ? TracksData.getAllTracks()
            : playlist.toList(),
      );
      return;
    }
    final intent = ++_intent;
    await _commands.run((current) async {
      try {
        await _ensureInitialized();
        if (!current() || !canPlayCurrent || !_initialized) return;
        if (_player.processingState == ProcessingState.completed) {
          await _player.pause();
          await _player.seek(Duration.zero);
        }
        await _activate();
        if (current() && canPlayCurrent && intent == _intent) {
          unawaited(_playSafely(intent));
        }
      } catch (_) {
        if (current()) _fail();
      }
    });
  }

  Future<void> _playSafely(int intent) async {
    if (!canPlayCurrent || intent != _intent) return;
    try {
      await _player.play();
    } catch (_) {
      if (intent == _intent && !_disposed) _fail();
    }
  }

  Future<void> stopPlayback() async {
    if (_disposed) return;
    _intent++;
    isLoading.value = false;
    isPlaying.value = false;
    stopTimer();
    if (isWaterEjecting.value) {
      await stopWaterEjection();
      return;
    }
    await _commands.run((_) async {
      try {
        await _player.stop();
      } catch (_) {
        _fail();
      }
    });
  }

  Future<void> togglePlay() async {
    if (!canPlayCurrent) return;
    if (isLoading.value) {
      await stopPlayback();
      return;
    }
    if (!isPlaying.value) {
      await startPlayback();
      return;
    }
    _intent++;
    await _commands.run((_) async {
      try {
        await _player.pause();
      } catch (_) {
        _fail();
      }
    });
  }

  bool get hasNext =>
      !isWaterEjecting.value &&
      _queueIndex >= 0 &&
      _queueIndex < playlist.length - 1;
  bool get hasPrevious => !isWaterEjecting.value && _queueIndex > 0;
  int get _queueIndex =>
      playlist.indexWhere((t) => t.id == currentTrackId.value);

  Future<void> skipToNext() => _skip(1);
  Future<void> skipToPrevious() => _skip(-1);
  Future<void> _skip(int offset) async {
    if (_disposed || isWaterEjecting.value) return;
    final index = _queueIndex + offset;
    if (_queueIndex < 0 || index < 0 || index >= playlist.length) return;
    final track = playlist[index];
    await playFrequency(
      track.frequency,
      trackId: track.id,
      newPlaylist: playlist.toList(),
    );
  }

  void setCarrierFrequency(double carrier) {
    if (carrier.isFinite && carrier > 0) carrierFrequency.value = carrier;
  }

  Future<void> setVolume(double value) async {
    if (_disposed || !value.isFinite) return;
    volume.value = value.clamp(0, 1);
    try {
      await _player.setVolume(volume.value);
    } catch (_) {
      _fail();
    }
  }

  void setTimer(int minutes) {
    stopTimer();
    if (minutes <= 0) return;
    remainingSeconds.value = minutes * 60;
    if (isPlaying.value) _resumeSleepTimer();
  }

  void _resumeSleepTimer() {
    _sleepTimer?.cancel();
    if (remainingSeconds.value <= 0) return;
    // Listening-time timer: pause while playback is paused. A monotonic clock
    // accounts for delayed timer callbacks while the app is backgrounded.
    final initial = remainingSeconds.value;
    _sleepDeadline = _now().add(Duration(seconds: initial));
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed) return;
      remainingSeconds.value =
          (_sleepDeadline!.difference(_now()).inMilliseconds / 1000)
              .ceil()
              .clamp(0, initial);
      if (remainingSeconds.value == 0) unawaited(stopPlayback());
    });
  }

  void stopTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    remainingSeconds.value = 0;
    _sleepDeadline = null;
  }

  Future<void> startWaterEjection(int seconds) async {
    if (_disposed || isWaterEjecting.value || ![15, 30, 60].contains(seconds)) {
      return;
    }
    final intent = ++_intent;
    isWaterEjecting.value = true;
    _retryTrack = null;
    waterEjectTotalSeconds.value = seconds;
    waterEjectRemainingSeconds.value = seconds;
    isLoading.value = true;
    playbackError.value = '';
    stopTimer();
    await _commands.run((current) async {
      bool valid() =>
          current() && !_disposed && isWaterEjecting.value && intent == _intent;
      try {
        await _ensureInitialized();
        if (!valid() || !_initialized) return;
        await _player.stop();
        if (!valid()) return;
        await _player.setAudioSource(
          AudioSource.asset(
            'assets/audio/water_eject_4s.mp3',
            tag: MediaItem(
              id: 'water_eject',
              title: localizedTrackTitle('water_eject', 'Speaker tone'),
            ),
          ),
        );
        if (!valid()) return;
        await _player.setLoopMode(LoopMode.one);
        await _player.setVolume(volume.value); // Never force maximum volume.
        await _activate();
        if (!valid()) return;
        playlist.clear();
        currentTrackId.value = 'water_eject';
        currentTrackName.value = 'Water Eject';
        binauralFrequency.value = 150;
        unawaited(_playSafely(intent));
        // The playing stream starts the listening-time countdown.
      } catch (_) {
        if (valid()) _fail();
      } finally {
        if (intent == _intent && !_disposed) isLoading.value = false;
      }
    });
  }

  Future<void> stopWaterEjection() async {
    _intent++;
    _waterEjectTimer?.cancel();
    isWaterEjecting.value = false;
    waterEjectRemainingSeconds.value = 0;
    _waterDeadline = null;
    isLoading.value = false;
    isPlaying.value = false;
    playbackError.value = '';
    await _commands.run((_) async {
      try {
        await _player.stop();
        await _player.setAudioSource(ConcatenatingAudioSource(children: []));
      } catch (_) {
        if (!_disposed) _fail();
      }
    });
    if (!_disposed) {
      _select(TracksData.getTrackById('velvet_night')!);
      playlist.clear();
    }
  }

  void _captureRemaining() {
    final sleep = _sleepDeadline;
    final water = _waterDeadline;
    if (sleep != null && remainingSeconds.value > 0) {
      remainingSeconds.value = (sleep.difference(_now()).inMilliseconds / 1000)
          .ceil()
          .clamp(0, remainingSeconds.value);
    }
    if (water != null && isWaterEjecting.value) {
      waterEjectRemainingSeconds.value =
          (water.difference(_now()).inMilliseconds / 1000).ceil().clamp(
            0,
            waterEjectRemainingSeconds.value,
          );
    }
    _sleepDeadline = null;
    _waterDeadline = null;
  }

  void _resumeWaterTimer() {
    _waterEjectTimer?.cancel();
    final initial = waterEjectRemainingSeconds.value;
    _waterDeadline = _now().add(Duration(seconds: initial));
    _waterEjectTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed || !isPlaying.value) return;
      waterEjectRemainingSeconds.value =
          (_waterDeadline!.difference(_now()).inMilliseconds / 1000)
              .ceil()
              .clamp(0, initial);
      if (waterEjectRemainingSeconds.value == 0) unawaited(stopWaterEjection());
    });
  }

  Future<void> _logFirstAudio() async {
    if (!Get.isRegistered<AnalyticsService>()) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final productId = Get.isRegistered<QonversionService>()
          ? Get.find<QonversionService>().activeProductId
          : null;
      Get.find<AnalyticsService>().logEvent(
        _hasAccess ? 'First_Audio_After_Entitlement' : 'First_Free_Audio',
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
      /* Analytics never controls playback. */
    }
  }

  @override
  void onClose() {
    if (_disposed) return;
    _disposed = true;
    _intent++;
    _commands.close();
    _accessWorker?.dispose();
    _sleepTimer?.cancel();
    _waterEjectTimer?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_player.dispose());
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) onClose();
  }
}
