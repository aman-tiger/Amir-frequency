import 'tracks_data.dart';

/// Lossless bundling aliases only. Original WAVs remain in the repository.
/// Every alias is verified byte-for-byte against its original in the suite.
/// Equal bytes do NOT prove that the original frequency labels are accurate.
class AudioAssets {
  static const aliases = {
    'max_potential': 'peak_performance',
    'third_eye_pulse': 'evening_peace',
    'deep_restoration': 'evening_peace',
    'heart_resonance': 'gentle_meadow',
    'immune_support': 'gentle_meadow',
    'nerve_soothe': 'peaceful_drift',
    'cellular_renewal': 'summit_clarity',
    'inner_presence': 'brilliant_flow',
    'complete_wellness': 'brilliant_flow',
    'dynamic_drive': 'power_wave',
    'vitality_pulse': 'laser_focus',
    'awakened_mind': 'starlight_embrace',
    'cosmic_connection': 'silk_comfort',
    'refresh_wave': 'precision_mind',
    'body_harmony': 'tranquil_stream',
  };

  static String forTrack(String id) {
    if (TracksData.getTrackById(id) == null) {
      throw ArgumentError.value(id, 'id', 'Unknown catalog track');
    }
    return 'assets/audio/${aliases[id] ?? id}.wav';
  }
}
