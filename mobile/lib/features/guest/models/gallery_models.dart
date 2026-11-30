class GalleryPhoto {
  final String id;
  final String? url;
  final String storagePath;
  final DateTime? takenAt;
  final String? roleType;
  final double confidence;

  GalleryPhoto({
    required this.id,
    required this.url,
    required this.storagePath,
    this.takenAt,
    this.roleType,
    required this.confidence,
  });

  factory GalleryPhoto.fromJson(Map<String, dynamic> json) {
    return GalleryPhoto(
      id: json['id'] as String,
      url: json['url'] as String?,
      storagePath: json['storagePath'] as String? ??
          json['storage_path'] as String? ??
          '',
      takenAt: json['takenAt'] != null
          ? DateTime.tryParse(json['takenAt'].toString())
          : null,
      roleType: json['roleType'] as String? ?? json['role_type'] as String?,
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0,
    );
  }
}

class GalleryResponse {
  final String eventId;
  final int count;
  final List<GalleryPhoto> photos;

  GalleryResponse({
    required this.eventId,
    required this.count,
    required this.photos,
  });

  factory GalleryResponse.fromJson(Map<String, dynamic> json) {
    final rawPhotos = (json['photos'] as List<dynamic>? ?? []);
    return GalleryResponse(
      eventId: json['eventId'] as String? ?? json['event_id'] as String? ?? '',
      count: json['count'] as int? ?? rawPhotos.length,
      photos: rawPhotos
          .map((item) => GalleryPhoto.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}

class SelfieUploadResponse {
  final String status;
  final String? storagePath;
  final int matchedFaces;

  SelfieUploadResponse({
    required this.status,
    this.storagePath,
    required this.matchedFaces,
  });

  factory SelfieUploadResponse.fromJson(Map<String, dynamic> json) {
    return SelfieUploadResponse(
      status: json['status'] as String? ?? 'success',
      storagePath: json['storage_path'] as String?,
      matchedFaces: json['matched_faces'] as int? ?? 0,
    );
  }
}

class EventDetails {
  final String id;
  final String title;
  final String? description;
  final String? location;
  final String? qrCodeUrl;
  final int guestPhotoLimit;
  final int photoCount;
  final int guestCount;
  final int shotsUsed;
  final bool isHost;
  final bool isCollaborator;
  final bool isRegisteredGuest;

  EventDetails({
    required this.id,
    required this.title,
    this.description,
    this.location,
    this.qrCodeUrl,
    required this.guestPhotoLimit,
    required this.photoCount,
    required this.guestCount,
    required this.shotsUsed,
    required this.isHost,
    required this.isCollaborator,
    required this.isRegisteredGuest,
  });

  factory EventDetails.fromJson(Map<String, dynamic> json) {
    return EventDetails(
      id: json['id'] as String,
      title: json['title'] as String,
      description: json['description'] as String?,
      location: json['location'] as String?,
      qrCodeUrl: json['qrCodeUrl'] as String? ?? json['qr_code_url'] as String?,
      guestPhotoLimit: json['guestPhotoLimit'] as int? ??
          json['guest_photo_limit'] as int? ??
          15,
      photoCount: json['photoCount'] as int? ?? 0,
      guestCount: json['guestCount'] as int? ?? 0,
      shotsUsed: json['shotsUsed'] as int? ?? 0,
      isHost: json['isHost'] as bool? ?? false,
      isCollaborator: json['isCollaborator'] as bool? ?? false,
      isRegisteredGuest: json['isRegisteredGuest'] as bool? ?? false,
    );
  }
}
