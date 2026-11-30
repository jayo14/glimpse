import 'package:dio/dio.dart';
import '../../../core/network/api_client.dart';
import '../../auth/models/user_model.dart';

class UserRepository {
  final Dio _dio = ApiClient.instance;

  Future<UserModel> getUserContext() async {
    try {
      final response = await _dio.get('/user/me');
      return _fromPayload(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      if (e.response != null && e.response?.data != null) {
        throw Exception(e.response?.data['message'] ?? 'Failed to get user context');
      }
      throw Exception('Network error or server unavailable');
    }
  }

  Future<UserModel> updateProfile(Map<String, dynamic> data) async {
    try {
      final response = await _dio.post('/user/profile-update', data: data);
      return _fromPayload(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      if (e.response != null && e.response?.data != null) {
        throw Exception(e.response?.data['message'] ?? 'Failed to update profile');
      }
      throw Exception('Network error or server unavailable');
    }
  }

  UserModel _fromPayload(Map<String, dynamic> payload) {
    final user = payload['user'];
    final profile = payload['profile'];

    final merged = <String, dynamic>{};
    if (user is Map<String, dynamic>) merged.addAll(user);
    if (profile is Map<String, dynamic>) merged.addAll(profile);

    return UserModel.fromJson(merged);
  }
}
