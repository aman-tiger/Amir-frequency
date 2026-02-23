package io.github.mertguner.sound_generator;

import android.media.AudioAttributes;
import android.media.AudioFormat;
import android.media.AudioManager;
import android.media.AudioTrack;

import io.github.mertguner.sound_generator.generators.sawtoothGenerator;
import io.github.mertguner.sound_generator.generators.signalDataGenerator;
import io.github.mertguner.sound_generator.generators.sinusoidalGenerator;
import io.github.mertguner.sound_generator.generators.squareWaveGenerator;
import io.github.mertguner.sound_generator.generators.triangleGenerator;
import io.github.mertguner.sound_generator.handlers.isPlayingStreamHandler;
import io.github.mertguner.sound_generator.models.WaveTypes;

public class SoundGenerator {

    private Thread bufferThread;
    private AudioTrack audioTrack;
    private boolean isPlaying = false;
    private int minSamplesSize;
    private int sampleRate = 44100;
    private WaveTypes waveType = WaveTypes.SINUSOIDAL;
    private float rightVolume = 1, leftVolume = 1, volume = 1, dB = -20;
    private boolean cleanStart = false;
    
    private float targetCarrierFrequency = 200f;
    private float currentCarrierFrequency = 200f;
    private float targetBinauralFrequency = 10f;
    private float currentBinauralFrequency = 10f;
    private float targetVolume = 1f;
    private float currentVolume = 0f;
    
    private float leftPhase = 0;
    private float rightPhase = 0;
    private float smoothingFactor = 0.005f; // Adjust for faster/slower transitions

    public void setCleanStart(boolean cleanStart) {
        this.cleanStart = cleanStart;
    }

    public void setAutoUpdateOneCycleSample(boolean autoUpdateOneCycleSample) {
    }

    public int getSampleRate() {
        return sampleRate;
    }

    public void setSampleRate(int sampleRate) {
        this.sampleRate = sampleRate;
    }

    public void refreshOneCycleData() {
    }

    public void setFrequency(float v) {
        this.targetCarrierFrequency = v;
        if (!isPlaying) {
            this.currentCarrierFrequency = v;
        }
    }

    public void setBinauralFrequency(float v) {
        this.targetBinauralFrequency = v;
        if (!isPlaying) {
            this.currentBinauralFrequency = v;
        }
    }

    public float getFrequency() {
        return targetCarrierFrequency;
    }

    public void setBalance(float balance) {
        balance = Math.max(-1, Math.min(1, balance));
        rightVolume = (balance >= 0) ? 1 : (balance == -1) ? 0 : (1 + balance);
        leftVolume = (balance <= 0) ? 1 : (balance == 1) ? 0 : (1 - balance);
    }

    public void setVolume(float volume, boolean recalculateDecibel) {
        volume = Math.max(0, Math.min(1, volume));
        this.targetVolume = volume;

        if(recalculateDecibel) {
            if (volume >= 0.000001f) {
                this.dB = 20f * (float) Math.log10(volume);
            } else {
                this.dB = -120f;
            }
        }
    }

    public float getVolume() {
        return targetVolume;
    }

    public void setDecibel(float dB) {
        this.dB = dB;
        float lineerVolume = (float) Math.pow(10f, (dB / 20f) );
        if (lineerVolume < 0.000001f) {
            lineerVolume = 0f;
        }
        setVolume(lineerVolume, false);
    }

    public float getDecibel() {
        return dB;
    }

    public void setWaveform(WaveTypes waveType) {
        this.waveType = waveType;
    }

    public boolean init(int sampleRate) {
        try {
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
        } catch (Exception ex) {
            return false;
        }
    }

    public boolean isPlaying() {
        return isPlaying;
    }

    private short generateSample(float phase, float vol) {
        double value;
        switch (waveType) {
            case SQUAREWAVE:
                value = Math.sin(phase) >= 0 ? 1.0 : -1.0;
                break;
            case TRIANGLE:
                value = 2.0 * Math.abs(2.0 * (phase / (2 * Math.PI) - Math.floor(phase / (2 * Math.PI) + 0.5))) - 1.0;
                break;
            case SAWTOOTH:
                value = 2.0 * (phase / (2 * Math.PI) - Math.floor(phase / (2 * Math.PI) + 0.5));
                break;
            case SINUSOIDAL:
            default:
                value = Math.sin(phase);
                break;
        }
        // Multiply by volume here for per-sample smoothing
        return (short) (Short.MAX_VALUE * value * vol);
    }

