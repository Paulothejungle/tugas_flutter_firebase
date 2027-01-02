import 'dart:convert';

import 'package:flutter_firebase/api/api_config.dart';

/// [Materi 10] Model untuk fitur chat.
///
/// Status pesan milik kita (seperti WhatsApp):
///   sending   🕓  sedang dikirim (belum sampai server)
///   failed    ⚠️  gagal dikirim (ketuk untuk kirim ulang)
///   sent      ✓   tersimpan di server
///   delivered ✓✓  sudah sampai di HP penerima
///   read      ✓✓ (biru) sudah dibaca penerima
enum MessageStatus { sending, failed, sent, delivered, read }
 
/// User yang bisa diajak chat (dari GET /api/me/contacts).
class ChatUser {
  final int id;
  final String? name;
  final String email;
  final String? nim;
  final String? prodi;
  final String role;
  final String? photoUrl;
 
  const ChatUser({
    required this.id,
    this.name,
    required this.email,
    this.nim,
    this.prodi,
    this.role = 'mahasiswa',
    this.photoUrl,
  });
 
  factory ChatUser.fromJson(Map<String, dynamic> json) => ChatUser(
        id: json['id'] as int,
        name: json['name'] as String?,
        email: json['email'] as String,
        nim: json['nim'] as String?,
        prodi: json['prodi'] as String?,
        role: json['role'] as String? ?? 'mahasiswa',
        photoUrl: json['photo_url'] as String?,
      );
 
  String get displayName => name ?? email;

  String? get resolvedPhotoUrl {
    if (photoUrl == null || photoUrl!.isEmpty) return null;
    if (photoUrl!.startsWith('http://') || photoUrl!.startsWith('https://')) {
      return photoUrl;
    }
    final base = Uri.parse(ApiConfig.baseUrl);
    return '${base.scheme}://${base.authority}$photoUrl';
  }
}
 
/// Satu pesan.
class ChatMessage {
  /// null jika pesan masih dikirim (belum punya id dari server)
  final int? id;
  final int conversationId;
  final int senderId;
  final String? senderName;
  final String body;
 
  /// ID buatan aplikasi → mencegah pesan dobel saat dikirim ulang
  final String? clientId;
  final DateTime createdAt;
  final DateTime? editedAt;
  final DateTime? deletedAt;
  final bool isMine;

  /// Hanya untuk pesan yang sedang/gagal dikirim (status lain dihitung dari server)
  final MessageStatus? localStatus;

  const ChatMessage({
    this.id,
    required this.conversationId,
    required this.senderId,
    this.senderName,
    required this.body,
    this.clientId,
    required this.createdAt,
    this.editedAt,
    this.deletedAt,
    required this.isMine,
    this.localStatus,
  });

  bool get isEdited => editedAt != null;
  bool get isDeleted => deletedAt != null;

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: json['id'] as int,
        conversationId: json['conversation_id'] as int,
        senderId: json['sender_id'] as int,
        senderName: json['sender_name'] as String?,
        body: json['body'] as String? ?? '',
        clientId: json['client_id'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
        editedAt: json['edited_at'] == null
            ? null
            : DateTime.parse(json['edited_at'] as String),
        deletedAt: json['deleted_at'] == null
            ? null
            : DateTime.parse(json['deleted_at'] as String),
        isMine: json['is_mine'] as bool? ?? false,
      );
 
  /// Pesan sementara yang ditampilkan SEBELUM server menjawab ("optimistic UI").
  factory ChatMessage.pending({
    required int conversationId,
    required String body,
    required String clientId,
  }) =>
      ChatMessage(
        conversationId: conversationId,
        senderId: 0,
        body: body,
        clientId: clientId,
        createdAt: DateTime.now(),
        isMine: true,
        localStatus: MessageStatus.sending,
      );
 
  ChatMessage copyWith({
    String? body,
    DateTime? editedAt,
    DateTime? deletedAt,
    MessageStatus? localStatus,
  }) =>
      ChatMessage(
        id: id,
        conversationId: conversationId,
        senderId: senderId,
        senderName: senderName,
        body: body ?? this.body,
        clientId: clientId,
        createdAt: createdAt,
        editedAt: editedAt ?? this.editedAt,
        deletedAt: deletedAt ?? this.deletedAt,
        isMine: isMine,
        localStatus: localStatus,
      );
 
  /// Hitung status centang dari "progres" lawan bicara yang dikirim server:
  ///   deliveredUpTo = id pesan terakhir yang sudah SAMPAI di HP lawan
  ///   readUpTo      = id pesan terakhir yang sudah DIBACA lawan
  MessageStatus statusWith({required int deliveredUpTo, required int readUpTo}) {
    if (localStatus != null) return localStatus!;
    if (id == null) return MessageStatus.sending;
    if (readUpTo >= id!) return MessageStatus.read;
    if (deliveredUpTo >= id!) return MessageStatus.delivered;
    return MessageStatus.sent;
  }
}
 
