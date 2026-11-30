import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import '../storage/secure_storage.dart';

class ApiClient {
  static final String _apiBaseUrl =
      dotenv.env['API_URL'] ?? 'http://10.0.2.2:5002/api/v1';

  static final String _processingBaseUrl =
      dotenv.env['PROCESSING_URL'] ?? 'http://10.0.2.2:8000/api/v1';

  static final Dio _dio = Dio(BaseOptions(
    baseUrl: _apiBaseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 15),
    headers: {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    },
  ));

  /// Recognition service client. Multipart requests set their own content type.
  static final Dio _processing = Dio(BaseOptions(
    baseUrl: _processingBaseUrl,
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 60),
    headers: {'Accept': 'application/json'},
  ));

  static void initialize() {
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final accessToken = await SecureStorage.getAccessToken();
        if (accessToken != null) {
          options.headers['Authorization'] = 'Bearer $accessToken';
        }
        return handler.next(options);
      },
      onError: (DioException e, handler) async {
        final path = e.requestOptions.path;
        final isAuthPath = path.contains('/auth/login') ||
            path.contains('/auth/refresh') ||
            path.contains('/auth/register') ||
            path.contains('/auth/reset-password');

        if (e.response?.statusCode == 401 && !isAuthPath) {
          try {
            final refreshToken = await SecureStorage.getRefreshToken();
            if (refreshToken == null) {
              await SecureStorage.clearTokens();
              return handler.next(e);
            }

            final refreshResponse = await _dio.post('/auth/refresh', data: {
              'refresh_token': refreshToken,
            });

            if (refreshResponse.statusCode == 200) {
              final newAccessToken = refreshResponse.data['access_token'];
              final newRefreshToken = refreshResponse.data['refresh_token'];
              if (newAccessToken == null) {
                await SecureStorage.clearTokens();
                return handler.next(e);
              }

              await SecureStorage.saveTokens(
                accessToken: newAccessToken,
                refreshToken: newRefreshToken,
              );

              final opts = Options(
                method: e.requestOptions.method,
                headers: Map<String, dynamic>.from(e.requestOptions.headers),
                responseType: e.requestOptions.responseType,
                contentType: e.requestOptions.contentType,
                followRedirects: e.requestOptions.followRedirects,
                validateStatus: e.requestOptions.validateStatus,
              );
              opts.headers?['Authorization'] = 'Bearer $newAccessToken';

              final cloneReq = await _dio.request(
                e.requestOptions.path,
                options: opts,
                data: e.requestOptions.data,
                queryParameters: e.requestOptions.queryParameters,
              );
              return handler.resolve(cloneReq);
            }
          } catch (_) {
            await SecureStorage.clearTokens();
          }
        }
        return handler.next(e);
      },
    ));

    _processing.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final accessToken = await SecureStorage.getAccessToken();
        if (accessToken != null) {
          options.headers['Authorization'] = 'Bearer $accessToken';
        }
        return handler.next(options);
      },
    ));
  }

  static Dio get instance => _dio;
  static Dio get processing => _processing;
}
