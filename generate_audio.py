import wave
import struct
import math
import os

def generate_binaural_beat(filepath, carrier_freq, beat_freq, duration=10, sample_rate=44100):
    """
    Generates a stereo WAV file with a binaural beat.
    Left channel: carrier_freq
    Right channel: carrier_freq + beat_freq
    """
    n_samples = int(duration * sample_rate)
    
    # Calculate common period to make it loopable if possible
    # For binaural beats, the beat frequency determines the cycle.
    # We want duration to be a multiple of 1/beat_freq.
    # But 10 seconds is usually enough to loop without much notice if we crossfade.
    # However, for pure sine waves, if duration is a multiple of (1/freq), it's perfect.
    
    def get_loopable_duration(f1, f2, min_dur):
        # f1 is carrier, f2 is carrier + beat
        # We need dur * f1 = int and dur * f2 = int
        # dur * (f2 - f1) = dur * beat_freq = int
        # Smallest dur = 1 / gcd(f1, f2)
        # But we'll just stick to a fixed duration for now and ensure zero-crossing or long enough
        return min_dur

    with wave.open(filepath, 'w') as wav:
        wav.setnchannels(2) # Stereo
        wav.setsampwidth(2) # 16-bit
        wav.setframerate(sample_rate)
        
        for i in range(n_samples):
            t = float(i) / sample_rate
            
            # Left channel
            val_l = math.sin(2.0 * math.pi * carrier_freq * t)
            # Right channel
            val_r = math.sin(2.0 * math.pi * (carrier_freq + beat_freq) * t)
            
            # Convert to signed 16-bit
            # Use 0.5 amplitude to avoid clipping when combined (though they are separate channels)
            # Actually 0.8 is fine for separate channels.
            packed_l = struct.pack('<h', int(val_l * 32767 * 0.8))
            packed_r = struct.pack('<h', int(val_r * 32767 * 0.8))
            
            wav.writeframesraw(packed_l + packed_r)

# Ensure directory exists
output_dir = r"d:\flutter_projects\musicapp\assets\audio"
if not os.path.exists(output_dir):
    os.makedirs(output_dir)

# Define tracks (from TracksData)
tracks = [
    # Deep Rest
    ("velvet_night", 3.5),
    ("peaceful_drift", 4.0),
    ("amber_glow", 4.8),
    ("starlight_embrace", 3.0),
    ("midnight_waves", 2.5),
    ("soft_twilight", 3.8),
    ("lunar_rhythm", 4.2),
    # Mental Focus
    ("laser_focus", 18.0),
    ("clarity_surge", 16.0),
    ("power_wave", 20.0),
    ("gamma_boost", 40.0),
    ("precision_mind", 14.0),
    ("brilliant_flow", 10.0),
    ("peak_performance", 25.0),
    # Calm Relaxation
    ("tranquil_stream", 6.0),
    ("gentle_meadow", 5.0),
    ("harmony_blend", 4.5),
    ("quiet_sanctuary", 8.3),
    ("azure_stillness", 9.2),
    ("evening_peace", 7.0),
    ("silk_comfort", 6.8),
    # Meditation Zen
    ("inner_presence", 10.0),
    ("flowing_consciousness", 7.2),
    ("heart_resonance", 5.0),
    ("summit_clarity", 8.0),
    ("awakened_mind", 3.0),
    ("third_eye_pulse", 7.0),
    ("cosmic_connection", 6.8),
    # Energy Vitality
    ("morning_surge", 15.0),
    ("power_awakening", 12.0),
    ("vitality_pulse", 18.0),
    ("dynamic_drive", 20.0),
    ("refresh_wave", 14.0),
    ("ultimate_boost", 22.0),
    ("max_potential", 25.0),
    # Healing Wellness (higher frequencies)
    ("cellular_renewal", 528.0),
    ("body_harmony", 432.0),
    ("immune_support", 285.0),
    ("nerve_soothe", 174.0),
    ("tissue_repair", 639.0),
    ("deep_restoration", 396.0),
    ("complete_wellness", 741.0),
    # Water Ejection
    ("water_eject", 165.0) # Actually it uses square wave for water eject
]

carrier = 300.0

for track_id, freq in tracks:
    filename = f"{track_id}.wav"
    filepath = os.path.join(output_dir, filename)
    print(f"Generating {filename}...")
    if track_id == "water_eject":
         # Square wave for water eject
         def generate_square_wave(filepath, freq, duration=10, sample_rate=44100):
            n_samples = int(duration * sample_rate)
            with wave.open(filepath, 'w') as wav:
                wav.setnchannels(1) # Mono is enough for water eject but let's keep it consistent if needed? 
                # Actually AudioService sets balance etc.
                wav.setnchannels(2)
                wav.setsampwidth(2)
                wav.setframerate(sample_rate)
                for i in range(n_samples):
                    t = float(i) / sample_rate
                    val = 1.0 if math.sin(2.0 * math.pi * freq * t) >= 0 else -1.0
                    packed = struct.pack('<h', int(val * 32767 * 0.8))
                    wav.writeframesraw(packed + packed)
         generate_square_wave(filepath, 165.0)
    else:
        generate_binaural_beat(filepath, carrier, freq)

print("Finished generating all tracks.")
