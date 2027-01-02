import 'package:flutter/material.dart';
import 'package:flutter_firebase/api/api_config.dart';
import 'package:flutter_firebase/models/chat.dart';
import 'package:flutter_firebase/utils/chat_format.dart';
 
/// [Materi 10] Widget kecil yang dipakai beberapa halaman chat.
 
/// Warna khas WhatsApp
class ChatColors {
  ChatColors._();
  static const primary = Color(0xFF075E54); // hijau tua (AppBar)
  static const accent = Color(0xFF25D366); // hijau terang (badge, tombol)
  static const background = Color(0xFFECE5DD); // latar ruang chat
  static const myBubble = Color(0xFFDCF8C6); // gelembung pesan kita
  static const readTick = Color(0xFF34B7F1); // centang biru
} 
 
/// Avatar bulat berisi foto profil (jika ada) atau huruf pertama nama.
class ChatAvatar extends StatelessWidget {
  final String name;
  final int seed;
  final double radius;
  final String? photoUrl;

  const ChatAvatar({
    super.key,
    required this.name,
    required this.seed,
    this.radius = 24,
    this.photoUrl,
  });

  static const _colors = [
    Colors.teal, Colors.indigo, Colors.orange, Colors.purple,
    Colors.blueGrey, Colors.pink, Colors.green, Colors.brown,
  ];

  String? get _resolvedUrl {
    if (photoUrl == null || photoUrl!.isEmpty) return null;
    if (photoUrl!.startsWith('http://') || photoUrl!.startsWith('https://')) {
      return photoUrl;
    }
    final base = Uri.parse(ApiConfig.baseUrl);
    return '${base.scheme}://${base.authority}$photoUrl';
  }

  @override
  Widget build(BuildContext context) {
    final letter = CircleAvatar(
      radius: radius,
      backgroundColor: _colors[seed % _colors.length],
      child: Text(
        name.isEmpty ? '?' : name[0].toUpperCase(),
        style: TextStyle(color: Colors.white, fontSize: radius * 0.8),
      ),
    );
    final url = _resolvedUrl;
    if (url == null) return letter;
    return ClipOval(
      child: SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => letter,
        ),
      ),
    );
  }
}
 
/// Ikon centang sesuai status pesan.
class StatusTick extends StatelessWidget {
  final MessageStatus status;
  final double size;
 
  const StatusTick({super.key, required this.status, this.size = 16});
 
  @override
  Widget build(BuildContext context) {
    return switch (status) {
      MessageStatus.sending => Icon(Icons.access_time, size: size - 2, color: Colors.grey),
      MessageStatus.failed => Icon(Icons.error_outline, size: size, color: Colors.red),
      MessageStatus.sent => Icon(Icons.done, size: size, color: Colors.grey),
      MessageStatus.delivered => Icon(Icons.done_all, size: size, color: Colors.grey),
      MessageStatus.read => Icon(Icons.done_all, size: size, color: ChatColors.readTick),
    };
  }
}
 
/// Gelembung satu pesan. Pesan kita di kanan (hijau), pesan lawan di kiri (putih).
class MessageBubble extends StatelessWidget {
  final ChatMessage message;
  final MessageStatus? status; // hanya untuk pesan kita
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onRetry; // diisi jika status gagal
  final VoidCallback? onLongPress; // untuk aksi pesan (misal pilih / edit)
  final void Function(StatusReplyPreview reply)? onTapStatusReply;

  const MessageBubble({
    super.key,
    required this.message,
    this.status,
    this.selected = false,
    this.onTap,
    this.onRetry,
    this.onLongPress,
    this.onTapStatusReply,
  });
 
