class UserModel {
  final String id;
  final String email;
  final String? fullName;
  final String? role;

  UserModel({
    required this.id,
    required this.email,
    this.fullName,
    this.role,
  });

  bool get isHost => role?.toUpperCase() == 'HOST';
  bool get isPhotographer => role?.toUpperCase() == 'PHOTOGRAPHER';
  bool get isGuest => role?.toUpperCase() == 'GUEST';

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'] as String,
      email: json['email'] as String? ?? '',
      fullName: json['full_name'] as String? ?? json['fullName'] as String?,
      role: json['role'] as String?,
    );
  }
}

class AuthResponse {
  final bool success;
  final String message;
  final UserModel? user;
  final String? accessToken;
  final String? refreshToken;
  final bool emailConfirmationRequired;

  AuthResponse({
    required this.success,
    required this.message,
    this.user,
    this.accessToken,
    this.refreshToken,
    this.emailConfirmationRequired = false,
  });

  factory AuthResponse.fromJson(Map<String, dynamic> json) {
    UserModel? user;
    if (json['user'] != null) {
      final raw = Map<String, dynamic>.from(
        json['user'] as Map<String, dynamic>,
      );
      final profile = json['profile'];
      if (profile is Map<String, dynamic>) {
        raw['role'] = raw['role'] ?? profile['role'];
        raw['full_name'] = raw['full_name'] ?? profile['full_name'];
      }
      user = UserModel.fromJson(raw);
    }

    return AuthResponse(
      success: json['success'] ?? true,
      message: json['message'] ?? '',
      user: user,
      accessToken: json['access_token'] as String?,
      refreshToken: json['refresh_token'] as String?,
      emailConfirmationRequired: json['email_confirmation_required'] ?? false,
    );
  }
}