/// Satu percakapan di daftar chat (GET /api/me/chats).
class Conversation {
  final int id;
  final String type; // "private" / "group"
  final String title;
  final ChatUser? peer; // lawan bicara (chat private)
  final ChatMessage? lastMessage;
  final int unreadCount;
  final int deliveredUpTo;
  final int readUpTo;
 
  const Conversation({
    required this.id,
    required this.type,
    required this.title,
    this.peer,
    this.lastMessage,
    this.unreadCount = 0,
    this.deliveredUpTo = 0,
    this.readUpTo = 0,
  });
 
  factory Conversation.fromJson(Map<String, dynamic> json) => Conversation(
        id: json['id'] as int,
        type: json['type'] as String? ?? 'private',
        title: json['title'] as String? ?? 'Chat',
        peer: json['peer'] == null
            ? null
            : ChatUser.fromJson(json['peer'] as Map<String, dynamic>),
        lastMessage: json['last_message'] == null
            ? null
            : ChatMessage.fromJson(json['last_message'] as Map<String, dynamic>),
        unreadCount: json['unread_count'] as int? ?? 0,
        deliveredUpTo: json['delivered_up_to'] as int? ?? 0,
        readUpTo: json['read_up_to'] as int? ?? 0,
      );
 
  /// Status centang pesan terakhir (hanya berarti jika pesan itu milik kita).
  MessageStatus? get lastMessageStatus => lastMessage?.isMine == true
      ? lastMessage!.statusWith(deliveredUpTo: deliveredUpTo, readUpTo: readUpTo)
      : null;
}
 
/// Hasil GET /api/me/chats
class ChatList {
  final List<Conversation> items;
  final int totalUnread;
 
  const ChatList({required this.items, required this.totalUnread});
}
 
/// Hasil GET /api/me/chats/{id}/messages
class MessagePage {
  final List<ChatMessage> messages;
  final int deliveredUpTo;
  final int readUpTo;
  final bool hasMore; // masih ada pesan yang lebih lama?
 
  const MessagePage({
    required this.messages,
    required this.deliveredUpTo,
    required this.readUpTo,
    required this.hasMore,
  });
}

/// Metadata preview balasan status WA yang disisipkan di awal body pesan.
class StatusReplyPreview {
  static const prefix = '[[STATUS_REPLY:';
  static const suffix = ']]\n';

  final int? statusId;
  final int? userId;
  final String type; // 'text' atau 'image'
  final String preview;
  final String? backgroundColor;
  final String? imagePath;
  final String replyText;

  const StatusReplyPreview({
    this.statusId,
    this.userId,
    required this.type,
    required this.preview,
    this.backgroundColor,
    this.imagePath,
    required this.replyText,
  });

  bool get isImage =>
      type == 'image' && imagePath != null && imagePath!.isNotEmpty;

  String? get resolvedImageUrl {
    if (imagePath == null || imagePath!.isEmpty) return null;
    if (imagePath!.startsWith('http://') || imagePath!.startsWith('https://')) {
      return imagePath;
    }
    final base = Uri.parse(ApiConfig.baseUrl);
    return '${base.scheme}://${base.authority}$imagePath';
  }

  static String encode({
    int? statusId,
    int? userId,
    required String type,
    required String preview,
    String? backgroundColor,
    String? imagePath,
    required String replyText,
  }) {
    final payload = jsonEncode({
      'status_id': ?statusId,
      'user_id': ?userId,
      'type': type,
      'preview': preview,
      'color': ?backgroundColor,
      'image_path': ?imagePath,
    });
    return '$prefix$payload$suffix$replyText';
  }

  static StatusReplyPreview? tryParse(String rawBody) {
    if (!rawBody.startsWith(prefix)) return null;
    final endIdx = rawBody.indexOf(suffix);
    if (endIdx < 0) return null;
    final jsonPart = rawBody.substring(prefix.length, endIdx);
    final replyText = rawBody.substring(endIdx + suffix.length);
    try {
      final map = jsonDecode(jsonPart) as Map<String, dynamic>;
      return StatusReplyPreview(
        statusId: (map['status_id'] as num?)?.toInt(),
        userId: (map['user_id'] as num?)?.toInt(),
        type: map['type'] as String? ?? 'text',
        preview: map['preview'] as String? ?? '',
        backgroundColor: map['color'] as String?,
        imagePath: map['image_path'] as String?,
        replyText: replyText,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Penanda pesan diteruskan (forwarded) ala WhatsApp.
class ForwardedMessage {
  static const prefix = '[[FORWARDED]]\n';

  static String encode(String text) {
    final clean = tryParse(text) ?? text;
    return '$prefix$clean';
  }

  static String? tryParse(String rawBody) {
    if (!rawBody.startsWith(prefix)) return null;
    return rawBody.substring(prefix.length);
  }
}