  @override
  Widget build(BuildContext context) {
    final mine = message.isMine;
    final statusReply =
        message.isDeleted ? null : StatusReplyPreview.tryParse(message.body);
    final forwardedText =
        message.isDeleted ? null : ForwardedMessage.tryParse(message.body);
    final displayBody =
        statusReply?.replyText ?? forwardedText ?? message.body;

    final bubble = Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
      margin: EdgeInsets.only(
        top: 2,
        bottom: 2,
        left: mine ? 48 : 8,
        right: mine ? 8 : 48,
      ),
      padding: const EdgeInsets.fromLTRB(10, 6, 8, 4),
      decoration: BoxDecoration(
        color: mine ? ChatColors.myBubble : Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(10),
          topRight: const Radius.circular(10),
          bottomLeft: Radius.circular(mine ? 10 : 0),
          bottomRight: Radius.circular(mine ? 0 : 10),
        ),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 1, offset: Offset(0, 1))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (forwardedText != null)
            const Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: EdgeInsets.only(bottom: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.shortcut, size: 13, color: Colors.black54),
                    SizedBox(width: 4),
                    Text(
                      'Diteruskan',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontStyle: FontStyle.italic,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (statusReply != null)
            GestureDetector(
              onTap: onTapStatusReply == null
                  ? null
                  : () => onTapStatusReply!(statusReply),
              child: _StatusReplyCard(reply: statusReply),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: message.isDeleted
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.block, size: 15, color: Colors.black45),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          mine
                              ? 'Anda telah menghapus pesan ini'
                              : 'Pesan telah dihapus',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontStyle: FontStyle.italic,
                            color: Colors.black54,
                          ),
                        ),
                      ),
                    ],
                  )
                : Text(displayBody, style: const TextStyle(fontSize: 15.5)),
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!message.isDeleted && message.isEdited) ...[
                const Text(
                  'Diedit',
                  style: TextStyle(
                    fontSize: 11,
                    fontStyle: FontStyle.italic,
                    color: Colors.black54,
                  ),
                ),
                const SizedBox(width: 4),
              ],
              Text(formatJam(message.createdAt),
                  style: const TextStyle(fontSize: 11, color: Colors.black54)),
              if (mine && status != null) ...[
                const SizedBox(width: 3),
                StatusTick(status: status!),
              ],
            ],
          ),
          if (status == MessageStatus.failed)
            const Text('Gagal terkirim. Ketuk untuk kirim ulang.',
                style: TextStyle(fontSize: 11, color: Colors.red)),
        ],
      ),
    );
 
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: onTap ?? (status == MessageStatus.failed ? onRetry : null),
      onLongPress: onLongPress,
      child: Container(
        width: double.infinity,
        color: selected
            ? ChatColors.primary.withValues(alpha: 0.16)
            : Colors.transparent,
        child: Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: bubble,
        ),
      ),
    );
  }
}
 
/// Kartu preview status di dalam gelembung chat (ala WhatsApp).
class _StatusReplyCard extends StatelessWidget {
  final StatusReplyPreview reply;
  const _StatusReplyCard({required this.reply});

  Color _parseColor(String? hex) {
    if (hex != null) {
      final clean = hex.replaceFirst('#', '');
      if (clean.length == 6) {
        final v = int.tryParse('FF$clean', radix: 16);
        if (v != null) return Color(v);
      }
    }
    return ChatColors.primary;
  }

  @override
  Widget build(BuildContext context) {
    final accent = reply.isImage ? ChatColors.primary : _parseColor(reply.backgroundColor);
    final subtitle = reply.isImage
        ? (reply.preview.isEmpty ? '📷 Foto' : '📷 ${reply.preview}')
        : reply.preview;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: accent, width: 4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Status',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: accent,
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (reply.isImage && reply.resolvedImageUrl != null)
            ClipRRect(
              borderRadius: const BorderRadius.only(
                topRight: Radius.circular(8),
                bottomRight: Radius.circular(8),
              ),
              child: Image.network(
                reply.resolvedImageUrl!,
                width: 48,
                height: 48,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  width: 48,
                  height: 48,
                  color: Colors.black12,
                  child: const Icon(Icons.image, size: 20, color: Colors.black45),
                ),
              ),
            )
          else if (!reply.isImage)
            Container(
              width: 36,
              height: 36,
              margin: const EdgeInsets.only(right: 6),
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(6),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.format_quote,
                size: 18,
                color: Colors.white,
              ),
            ),
        ],
      ),
    );
  }
}

/// Label tanggal di tengah ("Hari ini", "Kemarin", ...).
class DateChip extends StatelessWidget {
  final DateTime date;
 
  const DateChip({super.key, required this.date});
 
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFE1F2FB),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(formatLabelTanggal(date),
            style: const TextStyle(fontSize: 12, color: Colors.black87)),
      ),
    );
  }
}

