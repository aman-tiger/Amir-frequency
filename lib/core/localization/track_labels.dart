import 'package:get/get.dart';
import '../data/tracks_data.dart';

/// Shared app/native display labels. Machine IDs and clinical legacy names
/// must never leak into the system media title when translations are not ready.
String localizedTrackTitle(String id, String fallback) {
  if (id == 'water_eject') {
    final translated = 'water_eject'.tr;
    return translated == 'water_eject' ? 'Speaker tone' : translated;
  }
  final key = 'track_$id';
  final translated = key.tr;
  if (translated != key) return translated;
  final track = TracksData.getTrackById(id);
  return track?.categoryId == 'healing_wellness'
      ? 'Tone ${track!.frequency} Hz'
      : fallback;
}
