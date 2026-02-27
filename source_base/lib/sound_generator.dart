import 'dart:async';

import 'package:flutter/services.dart';
import 'package:sound_generator/wave_types.dart';

class SoundGenerator {
  static const MethodChannel _channel = MethodChannel('sound_generator');
  static const EventChannel _onChangeIsPlayingDataHandler = EventChannel(
    'io.github.mertguner.sound_generator/onChangeIsPlaying',
  );
  static const EventChannel _onOneCycleDataHandler = EventChannel(
    'io.github.mertguner.sound_generator/onOneCycleDataHandler',
  );

  static bool _onIsPlayingChangedInitialized = false;
  static late Stream<bool> _onGetIsPlayingChanged;
  static Stream<bool> get onIsPlayingChanged {
    if (!_onIsPlayingChangedInitialized) {
      _onGetIsPlayingChanged = _onChangeIsPlayingDataHandler
          .receiveBroadcastStream()
          .map<bool>((value) => value);

      _onIsPlayingChangedInitialized = true;
    }

    return _onGetIsPlayingChanged;
  }

  static bool _onGetOneCycleDataHandlerInitialized = false;
  static late Stream<List<int>> _onGetOneCycleDataHandler;
  static Stream<List<int>> get onOneCycleDataHandler {
    if (!_onGetOneCycleDataHandlerInitialized) {
      _onGetOneCycleDataHandler = _onOneCycleDataHandler
          .receiveBroadcastStream()
          .map<List<int>>((value) => List<int>.from(value));
      _onGetOneCycleDataHandlerInitialized = true;
    }

    return _onGetOneCycleDataHandler;
  }

  static Future<bool> init(int sampleRate) async {
    final bool init = await _channel.invokeMethod("init", <String, dynamic>{
      "sampleRate": sampleRate,
    });
    return init;
  }

  static void play() async {
    await _channel.invokeMethod('play');
  }

  static void stop() async {
    await _channel.invokeMethod('stop');
  }

  static void release() async {
    await _channel.invokeMethod('release');
  }

  static void refreshOneCycleData() async {
    await _channel.invokeMethod('refreshOneCycleData');
  }

  static Future<bool> get isPlaying async {
    final bool playing = await _channel.invokeMethod('isPlaying');
    return playing;
  }

  static Future<int> get getSampleRate async {
    final int sampleRate = await _channel.invokeMethod('getSampleRate');
    return sampleRate;
  }

  static Future<String> get getPlatformVersion async {
    final String platformVersion = await _channel.invokeMethod(
      'getPlatformVersion',
    );
    return platformVersion;
  }

  static Future<double> get getVolume async {
    final double volume = await _channel.invokeMethod('volume');
    return volume;
  }

  static Future<double> get getDecibel async {
    final double dB = await _channel.invokeMethod('dB');
    return dB;
  }

  static void setAutoUpdateOneCycleSample(bool autoUpdateOneCycleSample) async {
    await _channel.invokeMethod(
      "setAutoUpdateOneCycleSample",
      <String, dynamic>{"autoUpdateOneCycleSample": autoUpdateOneCycleSample},
    );
  }

  static void setFrequency(double frequency) async {
    await _channel.invokeMethod("setFrequency", <String, dynamic>{
      "frequency": frequency,
    });
  }

  static void setBinauralFrequency(double binauralFrequency) async {
    await _channel.invokeMethod("setBinauralFrequency", <String, dynamic>{
      "binauralFrequency": binauralFrequency,
    });
  }

  static void setBalance(double balance) async {
    await _channel.invokeMethod("setBalance", <String, dynamic>{
      "balance": balance,
    });
  }

  static void setWaveType(WaveTypes waveType) async {
    await _channel.invokeMethod("setWaveform", <String, dynamic>{
      "waveType": waveType
          .toString()
          .replaceAll("WaveTypes.", "")
          .toUpperCase(),
    });
  }

  static void setVolume(double volume) async {
    await _channel.invokeMethod("setVolume", <String, dynamic>{
      "volume": volume,
    });
  }

  static void setDecibel(double dB) async {
    await _channel.invokeMethod("setDecibel", <String, dynamic>{"dB": dB});
  }

  static void setCleanStart(bool cleanStart) async {
    await _channel.invokeMethod("setCleanStart", <String, dynamic>{
      "cleanStart": cleanStart,
    });
  }
}
