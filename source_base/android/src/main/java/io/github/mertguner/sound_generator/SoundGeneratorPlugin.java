package io.github.mertguner.sound_generator;

import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.ServiceConnection;
import android.os.IBinder;

import androidx.annotation.NonNull;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.EventChannel;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.MethodChannel.MethodCallHandler;
import io.flutter.plugin.common.MethodChannel.Result;
import io.github.mertguner.sound_generator.handlers.getOneCycleDataHandler;
import io.github.mertguner.sound_generator.handlers.isPlayingStreamHandler;
import io.github.mertguner.sound_generator.models.WaveTypes;

public class SoundGeneratorPlugin implements FlutterPlugin, MethodCallHandler {
    private MethodChannel channel;
    private EventChannel onChangeIsPlayingChannel;
    private EventChannel onOneCycleDataChannel;
    private isPlayingStreamHandler isPlayingHandler;
    private getOneCycleDataHandler oneCycleDataHandler;
    
    private SoundGeneratorService soundService;
    private boolean isBound = false;
    private Context context;

    private final ServiceConnection connection = new ServiceConnection() {
        @Override
        public void onServiceConnected(ComponentName name, IBinder service) {
            SoundGeneratorService.LocalBinder binder = (SoundGeneratorService.LocalBinder) service;
            soundService = binder.getService();
            isBound = true;
        }

        @Override
        public void onServiceDisconnected(ComponentName name) {
            isBound = false;
        }
    };

    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding flutterPluginBinding) {
        context = flutterPluginBinding.getApplicationContext();
        channel = new MethodChannel(flutterPluginBinding.getBinaryMessenger(), "sound_generator");
        channel.setMethodCallHandler(this);

        isPlayingHandler = new isPlayingStreamHandler();
        oneCycleDataHandler = new getOneCycleDataHandler();

        onChangeIsPlayingChannel = new EventChannel(flutterPluginBinding.getBinaryMessenger(), isPlayingStreamHandler.NATIVE_CHANNEL_EVENT);
        onChangeIsPlayingChannel.setStreamHandler(isPlayingHandler);

        onOneCycleDataChannel = new EventChannel(flutterPluginBinding.getBinaryMessenger(), getOneCycleDataHandler.NATIVE_CHANNEL_EVENT);
        onOneCycleDataChannel.setStreamHandler(oneCycleDataHandler);

        Intent intent = new Intent(context, SoundGeneratorService.class);
        context.startService(intent);
        context.bindService(intent, connection, Context.BIND_AUTO_CREATE);
    }

    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull Result result) {
        if (!isBound || soundService == null) {
            result.error("SERVICE_NOT_READY", "Sound generator service is not yet bound", null);
            return;
        }

        switch (call.method) {
            case "init":
                int sampleRate = call.argument("sampleRate");
                result.success(soundService.init(sampleRate));
                break;
            case "play":
                soundService.startPlayback();
                result.success(null);
                break;
            case "stop":
                soundService.stopPlayback();
                result.success(null);
                break;
            case "isPlaying":
                result.success(soundService.isPlaying());
                break;
            case "dB":
                result.success(soundService.getDecibel());
                break;
            case "volume":
                result.success(soundService.getVolume());
                break;
            case "getSampleRate":
                result.success(soundService.getSampleRate());
                break;
            case "setAutoUpdateOneCycleSample":
                result.success(null);
                break;
            case "refreshOneCycleData":
                soundService.refreshOneCycleData();
                result.success(null);
                break;
            case "setCleanStart":
                boolean cleanStart = call.argument("cleanStart");
                soundService.setCleanStart(cleanStart);
                result.success(null);
                break;
            case "setFrequency":
                double frequency = call.argument("frequency");
                soundService.setFrequency((float) frequency);
                result.success(null);
                break;
            case "setBinauralFrequency":
                double binauralFreq = call.argument("binauralFrequency");
                soundService.setBinauralFrequency((float) binauralFreq);
                result.success(null);
                break;
            case "setWaveform":
                String waveType = call.argument("waveType");
                soundService.setWaveform(WaveTypes.valueOf(waveType));
                result.success(null);
                break;
            case "setVolume":
                double volume = call.argument("volume");
                soundService.setVolume((float) volume);
                result.success(null);
                break;
            case "setBalance":
                double balance = call.argument("balance");
                soundService.setBalance((float) balance);
                result.success(null);
                break;
            case "release":
                if (isBound) {
                    context.unbindService(connection);
                    isBound = false;
                }
                result.success(null);
                break;
            default:
                result.notImplemented();
                break;
        }
    }

    @Override
    public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
        if (isBound) {
            context.unbindService(connection);
            isBound = false;
        }
    }
}
