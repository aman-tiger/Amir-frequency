/// Owner-approved free tier. Stable IDs, independent of translated labels,
/// category filters, legacy isFree flags and locally stored purchase history.
class AudioAccessPolicy {
  static const freeTrackIds = {'velvet_night', 'peaceful_drift', 'amber_glow'};
  static bool isFree(String id) =>
      freeTrackIds.contains(id) || id == 'water_eject';
}
