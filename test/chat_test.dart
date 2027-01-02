// [Materi 10] Unit test model & format waktu chat.
// Jalankan: flutter test test/chat_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_firebase/models/chat.dart';
import 'package:flutter_firebase/utils/chat_format.dart';
 
void main() {
  group('ChatMessage', () {
    final json = {
      'id': 12,
      'conversation_id': 3,
      'sender_id': 6,
      'sender_name': 'Ani',
      'body': 'Halo 👋',
      'client_id': 'abc-1',
      'created_at': '2026-12-21T14:05:00',
      'is_mine': true,
    };
 
    test('fromJson membaca semua field', () {
      final m = ChatMessage.fromJson(json);
      expect(m.id, 12);
      expect(m.body, 'Halo 👋');
      expect(m.isMine, isTrue);
      expect(m.createdAt, DateTime(2026, 12, 21, 14, 5));
      expect(m.editedAt, isNull);
      expect(m.isEdited, isFalse);
    });

    test('fromJson & copyWith mendukung edit pesan', () {
      final editedJson = {
        ...json,
        'body': 'Halo semua 👋',
        'edited_at': '2026-12-21T14:10:00',
      };
      final edited = ChatMessage.fromJson(editedJson);
      expect(edited.body, 'Halo semua 👋');
      expect(edited.editedAt, DateTime(2026, 12, 21, 14, 10));
      expect(edited.isEdited, isTrue);

      final updated = ChatMessage.fromJson(json).copyWith(
        body: 'Diubah',
        editedAt: DateTime(2026, 12, 21, 14, 15),
      );
      expect(updated.body, 'Diubah');
      expect(updated.isEdited, isTrue);
    });

    test('fromJson & copyWith mendukung soft delete pesan', () {
      final deletedJson = {
        ...json,
        'body': '',
        'deleted_at': '2026-12-21T14:20:00',
      };
      final deleted = ChatMessage.fromJson(deletedJson);
      expect(deleted.body, '');
      expect(deleted.deletedAt, DateTime(2026, 12, 21, 14, 20));
      expect(deleted.isDeleted, isTrue);

      final localDeleted = ChatMessage.fromJson(json).copyWith(
        body: '',
        deletedAt: DateTime(2026, 12, 21, 14, 25),
      );
      expect(localDeleted.isDeleted, isTrue);
    });
 
    test('status centang dihitung dari progres lawan', () {
      final m = ChatMessage.fromJson(json);
      expect(m.statusWith(deliveredUpTo: 0, readUpTo: 0), MessageStatus.sent);
      expect(m.statusWith(deliveredUpTo: 12, readUpTo: 0), MessageStatus.delivered);
      expect(m.statusWith(deliveredUpTo: 20, readUpTo: 15), MessageStatus.read);
    });
 
    test('pesan pending & gagal', () {
      final p = ChatMessage.pending(conversationId: 3, body: 'x', clientId: 'c1');
      expect(p.id, isNull);
      expect(p.statusWith(deliveredUpTo: 99, readUpTo: 99), MessageStatus.sending);
      final failed = p.copyWith(localStatus: MessageStatus.failed);
      expect(failed.statusWith(deliveredUpTo: 0, readUpTo: 0), MessageStatus.failed);
      expect(failed.clientId, 'c1');
    });

    test('StatusReplyPreview encode & tryParse', () {
      final encoded = StatusReplyPreview.encode(
        statusId: 9,
        userId: 2,
        type: 'image',
        preview: 'Kopi pagi',
        imagePath: '/static/uploads/statuses/abc.jpg',
        replyText: 'Mantap!',
      );
      final parsed = StatusReplyPreview.tryParse(encoded);
      expect(parsed, isNotNull);
      expect(parsed!.statusId, 9);
      expect(parsed.userId, 2);
      expect(parsed.isImage, isTrue);
      expect(parsed.preview, 'Kopi pagi');
      expect(parsed.replyText, 'Mantap!');
      expect(
        parsed.resolvedImageUrl,
        endsWith('/static/uploads/statuses/abc.jpg'),
      );
      expect(StatusReplyPreview.tryParse('Pesan biasa'), isNull);
    });

    test('ForwardedMessage encode & tryParse', () {
      final encoded = ForwardedMessage.encode('Halo teman');
      expect(ForwardedMessage.tryParse(encoded), 'Halo teman');
      expect(ForwardedMessage.encode(encoded), encoded);
      expect(ForwardedMessage.tryParse('Biasa'), isNull);
    });
  });
 
  test('Conversation.fromJson + status pesan terakhir', () {
    final c = Conversation.fromJson({
      'id': 3,
      'type': 'private',
      'title': 'Sari Dewi',
      'peer': {'id': 2, 'name': 'Sari Dewi', 'email': 'sari@kampus.ac.id', 'role': 'mahasiswa'},
      'last_message': {
        'id': 40,
        'conversation_id': 3,
        'sender_id': 1,
        'body': 'Oke',
        'client_id': null,
        'created_at': '2026-12-21T09:00:00',
        'is_mine': true,
      },
      'unread_count': 2,
      'delivered_up_to': 40,
      'read_up_to': 39,
    });
    expect(c.peer!.displayName, 'Sari Dewi');
    expect(c.unreadCount, 2);
    expect(c.lastMessageStatus, MessageStatus.delivered);
  });
 
  group('format waktu', () {
    final now = DateTime(2026, 12, 21, 15, 0);
 
    test('daftar chat', () {
      expect(formatWaktuDaftar(DateTime(2026, 12, 21, 9, 5), now: now), '09:05');
      expect(formatWaktuDaftar(DateTime(2026, 12, 20, 23, 0), now: now), 'Kemarin');
      expect(formatWaktuDaftar(DateTime(2026, 12, 1, 8, 0), now: now), '01/12/26');
    });
 
    test('label tanggal', () {
      expect(formatLabelTanggal(DateTime(2026, 12, 21), now: now), 'Hari ini');
      expect(formatLabelTanggal(DateTime(2026, 12, 20), now: now), 'Kemarin');
      expect(formatLabelTanggal(DateTime(2026, 8, 17), now: now), '17 Agustus 2026');
    });
  });
}

