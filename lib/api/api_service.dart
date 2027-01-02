
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_firebase/models/run.dart';
import 'package:flutter_firebase/api/api_config.dart';
import 'package:flutter_firebase/models/app_notification.dart';
import 'package:flutter_firebase/models/chat.dart';
import 'package:flutter_firebase/models/status.dart';
import 'package:flutter_firebase/models/user_profile.dart';

/// Error dari API, berisi pesan yang siap ditampilkan ke user.
class ApiException implements Exception {
  final String message;
  final int? statusCode;

  /// Error per field dari server (status 422).
  final Map<String, String> fieldErrors;

  ApiException(
    this.message, {
    this.statusCode,
    this.fieldErrors = const {},
  });

  @override
  String toString() => message;
}

/// Semua komunikasi aplikasi dengan backend ada di sini.
/// Halaman (screen) tidak memanggil HTTP langsung.
class ApiService {
  ApiService._();

  // ================================================================
  // BAGIAN 1 — REQUEST ENGINE
  // ================================================================

  /// Header untuk setiap request.
  /// Firebase ID token dikirim sebagai Bearer token.
  static Future<Map<String, String>> _headers() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw ApiException(
        'Anda belum login',
        statusCode: 401,
      );
    }

    final idToken = await user.getIdToken();

    if (idToken == null) {
      throw ApiException(
        'Gagal mendapatkan Firebase ID Token',
        statusCode: 401,
      );
    }

    return {
      'Authorization': 'Bearer $idToken',
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
  }

  /// Kirim request lalu kembalikan JSON response.
  static Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final url = Uri.parse('${ApiConfig.baseUrl}$path');
    final headers = await _headers();

    final encoded = body == null ? null : jsonEncode(body);

    http.Response response;

    try {
      final Future<http.Response> request = switch (method) {
        'GET' => http.get(url, headers: headers),
        'POST' => http.post(
            url,
            headers: headers,
            body: encoded,
          ),
        'PUT' => http.put(
            url,
            headers: headers,
            body: encoded,
          ),
        'PATCH' => http.patch(
            url,
            headers: headers,
            body: encoded,
          ),
        'DELETE' => http.delete(
            url,
            headers: headers,
            body: encoded,
          ),
        _ => throw ArgumentError(
            'Method tidak dikenal: $method',
          ),
      };

      response = await request.timeout(ApiConfig.timeout);
    } on TimeoutException {
      throw ApiException(
        'Server tidak merespons. Coba lagi nanti.',
      );
    } on http.ClientException catch (e) {
      throw ApiException(
        'Tidak bisa terhubung ke server '
        '(${ApiConfig.baseUrl}).\n${e.message}',
      );
    }

    debugPrint(
      '[API] $method $path → ${response.statusCode}',
    );

    Map<String, dynamic> json;

    try {
      json = jsonDecode(response.body) as Map<String, dynamic>;
    } on FormatException {
      throw ApiException(
        'Respons server bukan JSON '
        '(status ${response.statusCode})',
        statusCode: response.statusCode,
      );
    } on TypeError {
      throw ApiException(
        'Format JSON dari server tidak sesuai',
        statusCode: response.statusCode,
      );
    }

    if (json['success'] != true) {
      final errors = (json['errors'] as Map?)?.map(
            (key, value) => MapEntry(
              key.toString(),
              value.toString(),
            ),
          ) ??
          <String, String>{};

      throw ApiException(
        json['message']?.toString() ?? 'Terjadi kesalahan',
        statusCode: response.statusCode,
        fieldErrors: errors,
      );
    }

    return json;
  }

  // ================================================================
  // BAGIAN 2 — USER PROFILE
  // ================================================================

  /// POST /api/me/login
  /// Catat login dan ambil profil dari database.
  static Future<UserProfile> login() async {
    final json = await _send('POST', '/me/login');

    return UserProfile.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  /// GET /api/me
  /// Ambil profil user yang sedang login.
  static Future<UserProfile> getProfile() async {
    final json = await _send('GET', '/me');

    return UserProfile.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  /// PUT /api/me
  /// Ubah profil user.
  static Future<UserProfile> updateProfile({
    required String name,
    required String nim,
    required String prodi,
    int? angkatan,
    String? phone,
  }) async {
    final json = await _send(
      'PUT',
      '/me',
      body: {
        'name': name,
        'nim': nim,
        'prodi': prodi,
        'angkatan': angkatan,
        'phone': phone,
      },
    );

    return UserProfile.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  /// POST /api/me/photo — unggah foto profil baru.
  static Future<UserProfile> uploadProfilePhoto(File imageFile) async {
    final json = await _postMultipart(
      '/me/photo',
      fieldName: 'photo',
      file: imageFile,
    );
    return UserProfile.fromJson(json['data'] as Map<String, dynamic>);
  }

  /// DELETE /api/me/photo — hapus foto profil.
  static Future<UserProfile> deleteProfilePhoto() async {
    final json = await _send('DELETE', '/me/photo');
    return UserProfile.fromJson(json['data'] as Map<String, dynamic>);
  }

  static Future<Map<String, dynamic>> _postMultipart(
    String path, {
    required String fieldName,
    required File file,
    Map<String, String> fields = const {},
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw ApiException('Anda belum login', statusCode: 401);
    }
    final idToken = await user.getIdToken();
    if (idToken == null) {
      throw ApiException('Gagal mendapatkan Firebase ID Token', statusCode: 401);
    }

    final url = Uri.parse('${ApiConfig.baseUrl}$path');
    final request = http.MultipartRequest('POST', url)
      ..headers['Authorization'] = 'Bearer $idToken'
      ..headers['Accept'] = 'application/json'
      ..fields.addAll(fields)
      ..files.add(await http.MultipartFile.fromPath(fieldName, file.path));

    http.StreamedResponse streamed;
    try {
      streamed = await request.send().timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw ApiException('Upload gambar terlalu lama. Coba lagi nanti.');
    } on http.ClientException catch (e) {
      throw ApiException('Gagal mengunggah file: ${e.message}');
    }

    final body = await streamed.stream.bytesToString();
    Map<String, dynamic> json;
    try {
      json = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException(
        'Respons server bukan JSON (status ${streamed.statusCode})',
        statusCode: streamed.statusCode,
      );
    }

    if (json['success'] != true) {
      throw ApiException(
        json['message']?.toString() ?? 'Permintaan gagal',
        statusCode: streamed.statusCode,
      );
    }

    return json;
  }

  // ================================================================
  // BAGIAN 3 — FCM DEVICE
  // ================================================================

  /// POST /api/me/devices
  /// Daftarkan FCM token HP.
  static Future<void> registerDevice(String fcmToken) async {
    await _send(
      'POST',
      '/me/devices',
      body: {
        'fcm_token': fcmToken,
        'platform': defaultTargetPlatform.name,
      },
    );
  }

  /// DELETE /api/me/devices/{token}
  /// Hapus FCM token ketika logout.
  static Future<void> unregisterDevice(String fcmToken) async {
    await _send(
      'DELETE',
      '/me/devices/${Uri.encodeComponent(fcmToken)}',
    );
  }

  // ================================================================
  // BAGIAN 4 — NOTIFICATIONS
  // ================================================================

  /// GET /api/me/notifications
  /// Ambil daftar notifikasi.
  static Future<NotificationPage> getNotifications({
    bool unreadOnly = false,
  }) async {
    final query = unreadOnly ? '?unread=1' : '';

    final json = await _send(
      'GET',
      '/me/notifications$query',
    );

    final list = (json['data'] as List)
        .map(
          (item) => AppNotification.fromJson(
            item as Map<String, dynamic>,
          ),
        )
        .toList();

    return NotificationPage(
      items: list,
      unreadCount: (json['unread_count'] as num).toInt(),
    );
  }

  /// PATCH /api/me/notifications/{id}/read
  /// Tandai satu notifikasi sudah dibaca.
  static Future<void> markAsRead(int notificationId) async {
    await _send(
      'PATCH',
      '/me/notifications/$notificationId/read',
    );
  }

  /// PATCH /api/me/notifications/read-all
  /// Tandai semua notifikasi sudah dibaca.
  static Future<void> markAllAsRead() async {
    await _send(
      'PATCH',
      '/me/notifications/read-all',
    );
  }

  // ================================================================
  // BAGIAN 5 — [MATERI 10] CHAT
  // ================================================================

  /// GET /api/me/contacts?search=
  /// Ambil daftar user yang bisa diajak chat.
  static Future<List<ChatUser>> getContacts({
    String search = '',
  }) async {
    final query = search.isEmpty
        ? ''
        : '?search=${Uri.encodeQueryComponent(search)}';

    final json = await _send(
      'GET',
      '/me/contacts$query',
    );

    return (json['data'] as List)
        .map(
          (item) => ChatUser.fromJson(
            item as Map<String, dynamic>,
          ),
        )
        .toList();
  }

  /// GET /api/me/chats
  /// Ambil daftar percakapan dan total pesan belum dibaca.
  static Future<ChatList> getChats() async {
    final json = await _send(
      'GET',
      '/me/chats',
    );

    final items = (json['data'] as List)
        .map(
          (item) => Conversation.fromJson(
            item as Map<String, dynamic>,
          ),
        )
        .toList();

    return ChatList(
      items: items,
      totalUnread: (json['total_unread'] as num?)?.toInt() ?? 0,
    );
  }

  /// POST /api/me/chats
  /// Buka percakapan dengan user lain.
  static Future<Conversation> openChat(int userId) async {
    final json = await _send(
      'POST',
      '/me/chats',
      body: {
        'user_id': userId,
      },
    );

    return Conversation.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  /// GET /api/me/chats/{id}/messages
  ///
  /// afterId  = mengambil pesan baru.
  /// beforeId = mengambil pesan lama.
  static Future<MessagePage> getMessages(
    int chatId, {
    int? afterId,
    int? beforeId,
  }) async {
    final params = <String, String>{
      if (afterId != null) 'after_id': '$afterId',
      if (beforeId != null) 'before_id': '$beforeId',
    };

    final query = params.isEmpty
        ? ''
        : '?${Uri(queryParameters: params).query}';

    final json = await _send(
      'GET',
      '/me/chats/$chatId/messages$query',
    );

    return MessagePage(
      messages: (json['data'] as List)
          .map(
            (item) => ChatMessage.fromJson(
              item as Map<String, dynamic>,
            ),
          )
          .toList(),
      deliveredUpTo:
          (json['delivered_up_to'] as num?)?.toInt() ?? 0,
      readUpTo:
          (json['read_up_to'] as num?)?.toInt() ?? 0,
      hasMore: json['has_more'] as bool? ?? false,
    );
  }

  /// POST /api/me/chats/{id}/messages
  /// Kirim pesan ke user lain.
  static Future<ChatMessage> sendMessage(
    int chatId,
    String body,
    String clientId,
  ) async {
    final json = await _send(
      'POST',
      '/me/chats/$chatId/messages',
      body: {
        'body': body,
        'client_id': clientId,
      },
    );

    return ChatMessage.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  /// PATCH /api/me/chats/{id}/messages/{messageId}
  /// Edit isi pesan milik sendiri.
  static Future<ChatMessage> editMessage(
    int chatId,
    int messageId,
    String body,
  ) async {
    final json = await _send(
      'PATCH',
      '/me/chats/$chatId/messages/$messageId',
      body: {'body': body},
    );

    return ChatMessage.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  /// DELETE /api/me/chats/{id}/messages/{messageId}
  /// Hapus pesan milik sendiri (soft delete).
  static Future<ChatMessage> deleteMessage(int chatId, int messageId) async {
    final json = await _send(
      'DELETE',
      '/me/chats/$chatId/messages/$messageId',
    );

    return ChatMessage.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  /// PATCH /api/me/chats/{id}/read
  /// Tandai seluruh pesan dalam chat sudah dibaca.
  static Future<void> markChatRead(int chatId) async {
    await _send(
      'PATCH',
      '/me/chats/$chatId/read',
    );
  }

   // ================================================================
  //  BAGIAN 4 — [Materi 12] Pelacak lari
  // ================================================================

  /// POST /api/me/runs — simpan satu lari (ringkasan + semua titik GPS).
  /// clientId yang sama boleh dikirim ulang: server tidak membuat data dobel.
  static Future<RunSummary> saveRun(NewRun run) async {
    final json = await _send('POST', '/me/runs', body: run.toJson());
    return RunSummary.fromJson(json['data'] as Map<String, dynamic>);
  }

  /// GET /api/me/runs — riwayat lari saya + total.
  ///   beforeId → halaman berikutnya (lari yang lebih lama)
  static Future<RunHistoryPage> getRuns({int? beforeId, int limit = 20}) async {
    final query = '?limit=$limit${beforeId != null ? '&before_id=$beforeId' : ''}';
    final json = await _send('GET', '/me/runs$query');
    return RunHistoryPage(
      items: (json['data'] as List)
          .map((item) => RunSummary.fromJson(item as Map<String, dynamic>))
          .toList(),
      hasMore: json['has_more'] as bool? ?? false,
      totals: RunTotals.fromJson(json['summary'] as Map<String, dynamic>?),
    );
  }

  /// GET /api/me/runs/{id} — detail + jalur lengkap.
  static Future<RunDetail> getRun(int runId) async {
    final json = await _send('GET', '/me/runs/$runId');
    return RunDetail.fromJson(json['data'] as Map<String, dynamic>);
  }

  /// DELETE /api/me/runs/{id}
  static Future<void> deleteRun(int runId) async {
    await _send('DELETE', '/me/runs/$runId');
  }

  // ================================================================
  //  BAGIAN 5 — STATUS WA (TEKS & FOTO)
  // ================================================================

  /// GET /api/me/statuses
  static Future<StatusFeed> getStatuses() async {
    final json = await _send('GET', '/me/statuses');
    return StatusFeed.fromJson(json['data'] as Map<String, dynamic>);
  }

  /// POST /api/me/statuses (status teks)
  static Future<StatusItem> createTextStatus({
    required String text,
    required String backgroundColor,
  }) async {
    final json = await _send(
      'POST',
      '/me/statuses',
      body: {
        'text': text,
        'background_color': backgroundColor,
      },
    );
    return StatusItem.fromJson(json['data'] as Map<String, dynamic>);
  }

  /// POST /api/me/statuses (status foto + caption opsional)
  static Future<StatusItem> createImageStatus({
    required File imageFile,
    String caption = '',
  }) async {
    final json = await _postMultipart(
      '/me/statuses',
      fieldName: 'image',
      file: imageFile,
      fields: {'text': caption},
    );
    return StatusItem.fromJson(json['data'] as Map<String, dynamic>);
  }

  /// POST /api/me/statuses/{id}/view
  static Future<void> markStatusViewed(int statusId) async {
    await _send('POST', '/me/statuses/$statusId/view');
  }

  /// GET /api/me/statuses/{id}/views
  static Future<List<StatusViewer>> getStatusViews(int statusId) async {
    final json = await _send('GET', '/me/statuses/$statusId/views');
    return (json['data'] as List)
        .map((e) => StatusViewer.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// DELETE /api/me/statuses/{id}
  static Future<void> deleteStatus(int statusId) async {
    await _send('DELETE', '/me/statuses/$statusId');
  }
}
