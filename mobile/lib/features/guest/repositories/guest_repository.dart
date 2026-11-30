import 'dart:io';

import 'package:dio/dio.dart';
import '../../../core/network/api_client.dart';
import '../models/access_response.dart';
import '../models/gallery_models.dart';

class GuestRepository {
  final Dio _dio = ApiClient.instance;
  final Dio _processing = ApiClient.processing;

  Future<AccessResponse> verifyAccess({String? eventId, String? token}) async {
    try {
      final response = await _dio.post('/event/verify-access', data: {
        if (eventId != null) 'event_id': eventId,
        if (token != null) 'token': token,
      });
      return AccessResponse.fromJson(response.data);
    } on DioException catch (e) {
      throw _message(e, 'Access denied');
    }
  }

  Future<EventDetails> fetchEvent(String eventId) async {
    try {
      final response = await _dio.get('/event/$eventId');
      return EventDetails.fromJson(
        response.data['event'] as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      throw _message(e, 'Failed to load event');
    }
  }

  /// Sends the captured selfie to the recognition service. The service
  /// validates that exactly one clear face is present and writes the embedding.
  Future<SelfieUploadResponse> submitSelfie({
    required String profileId,
    required String eventId,
    required File file,
  }) async {
    try {
      final form = FormData.fromMap({
        'profile_id': profileId,
        'event_id': eventId,
        'file': await MultipartFile.fromFile(file.path, filename: 'selfie.jpg'),
      });

      final response = await _processing.post(
        '/process/selfie',
        data: form,
      );
      return SelfieUploadResponse.fromJson(
        response.data as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      throw _message(e, 'Could not register your face');
    }
  }

  Future<GalleryResponse> fetchGallery(String eventId) async {
    try {
      final response = await _dio.get('/event/$eventId/gallery');
      return GalleryResponse.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _message(e, 'Failed to load your photos');
    }
  }

  Exception _message(DioException e, String fallback) {
    final data = e.response?.data;
    if (data is Map && data['message'] != null) {
      return Exception(data['message']);
    }
    if (data is Map && data['detail'] != null) {
      return Exception(data['detail']);
    }
    return Exception(fallback);
  }
}
