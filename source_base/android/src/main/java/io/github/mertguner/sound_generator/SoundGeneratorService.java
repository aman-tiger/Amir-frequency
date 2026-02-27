package io.github.mertguner.sound_generator;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.media.AudioAttributes;
import android.media.AudioFormat;
import android.media.AudioManager;
import android.media.AudioTrack;
import android.os.Binder;
import android.os.Build;
import android.os.IBinder;

import androidx.core.app.NotificationCompat;

import java.util.ArrayList;
import java.util.List;

import io.github.mertguner.sound_generator.handlers.getOneCycleDataHandler;
import io.github.mertguner.sound_generator.handlers.isPlayingStreamHandler;
import io.github.mertguner.sound_generator.models.WaveTypes;

public class SoundGeneratorService extends Service {
    private static final String CHANNEL_ID = "sound_generator_channel";
    private static final int NOTIFICATION_ID = 1;

    private final IBinder binder = new LocalBinder();
    private AudioTrack audioTrack;
    private Thread bufferThread;
    private boolean isPlaying = false;
    
    private int sampleRate = 44100;
    private int minSamplesSize;
    private WaveTypes waveType = WaveTypes.SINUSOIDAL;
    private float rightVolume = 1, leftVolume = 1, targetVolume = 1, currentVolume = 0;
    private float targetCarrierFrequency = 200f;
    private float currentCarrierFrequency = 200f;
    private float targetBinauralFrequency = 10f;
    private float currentBinauralFrequency = 10f;
    private float leftPhase = 0;
    private float rightPhase = 0;
    private float smoothingFactor = 0.005f;
    private boolean cleanStart = false;

    public class LocalBinder extends Binder {
        SoundGeneratorService getService() {
            return SoundGeneratorService.this;
        }
    }

    @Override
    public void onCreate() {
        super.onCreate();
        createNotificationChannel();
    }

    @Override
    public IBinder onBind(Intent intent) {
        return binder;
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        return START_STICKY;
    }

