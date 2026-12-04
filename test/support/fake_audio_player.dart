import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';

class FakeAudioPlayer extends Fake implements AudioPlayer {
  AudioSource? source;
  int plays = 0;
  int stops = 0;
  int disposals = 0;
  double lastVolume = 0;
  bool failLoad = false;
  bool failPlay = false;
  Completer<void>? loadGate;
  final loaded = <AudioSource>[];
  final playingEvents = StreamController<bool>.broadcast(sync: true);
  final indexEvents = StreamController<int?>.broadcast(sync: true);
  final processingEvents = StreamController<ProcessingState>.broadcast(
    sync: true,
  );
  final errors = StreamController<PlaybackEvent>.broadcast(sync: true);
  ProcessingState state = ProcessingState.ready;
  @override
  Stream<bool> get playingStream => playingEvents.stream;
  @override
  Stream<int?> get currentIndexStream => indexEvents.stream;
  @override
  Stream<ProcessingState> get processingStateStream => processingEvents.stream;
  @override
  Stream<PlaybackEvent> get playbackEventStream => errors.stream;
  @override
  ProcessingState get processingState => state;
  @override
  AudioSource? get audioSource => source;
  @override
  Future<void> setLoopMode(LoopMode mode) async {}
  @override
  Future<void> setShuffleModeEnabled(bool enabled) async {}
  @override
  Future<void> setVolume(double volume) async {
    lastVolume = volume;
  }

  @override
  Future<Duration?> setAudioSource(
    AudioSource source, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async {
    loaded.add(source);
    final gate = loadGate;
    loadGate = null;
    if (gate != null) await gate.future;
    if (failLoad) throw StateError('decoder failed');
    this.source = source;
    return const Duration(seconds: 2);
  }

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    state = ProcessingState.ready;
    if (index != null) indexEvents.add(index);
  }

  @override
  Future<void> play() async {
    if (failPlay) throw StateError('play failed');
    plays++;
    playingEvents.add(true);
  }

  @override
  Future<void> pause() async {
    playingEvents.add(false);
  }

  @override
  Future<void> stop() async {
    stops++;
    playingEvents.add(false);
  }

  @override
  Future<void> dispose() async {
    disposals++;
    await playingEvents.close();
    await indexEvents.close();
    await processingEvents.close();
    await errors.close();
  }
}
