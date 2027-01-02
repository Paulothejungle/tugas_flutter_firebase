import 'package:flutter/material.dart';
import 'package:flutter_firebase/api/api_config.dart';

class StatusUser {
  final int id;
  final String? name;
  final String email;
  final String? photoUrl;

  const StatusUser({
    required this.id,
    this.name,
    required this.email,
    this.photoUrl,
  });

  factory StatusUser.fromJson(Map<String, dynamic> json) => StatusUser(
        id: json['id'] as int,
        name: json['name'] as String?,
        email: json['email'] as String? ?? '',
        photoUrl: json['photo_url'] as String?,
      );

  String get displayName => (name != null && name!.trim().isNotEmpty) ? name! : email;

  String? get resolvedPhotoUrl {
    if (photoUrl == null || photoUrl!.isEmpty) return null;
    if (photoUrl!.startsWith('http://') || photoUrl!.startsWith('https://')) {
      return photoUrl;
    }
    final base = Uri.parse(ApiConfig.baseUrl);
    return '${base.scheme}://${base.authority}$photoUrl';
  }
}

class StatusItem {
  final int id;
  final int userId;
  final String type; // 'text' atau 'image'
  final String text;
  final String backgroundColor;
  final String? imagePath;
  final DateTime createdAt;
  final DateTime expiresAt;
  final bool isMine;
  final bool isViewed;
  final int viewCount;

  const StatusItem({
    required this.id,
    required this.userId,
    required this.type,
    required this.text,
    required this.backgroundColor,
    this.imagePath,
    required this.createdAt,
    required this.expiresAt,
    required this.isMine,
    required this.isViewed,
    required this.viewCount,
  });

  bool get isImage => type == 'image' && imagePath != null && imagePath!.isNotEmpty;

  String? get resolvedImageUrl {
    if (imagePath == null || imagePath!.isEmpty) return null;
    if (imagePath!.startsWith('http://') || imagePath!.startsWith('https://')) {
      return imagePath;
    }
    final base = Uri.parse(ApiConfig.baseUrl);
    final origin = '${base.scheme}://${base.authority}';
    return '$origin$imagePath';
  }

  Color get parsedColor {
    final hex = backgroundColor.replaceFirst('#', '');
    if (hex.length == 6) {
      final val = int.tryParse('FF$hex', radix: 16);
      if (val != null) return Color(val);
    }
    return const Color(0xFF075E54);
  }

  factory StatusItem.fromJson(Map<String, dynamic> json) => StatusItem(
        id: json['id'] as int,
        userId: json['user_id'] as int,
        type: json['type'] as String? ?? 'text',
        text: json['text'] as String? ?? '',
        backgroundColor: json['background_color'] as String? ?? '#075E54',
        imagePath: json['image_path'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
        expiresAt: DateTime.parse(json['expires_at'] as String),
        isMine: json['is_mine'] as bool? ?? false,
        isViewed: json['is_viewed'] as bool? ?? false,
        viewCount: (json['view_count'] as num?)?.toInt() ?? 0,
      );
}

class UserStatusGroup {
  final StatusUser user;
  final List<StatusItem> items;
  final bool hasUnviewed;
  final DateTime latestAt;

  const UserStatusGroup({
    required this.user,
    required this.items,
    required this.hasUnviewed,
    required this.latestAt,
  });

  factory UserStatusGroup.fromJson(Map<String, dynamic> json) => UserStatusGroup(
        user: StatusUser.fromJson(json['user'] as Map<String, dynamic>),
        items: (json['items'] as List)
            .map((e) => StatusItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        hasUnviewed: json['has_unviewed'] as bool? ?? false,
        latestAt: DateTime.parse(json['latest_at'] as String),
      );
}

class StatusFeed {
  final List<StatusItem> myStatuses;
  final List<UserStatusGroup> otherStatuses;

  const StatusFeed({
    required this.myStatuses,
    required this.otherStatuses,
  });

  factory StatusFeed.fromJson(Map<String, dynamic> json) => StatusFeed(
        myStatuses: (json['my_statuses'] as List)
            .map((e) => StatusItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        otherStatuses: (json['other_statuses'] as List)
            .map((e) => UserStatusGroup.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class StatusViewer {
  final int id;
  final String? name;
  final String email;
  final String? photoUrl;
  final DateTime viewedAt;

  const StatusViewer({
    required this.id,
    this.name,
    required this.email,
    this.photoUrl,
    required this.viewedAt,
  });

  String get displayName => (name != null && name!.trim().isNotEmpty) ? name! : email;

  factory StatusViewer.fromJson(Map<String, dynamic> json) => StatusViewer(
        id: json['id'] as int,
        name: json['name'] as String?,
        email: json['email'] as String? ?? '',
        photoUrl: json['photo_url'] as String?,
        viewedAt: DateTime.parse(json['viewed_at'] as String),
      );
}