    private void createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            NotificationChannel serviceChannel = new NotificationChannel(
                    CHANNEL_ID,
                    "Frequency Generator Service",
                    NotificationManager.IMPORTANCE_LOW
            );
            NotificationManager manager = getSystemService(NotificationManager.class);
            if (manager != null) {
                manager.createNotificationChannel(serviceChannel);
            }
        }
    }

    private Notification createNotification() {
        return new NotificationCompat.Builder(this, CHANNEL_ID)
                .setContentTitle("Frequency Generator")
                .setContentText("Playing sound in background")
                .setSmallIcon(android.R.drawable.ic_media_play)
                .setOngoing(true)
                .setPriority(NotificationCompat.PRIORITY_LOW)
                .build();
    }

    public boolean init(int sampleRate) {
        this.sampleRate = sampleRate;
        minSamplesSize = AudioTrack.getMinBufferSize(
                sampleRate,
                AudioFormat.CHANNEL_OUT_STEREO,
                AudioFormat.ENCODING_PCM_16BIT);

        AudioAttributes audioAttributes = new AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                .build();

        AudioFormat audioFormat = new AudioFormat.Builder()
                .setChannelMask(AudioFormat.CHANNEL_OUT_STEREO)
                .setSampleRate(sampleRate)
                .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                .build();

        audioTrack = new AudioTrack(
                audioAttributes,
                audioFormat,
                minSamplesSize * 2,
                AudioTrack.MODE_STREAM,
                AudioManager.AUDIO_SESSION_ID_GENERATE
        );
        return true;
    }

    public void startPlayback() {
        if (isPlaying) return;
        isPlaying = true;
        
        startForeground(NOTIFICATION_ID, createNotification());

        if (cleanStart) {
            leftPhase = 0;
            rightPhase = 0;
        }
        currentVolume = 0f;

        final float twoPi = (float) (2 * Math.PI);
        bufferThread = new Thread(() -> {
            short[] stereoBuffer = new short[minSamplesSize * 2];
            audioTrack.flush();
            audioTrack.play();

            while (isPlaying) {
                for (int i = 0; i < minSamplesSize; i++) {
                    currentCarrierFrequency += (targetCarrierFrequency - currentCarrierFrequency) * smoothingFactor;
                    currentBinauralFrequency += (targetBinauralFrequency - currentBinauralFrequency) * smoothingFactor;
                    currentVolume += (targetVolume - currentVolume) * smoothingFactor;

                    float leftFreq = currentCarrierFrequency;
                    float rightFreq = currentCarrierFrequency + currentBinauralFrequency;
                    float leftPhaseIncrement = twoPi * leftFreq / sampleRate;
                    float rightPhaseIncrement = twoPi * rightFreq / sampleRate;

                    stereoBuffer[i * 2] = generateSample(leftPhase, currentVolume * leftVolume);
                    stereoBuffer[i * 2 + 1] = generateSample(rightPhase, currentVolume * rightVolume);

                    leftPhase += leftPhaseIncrement;
                    rightPhase += rightPhaseIncrement;
                    if (leftPhase > twoPi) leftPhase -= twoPi;
                    if (rightPhase > twoPi) rightPhase -= twoPi;
                }
                audioTrack.write(stereoBuffer, 0, stereoBuffer.length);
            }
            audioTrack.stop();
        });
        bufferThread.start();
        isPlayingStreamHandler.change(true);
    }

    private short generateSample(float phase, float vol) {
        double value;
        switch (waveType) {
            case SQUAREWAVE: value = Math.sin(phase) >= 0 ? 1.0 : -1.0; break;
            case TRIANGLE: value = 2.0 * Math.abs(2.0 * (phase / (2 * Math.PI) - Math.floor(phase / (2 * Math.PI) + 0.5))) - 1.0; break;
            case SAWTOOTH: value = 2.0 * (phase / (2 * Math.PI) - Math.floor(phase / (2 * Math.PI) + 0.5)); break;
            default: value = Math.sin(phase); break;
        }
        return (short) (Short.MAX_VALUE * value * vol);
    }

    public void stopPlayback() {
        if (!isPlaying) return;
        isPlaying = false;
        try { if (bufferThread != null) bufferThread.join(); } catch (InterruptedException e) { e.printStackTrace(); }
        bufferThread = null;
        stopForeground(true);
        isPlayingStreamHandler.change(false);
    }

    public void setFrequency(float v) { this.targetCarrierFrequency = v; }
    public void setBinauralFrequency(float v) { this.targetBinauralFrequency = v; }
    public void setVolume(float v) { this.targetVolume = v; }
    public void setWaveform(WaveTypes wt) { this.waveType = wt; }
    public boolean isPlaying() { return isPlaying; }
    public void setBalance(float balance) {
        balance = Math.max(-1, Math.min(1, balance));
        rightVolume = (balance >= 0) ? 1 : (balance == -1) ? 0 : (1 + balance);
        leftVolume = (balance <= 0) ? 1 : (balance == 1) ? 0 : (1 - balance);
    }
    public float getDecibel() {
        if (targetVolume >= 0.000001f) return 20f * (float) Math.log10(targetVolume);
        return -120f;
    }
    public float getVolume() { return targetVolume; }
    public int getSampleRate() { return sampleRate; }
    public void setCleanStart(boolean cleanStart) { this.cleanStart = cleanStart; }
    
    public void refreshOneCycleData() {
        // Mock data for UI visualization if needed
        List<Integer> data = new ArrayList<>();
        for (int i = 0; i < 100; i++) data.add(0);
        getOneCycleDataHandler.setData(data);
    }

    @Override
    public void onDestroy() {
        stopPlayback();
        if (audioTrack != null) audioTrack.release();
        super.onDestroy();
    }
}