    public void startPlayback() {
        if (bufferThread != null || audioTrack == null) return;

        isPlaying = true;

        if (cleanStart) {
            leftPhase = 0;
            rightPhase = 0;
        }
        
        // Start volume from 0 for fade-in
        currentVolume = 0f;

        final float twoPi = (float) (2 * Math.PI);
        final int bufferSize = minSamplesSize;

        bufferThread = new Thread(new Runnable() {
            @Override
            public void run() {
                short[] stereoBuffer = new short[bufferSize * 2];
                
                audioTrack.flush();
                audioTrack.setPlaybackHeadPosition(0);
                audioTrack.play();
                
                while (isPlaying) {
                    for (int i = 0; i < bufferSize; i++) {
                        // Smoothly interpolate frequencies
                        currentCarrierFrequency += (targetCarrierFrequency - currentCarrierFrequency) * smoothingFactor;
                        currentBinauralFrequency += (targetBinauralFrequency - currentBinauralFrequency) * smoothingFactor;
                        
                        // Smoothly interpolate volume
                        currentVolume += (targetVolume - currentVolume) * smoothingFactor;
                        
                        float leftFreq = currentCarrierFrequency;
                        float rightFreq = currentCarrierFrequency + currentBinauralFrequency;
                        
                        float leftPhaseIncrement = twoPi * leftFreq / sampleRate;
                        float rightPhaseIncrement = twoPi * rightFreq / sampleRate;
                        
                        short leftSample = generateSample(leftPhase, currentVolume * leftVolume);
                        short rightSample = generateSample(rightPhase, currentVolume * rightVolume);
                        
                        stereoBuffer[i * 2] = leftSample;
                        stereoBuffer[i * 2 + 1] = rightSample;
                        
                        leftPhase += leftPhaseIncrement;
                        rightPhase += rightPhaseIncrement;
                        
                        if (leftPhase > twoPi) leftPhase -= twoPi;
                        if (rightPhase > twoPi) rightPhase -= twoPi;
                    }
                    
                    audioTrack.write(stereoBuffer, 0, stereoBuffer.length);
                }
                
                // Fade out before stopping
                int fadeOutSamples = bufferSize;
                short[] fadeOutBuffer = new short[fadeOutSamples * 2];
                for (int i = 0; i < fadeOutSamples; i++) {
                    currentVolume += (0 - currentVolume) * (smoothingFactor * 2); // Faster fade out
                    
                    float leftPhaseIncrement = twoPi * currentCarrierFrequency / sampleRate;
                    float rightPhaseIncrement = twoPi * (currentCarrierFrequency + currentBinauralFrequency) / sampleRate;
                    
                    fadeOutBuffer[i * 2] = generateSample(leftPhase, currentVolume * leftVolume);
                    fadeOutBuffer[i * 2 + 1] = generateSample(rightPhase, currentVolume * rightVolume);
                    
                    leftPhase += leftPhaseIncrement;
                    rightPhase += rightPhaseIncrement;
                    if (leftPhase > twoPi) leftPhase -= twoPi;
                    if (rightPhase > twoPi) rightPhase -= twoPi;
                }
                audioTrack.write(fadeOutBuffer, 0, fadeOutBuffer.length);
                audioTrack.stop();
            }
        });

        isPlayingStreamHandler.change(true);
        bufferThread.start();
    }

    public void stopPlayback() {
        if (bufferThread == null) return;

        isPlaying = false;

        try {
            bufferThread.join();
        } catch (InterruptedException e) {
            e.printStackTrace();
        }

        isPlayingStreamHandler.change(false);
        bufferThread = null;

        if (audioTrack != null) {
            audioTrack.stop();
        }
    }

    public void release() {
        if (isPlaying())
            stopPlayback();
        if (audioTrack != null) {
            audioTrack.release();
        }
    }
}
