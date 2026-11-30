import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/access_response.dart';
import '../models/gallery_models.dart';
import '../repositories/guest_repository.dart';

final guestRepositoryProvider = Provider((ref) => GuestRepository());

final guestProvider = AsyncNotifierProvider<GuestNotifier, AccessResponse?>(() {
  return GuestNotifier();
});

final galleryProvider =
    AsyncNotifierProvider<GalleryNotifier, GalleryResponse?>(() {
  return GalleryNotifier();
});

class GuestNotifier extends AsyncNotifier<AccessResponse?> {
  late final GuestRepository _guestRepository;

  /// Path of the last selfie captured on the recognition screen. Kept outside
  /// the access state because it is transient and only needed for upload.
  String? capturedSelfiePath;

  @override
  Future<AccessResponse?> build() async {
    _guestRepository = ref.watch(guestRepositoryProvider);
    return null;
  }

  Future<void> verifyAccess({String? eventId, String? token}) async {
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      return await _guestRepository.verifyAccess(eventId: eventId, token: token);
    });
    state = result;
    if (result.hasError) {
      throw result.error!;
    }
  }

  void setCapturedSelfie(String path) {
    capturedSelfiePath = path;
  }

  /// Uploads the captured selfie and registers the guest's face for the
  /// currently verified event.
  Future<SelfieUploadResponse> submitSelfie(String profileId) async {
    final event = state.value;
    final path = capturedSelfiePath;

    if (event == null) {
      throw Exception('Verify an event before registering your face.');
    }
    if (path == null) {
      throw Exception('Take a selfie before continuing.');
    }

    return _guestRepository.submitSelfie(
      profileId: profileId,
      eventId: event.eventId,
      file: File(path),
    );
  }
}

class GalleryNotifier extends AsyncNotifier<GalleryResponse?> {
  late final GuestRepository _guestRepository;

  @override
  Future<GalleryResponse?> build() async {
    _guestRepository = ref.watch(guestRepositoryProvider);
    return null;
  }

  Future<GalleryResponse?> load(String eventId) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => _guestRepository.fetchGallery(eventId),
    );
    return state.value;
  }

  void clear() {
    state = const AsyncValue.data(null);
  }
}
