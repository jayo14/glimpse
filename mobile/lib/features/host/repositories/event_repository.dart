import 'dart:io';

import 'package:dio/dio.dart';
import '../../../core/network/api_client.dart';
import '../models/event_model.dart';
import '../models/upload_response.dart';

class EventRepository {
  final Dio _dio = ApiClient.instance;

  Future<EventModel> createEvent(Map<String, dynamic> data) async {
    try {
      final response = await _dio.post('/event/create', data: data);
      return EventModel.fromJson(response.data['event']);
    } on DioException catch (e) {
      throw _message(e, 'Failed to create event');
    }
  }

  Future<UploadResponse> requestUpload(String eventId, String filename,
      {String roleType = 'PHOTOGRAPHER'}) async {
    try {
      final response = await _dio.post(
        '/event/$eventId/media-upload',
        queryParameters: {'filename': filename},
        data: {'role_type': roleType},
      );
      return UploadResponse.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _message(e, 'Failed to request upload signature');
    }
  }

  /// Requests a signed URL, streams the file to storage, then tells the API to
  /// queue the photo for face detection and matching.
  Future<void> uploadPhoto(
    String eventId,
    File file, {
    String roleType = 'PHOTOGRAPHER',
  }) async {
    final filename = file.uri.pathSegments.isNotEmpty
        ? file.uri.pathSegments.last
        : 'photo_${DateTime.now().millisecondsSinceEpoch}.jpg';

    final upload = await requestUpload(eventId, filename, roleType: roleType);
    final photoId = upload.photoId;
    if (photoId == null) {
      throw Exception('Upload was not staged. Check your event access.');
    }

    try {
      final storageDio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 90),
        receiveTimeout: const Duration(seconds: 90),
      ));

      await storageDio.put(
        upload.uploadUrl,
        data: file.openRead(),
        options: Options(
          contentType: 'image/jpeg',
          headers: {
            'x-upsert': 'true',
            'Content-Length': await file.length(),
          },
        ),
      );
    } on DioException catch (e) {
      throw _message(e, 'Failed to upload photo to storage');
    }

    // Only enqueue processing once the object is fully written.
    try {
      await _dio.post('/event/$eventId/photos/$photoId/process');
    } on DioException catch (e) {
      throw _message(e, 'Photo uploaded but recognition could not start');
    }
  }

  /// Uploads the event cover. The API updates [Event.coverImageUrl] when the
  /// signed URL is issued, so no processing step is needed.
  Future<void> uploadCover(String eventId, File file) async {
    final filename = file.uri.pathSegments.isNotEmpty
        ? file.uri.pathSegments.last
        : 'cover_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final upload = await requestUpload(
      eventId,
      'cover_asset_$filename',
      roleType: 'PHOTOGRAPHER',
    );

    try {
      await Dio().put(
        upload.uploadUrl,
        data: file.openRead(),
        options: Options(
          contentType: 'image/jpeg',
          headers: {
            'x-upsert': 'true',
            'Content-Length': await file.length(),
          },
        ),
      );
    } on DioException catch (e) {
      throw _message(e, 'Failed to upload event cover');
    }
  }

  Future<List<EventModel>> fetchEvents() async {
    try {
      final response = await _dio.get('/event');
      final raw = response.data['events'] as List<dynamic>? ?? [];
      return raw
          .map((item) => EventModel.fromJson(item as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw _message(e, 'Failed to load your events');
    }
  }

  Future<EventStats> fetchStats(String eventId) async {
    try {
      final response = await _dio.get('/event/$eventId/stats');
      return EventStats.fromJson(
        response.data['stats'] as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      throw _message(e, 'Failed to load event stats');
    }
  }

  Future<void> addCollaborator(String eventId, String email) async {
    try {
      await _dio.post('/event/$eventId/collaborators', data: {'email': email});
    } on DioException catch (e) {
      throw _message(e, 'Failed to add collaborator');
    }
  }

  Exception _message(DioException e, String fallback) {
    final data = e.response?.data;
    if (data is Map && data['message'] != null) {
      return Exception(data['message']);
    }
    return Exception(fallback);
  }
}
