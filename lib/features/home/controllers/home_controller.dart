import 'package:get/get.dart';
import '../../../core/models/category_model.dart';
import '../../../core/models/track_model.dart';
import '../../../core/data/tracks_data.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/storage_service.dart';
import '../views/main_shell.dart';

class HomeController extends GetxController {
  final RxList<Category> categories = <Category>[].obs;
  final Rx<Category?> selectedCategory = Rx<Category?>(null);
  final RxList<Track> displayedTracks = <Track>[].obs;
  final RxBool isPremiumUser = false.obs;

  @override
  void onInit() {
    super.onInit();
    _loadCategories();
    _checkPremiumStatus();
  }

  void _loadCategories() {
    categories.value = TracksData.getAllCategories();
    displayedTracks.value = TracksData.getAllTracks();
  }

  void _checkPremiumStatus() {
    final storage = Get.find<StorageService>();
    isPremiumUser.value = storage.isPremiumUser;

    ever(storage.hasPurchased, (bool purchased) {
      isPremiumUser.value = purchased;
    });
  }

  void selectCategory(Category? category) {
    selectedCategory.value = category;
    if (category == null) {
      displayedTracks.value = TracksData.getAllTracks();
    } else {
      displayedTracks.value = category.tracks;
    }
  }

  void onTrackTap(Track track) {
    if (track.isFree || isPremiumUser.value) {
      final audioService = Get.find<AudioService>();
      audioService.playFrequency(
        track.frequency,
        name: track.name,
        trackId: track.id,
        newPlaylist: displayedTracks,
      );

      final shellController = Get.find<MainShellController>();
      shellController.changeTab(2);
    } else {
      Get.toNamed('/paywall');
    }
  }

  String getCategoryDisplayName(Category? category) {
    return category?.name ?? 'All';
  }

  bool isCategorySelected(Category? category) {
    if (category == null && selectedCategory.value == null) {
      return true;
    }
    return selectedCategory.value?.id == category?.id;
  }
}
