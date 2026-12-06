import 'tracks_data.dart';

/// Lossless bundling aliases only. Original WAVs remain in the repository.
/// Every alias is verified byte-for-byte against its original in the suite.
/// Equal bytes do NOT prove that the original frequency labels are accurate.
class AudioAssets {
  static const aliases = {
    'max_potential': 'peak_performance',
    'third_eye_pulse': 'evening_peace',
    'heart_resonance': 'gentle_meadow',
    'inner_presence': 'brilliant_flow',
    'dynamic_drive': 'power_wave',
    'vitality_pulse': 'laser_focus',
    'awakened_mind': 'starlight_embrace',
    'cosmic_connection': 'silk_comfort',
    'refresh_wave': 'precision_mind',
  };

  static String forTrack(String id) {
    if (TracksData.getTrackById(id) == null) {
      throw ArgumentError.value(id, 'id', 'Unknown catalog track');
    }
    return 'assets/audio/${aliases[id] ?? id}.wav';
  }
}
