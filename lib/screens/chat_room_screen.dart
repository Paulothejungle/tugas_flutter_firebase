import 'dart:async';
import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_firebase/api/api_service.dart';
import 'package:flutter_firebase/models/chat.dart';
import 'package:flutter_firebase/notification_service.dart';
import 'package:flutter_firebase/screens/status_screen.dart';
import 'package:flutter_firebase/utils/chat_format.dart';
import 'package:flutter_firebase/widgets/chat_widgets.dart';
 
/// [Materi 10] Ruang chat (seperti layar percakapan WhatsApp).
///
/// Pesan baru didapat dengan DUA cara:
///   1. PUSH    — FCM "mencolek" aplikasi (type: chat / chat_read) → ambil pesan baru
///   2. POLLING — setiap 5 detik cek GET .../messages?after_id=... (cadangan)
class ChatRoomScreen extends StatefulWidget {
  final int chatId;
  final String title;
  final int avatarSeed;
  final String? avatarPhotoUrl;

  const ChatRoomScreen({
    super.key,
    required this.chatId,
    required this.title,
    this.avatarSeed = 0,
    this.avatarPhotoUrl,
  });
 
  /// Chat yang sedang dibuka di layar. NotificationService memakai ini
  /// agar TIDAK memunculkan notifikasi untuk chat yang sedang dilihat.
  static int? activeChatId;
 
  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}
 
class _ChatRoomScreenState extends State<ChatRoomScreen> with WidgetsBindingObserver {
  static const _pollInterval = Duration(seconds: 5);
 
  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  final _scroll = ScrollController();
  final _random = Random();

  /// Urut dari yang LAMA ke yang BARU
  final List<ChatMessage> _messages = [];
  final Set<int> _selectedIds = {};
  ChatMessage? _editingMessage;
  bool _savingEdit = false;

  bool get _isSelecting => _selectedIds.isNotEmpty;
  List<ChatMessage> get _selectedMessages => _messages
      .where((m) => m.id != null && _selectedIds.contains(m.id))
      .toList();
  int _deliveredUpTo = 0;
  int _readUpTo = 0;
  bool _hasMore = false;
 
  bool _loading = true;
  String? _error;
  bool _fetching = false;
  bool _loadingOlder = false;
 
  Timer? _pollTimer;
  StreamSubscription? _pushSub;
 
  @override
  void initState() {
    super.initState();
    ChatRoomScreen.activeChatId = widget.chatId;
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_onScroll);
    _pushSub = NotificationService.onForegroundMessage.listen((message) {
      final data = message.data;
      if (data['chat_id'] == '${widget.chatId}') _fetchNew();
    });
    _loadInitial();
  }
 
  @override
  void dispose() {
    if (ChatRoomScreen.activeChatId == widget.chatId) ChatRoomScreen.activeChatId = null;
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    _pushSub?.cancel();
    _input.dispose();
    _inputFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }
 
  /// Hentikan polling saat aplikasi ke background (hemat baterai & kuota),
  /// lanjutkan lagi saat aplikasi dibuka kembali.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ChatRoomScreen.activeChatId = widget.chatId;
      _fetchNew();
      _startPolling();
    } else if (state == AppLifecycleState.paused) {
      ChatRoomScreen.activeChatId = null; // di background → notifikasi boleh muncul
      _pollTimer?.cancel();
    }
  }
 
  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(_pollInterval, (_) => _fetchNew());
  }
 
  // ------------------------------------------------------------ DATA
 
  /// Pertama kali dibuka: ambil 30 pesan terbaru.
  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _waitForLogin();
      final page = await ApiService.getMessages(widget.chatId);
      if (!mounted) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(page.messages);
        _deliveredUpTo = page.deliveredUpTo;
        _readUpTo = page.readUpTo;
        _hasMore = page.hasMore;
        _loading = false;
      });
      _markRead();
      _startPolling();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }
 
  /// Dibuka dari notifikasi saat aplikasi MATI → sesi login mungkin belum siap.
  Future<void> _waitForLogin() async {
    if (FirebaseAuth.instance.currentUser != null) return;
    await FirebaseAuth.instance
        .authStateChanges()
        .firstWhere((user) => user != null)
        .timeout(const Duration(seconds: 5), onTimeout: () => null);
  }
 
  /// ID pesan terakhir yang sudah ada di server (pesan "sedang dikirim" belum punya id).
  int get _lastServerId {
    for (final m in _messages.reversed) {
      if (m.id != null) return m.id!;
    }
    return 0;
  }
 
  /// Ambil pesan BARU saja (setelah id terakhir) + perbarui status centang.
  Future<void> _fetchNew() async {
    if (_fetching || _loading || !mounted) return;
    _fetching = true;
    try {
      final page = await ApiService.getMessages(widget.chatId, afterId: _lastServerId);
      if (!mounted) return;
      var adaPesanMasuk = false;
      setState(() {
        for (final m in page.messages) {
          if (_mergeFromServer(m) && !m.isMine) adaPesanMasuk = true;
        }
        _deliveredUpTo = page.deliveredUpTo;
        _readUpTo = page.readUpTo;
      });
      if (adaPesanMasuk) _markRead();
    } on ApiException catch (e) {
      debugPrint('[CHAT] Gagal mengambil pesan baru: $e');
    } finally {
      _fetching = false;
    }
  }
 
  /// Masukkan pesan dari server ke daftar. Jika pesan itu adalah pesan kita
  /// yang masih "sedang dikirim" (client_id sama), GANTI — jangan dobel.
  /// Mengembalikan true jika pesan benar-benar baru.
  bool _mergeFromServer(ChatMessage m) {
    if (_messages.any((x) => x.id == m.id)) return false;
    final i = _messages.indexWhere((x) => x.id == null && x.clientId != null && x.clientId == m.clientId);
    if (i >= 0) {
      _messages[i] = m;
      return false;
    }
    _messages.add(m);
    return true;
  }
 
  /// Scroll ke atas → muat pesan yang lebih lama.
  void _onScroll() {
    // ListView dibalik (reverse), jadi "atas" = maxScrollExtent
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 200) _loadOlder();
  }
 
  Future<void> _loadOlder() async {
    if (!_hasMore || _loadingOlder || _messages.isEmpty || _messages.first.id == null) return;
    setState(() => _loadingOlder = true);
    try {
      final page = await ApiService.getMessages(widget.chatId, beforeId: _messages.first.id);
      if (!mounted) return;
      setState(() {
        _messages.insertAll(0, page.messages);
        _hasMore = page.hasMore;
      });
    } on ApiException catch (e) {
      debugPrint('[CHAT] Gagal memuat pesan lama: $e');
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }
 
  Future<void> _markRead() async {
    try {
      await ApiService.markChatRead(widget.chatId);
    } on ApiException catch (e) {
      debugPrint('[CHAT] Gagal menandai dibaca: $e');
    }
  }
 
  // ------------------------------------------------------------ KIRIM
 
  String _newClientId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(1 << 32)}';
 
  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;

    if (_editingMessage != null) {
      await _saveEdit(text);
      return;
    }

    _input.clear();

    // 1. Tampilkan dulu (status 🕓) — tidak perlu menunggu server
    final pending = ChatMessage.pending(
      conversationId: widget.chatId,
      body: text,
      clientId: _newClientId(),
    );
    setState(() => _messages.add(pending));
    _scrollToBottom();
    await _deliver(pending);
  }

  void _startEdit(ChatMessage message) {
    final cleanText = StatusReplyPreview.tryParse(message.body)?.replyText ??
        ForwardedMessage.tryParse(message.body) ??
        message.body;
    setState(() {
      _selectedIds.clear();
      _editingMessage = message;
      _input.text = cleanText;
      _input.selection = TextSelection.collapsed(offset: cleanText.length);
    });
    _inputFocus.requestFocus();
  }

  void _cancelEdit() {
    setState(() {
      _editingMessage = null;
      _input.clear();
    });
  }

  Future<void> _saveEdit(String newBody) async {
    final editing = _editingMessage;
    if (editing == null || editing.id == null || _savingEdit) return;

    if (newBody == editing.body.trim()) {
      _cancelEdit();
      return;
    }

    setState(() => _savingEdit = true);
    try {
      final updated = await ApiService.editMessage(
        widget.chatId,
        editing.id!,
        newBody,
      );
      if (!mounted) return;
      setState(() {
        final i = _messages.indexWhere((m) => m.id == updated.id);
        if (i >= 0) _messages[i] = updated;
        _editingMessage = null;
        _input.clear();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengedit pesan: ${e.message}')),
      );
    } finally {
      if (mounted) setState(() => _savingEdit = false);
    }
  }

  Future<void> _openStatusFromReply(StatusReplyPreview reply) async {
    if (reply.statusId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Status tidak tersedia')),
      );
      return;
    }

    try {
      final feed = await ApiService.getStatuses();
      if (!mounted) return;

      for (final s in feed.myStatuses) {
        if (s.id == reply.statusId) {
          final currentUser = FirebaseAuth.instance.currentUser;
          final myName = (currentUser?.displayName?.trim().isNotEmpty ?? false)
              ? currentUser!.displayName!
              : (currentUser?.email ?? 'Saya');
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => StatusViewerScreen(
                title: 'Status saya',
                avatarName: myName,
                avatarSeed: 0,
                photoUrl: currentUser?.photoURL,
                items: [s],
              ),
            ),
          );
          return;
        }
      }

      for (final group in feed.otherStatuses) {
        for (final s in group.items) {
          if (s.id == reply.statusId) {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => StatusViewerScreen(
                  title: group.user.displayName,
                  avatarSeed: group.user.id,
                  photoUrl: group.user.resolvedPhotoUrl,
                  items: [s],
                ),
              ),
            );
            return;
          }
        }
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Status sudah dihapus atau kadaluarsa (lebih dari 24 jam)'),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membuka status: ${e.message}')),
      );
    }
  }

  void _toggleSelection(ChatMessage message) {
    if (message.id == null || message.isDeleted) return;
    setState(() {
      if (!_selectedIds.remove(message.id)) {
        _selectedIds.add(message.id!);
      }
    });
  }

  void _clearSelection() {
    setState(() => _selectedIds.clear());
  }

  String _cleanTextForCopyOrForward(ChatMessage m) {
    return StatusReplyPreview.tryParse(m.body)?.replyText ??
        ForwardedMessage.tryParse(m.body) ??
        m.body;
  }

  void _copySelected() {
    final items = _selectedMessages;
    if (items.isEmpty) return;
    final text = items.map(_cleanTextForCopyOrForward).join('\n');
    Clipboard.setData(ClipboardData(text: text));
    _clearSelection();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          items.length == 1
              ? 'Pesan disalin'
              : '${items.length} pesan disalin',
        ),
      ),
    );
  }

  Future<void> _deleteSelected() async {
    final targets = _selectedMessages
        .where((m) => m.isMine && m.id != null && !m.isDeleted)
        .toList();
    if (targets.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          targets.length == 1
              ? 'Hapus pesan?'
              : 'Hapus ${targets.length} pesan?',
        ),
        content: const Text('Pesan yang dipilih akan dihapus.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    if (_editingMessage != null &&
        targets.any((t) => t.id == _editingMessage!.id)) {
      _cancelEdit();
    }

    try {
      final results = await Future.wait(
        targets.map((m) => ApiService.deleteMessage(widget.chatId, m.id!)),
      );
      if (!mounted) return;
      final byId = {for (final r in results) r.id: r};
      setState(() {
        for (var i = 0; i < _messages.length; i++) {
          final updated = byId[_messages[i].id];
          if (updated != null) _messages[i] = updated;
        }
        _selectedIds.clear();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menghapus pesan: ${e.message}')),
      );
    }
  }

  Future<void> _forwardSelected() async {
    final items = _selectedMessages;
    if (items.isEmpty) return;

    final target = await showModalBottomSheet<ChatUser>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _ForwardContactSheet(),
    );
    if (target == null || !mounted) return;

    try {
      final chat = await ApiService.openChat(target.id);
      for (final m in items) {
        final clean = _cleanTextForCopyOrForward(m);
        if (clean.trim().isEmpty) continue;
        await ApiService.sendMessage(
          chat.id,
          ForwardedMessage.encode(clean),
          _newClientId(),
        );
      }
      if (!mounted) return;
      _clearSelection();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            items.length == 1
                ? 'Pesan diteruskan ke ${target.displayName}'
                : '${items.length} pesan diteruskan ke ${target.displayName}',
          ),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal meneruskan pesan: ${e.message}')),
      );
    }
  }

  void _onLongPressMessage(ChatMessage message) {
    if (message.isDeleted) return;
    if (message.id == null) {
      if (message.isMine && message.localStatus == MessageStatus.failed) {
        _confirmDelete(message);
      }
      return;
    }
    _toggleSelection(message);
  }

  Future<void> _confirmDelete(ChatMessage message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus pesan?'),
        content: const Text('Pesan ini akan dihapus secara permanen.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    if (message.id == null) {
      setState(() => _messages.remove(message));
      return;
    }

    if (_editingMessage?.id == message.id) {
      _cancelEdit();
    }

    try {
      final deleted = await ApiService.deleteMessage(widget.chatId, message.id!);
      if (!mounted) return;
      setState(() {
        final i = _messages.indexWhere((m) => m.id == deleted.id);
        if (i >= 0) _messages[i] = deleted;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menghapus pesan: ${e.message}')),
      );
    }
  }
 
  /// 2. Kirim ke server. Berhasil → ganti dengan versi server. Gagal → status ⚠️.
  Future<void> _deliver(ChatMessage pending) async {
    try {
      final saved = await ApiService.sendMessage(widget.chatId, pending.body, pending.clientId!);
      if (!mounted) return;
      setState(() {
        final i = _messages.indexWhere((m) => m.clientId == pending.clientId && m.id == null);
        if (i >= 0) {
          _messages[i] = saved;
        } else {
          _mergeFromServer(saved); // sudah keburu masuk lewat polling
        }
      });
    } on ApiException catch (e) {
      debugPrint('[CHAT] Gagal mengirim: $e');
      if (!mounted) return;
      setState(() {
        final i = _messages.indexWhere((m) => m.clientId == pending.clientId && m.id == null);
        if (i >= 0) _messages[i] = pending.copyWith(localStatus: MessageStatus.failed);
      });
    }
  }
 
  /// Kirim ulang pesan gagal dengan client_id YANG SAMA → server tidak membuat dobel.
  void _retry(ChatMessage failed) {
    final again = failed.copyWith(localStatus: MessageStatus.sending);
    setState(() {
      final i = _messages.indexOf(failed);
      if (i >= 0) _messages[i] = again;
    });
    _deliver(again);
  }
 
  void _scrollToBottom() {
    if (_scroll.hasClients) {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }
 
  // ------------------------------------------------------------ TAMPILAN
 
  @override
  Widget build(BuildContext context) {
    final selected = _selectedMessages;
    final canEditSingle = selected.length == 1 && selected.first.isMine;
    final canDeleteSelected =
        selected.isNotEmpty && selected.every((m) => m.isMine);

    return Scaffold(
      backgroundColor: ChatColors.background,
      appBar: _isSelecting
          ? AppBar(
              backgroundColor: ChatColors.primary,
              foregroundColor: Colors.white,
              leading: IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Batal pilih',
                onPressed: _clearSelection,
              ),
              title: Text('${selected.length} dipilih'),
              actions: [
                if (canEditSingle)
                  IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: 'Edit pesan',
                    onPressed: () => _startEdit(selected.first),
                  ),
                IconButton(
                  icon: const Icon(Icons.copy),
                  tooltip: 'Salin',
                  onPressed: _copySelected,
                ),
                IconButton(
                  icon: const Icon(Icons.shortcut),
                  tooltip: 'Teruskan',
                  onPressed: _forwardSelected,
                ),
                if (canDeleteSelected)
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Hapus',
                    onPressed: _deleteSelected,
                  ),
              ],
            )
          : AppBar(
              backgroundColor: ChatColors.primary,
              foregroundColor: Colors.white,
              titleSpacing: 0,
              title: Row(
                children: [
                  ChatAvatar(
                    name: widget.title,
                    seed: widget.avatarSeed,
                    radius: 18,
                    photoUrl: widget.avatarPhotoUrl,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(widget.title, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
            ),
      body: Column(
        children: [
          Expanded(child: _buildMessages()),
          _buildInput(),
        ],
      ),
    );
  }
 
  Widget _buildMessages() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _loadInitial, child: const Text('Coba lagi')),
            ],
          ),
        ),
      );
    }
    if (_messages.isEmpty) {
      return const Center(
        child: Text('Belum ada pesan.\nSapa duluan! 👋', textAlign: TextAlign.center),
      );
    }
 
    // Susun baris: pemisah tanggal + gelembung, lalu dibalik
    // (ListView reverse: true → pesan terbaru menempel di bawah, seperti WhatsApp)
    final rows = <Widget>[];
    for (var i = 0; i < _messages.length; i++) {
      final m = _messages[i];
      if (i == 0 || !hariSama(_messages[i - 1].createdAt, m.createdAt)) {
        rows.add(DateChip(date: m.createdAt));
      }
      final isSelected = m.id != null && _selectedIds.contains(m.id);
      rows.add(MessageBubble(
        message: m,
        status: m.isMine ? m.statusWith(deliveredUpTo: _deliveredUpTo, readUpTo: _readUpTo) : null,
        selected: isSelected,
        onTap: _isSelecting ? () => _toggleSelection(m) : null,
        onRetry: () => _retry(m),
        onLongPress: () => _onLongPressMessage(m),
        onTapStatusReply: _isSelecting ? null : _openStatusFromReply,
      ));
    }
    if (_loadingOlder) {
      rows.insert(0, const Padding(
        padding: EdgeInsets.all(8),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      ));
    }
    final reversed = rows.reversed.toList();
 
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: reversed.length,
      itemBuilder: (_, i) => reversed[i],
    );
  }
 
  Widget _buildInput() {
    final editing = _editingMessage;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (editing != null)
            Container(
              margin: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: const Border(
                  left: BorderSide(color: ChatColors.primary, width: 4),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Mengedit pesan',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: ChatColors.primary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          editing.body,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    tooltip: 'Batal edit',
                    onPressed: _savingEdit ? null : _cancelEdit,
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      controller: _input,
                      focusNode: _inputFocus,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: 2000,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: editing != null ? 'Edit pesan' : 'Ketik pesan',
                        border: InputBorder.none,
                        counterText: '',
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                FloatingActionButton.small(
                  heroTag: 'send',
                  backgroundColor: ChatColors.primary,
                  foregroundColor: Colors.white,
                  onPressed: _savingEdit ? null : _send,
                  child: _savingEdit
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Icon(editing != null ? Icons.check : Icons.send),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet untuk memilih kontak tujuan saat meneruskan pesan.
class _ForwardContactSheet extends StatefulWidget {
  const _ForwardContactSheet();

  @override
  State<_ForwardContactSheet> createState() => _ForwardContactSheetState();
}

class _ForwardContactSheetState extends State<_ForwardContactSheet> {
  final _search = TextEditingController();
  List<ChatUser> _contacts = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load([String query = '']) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ApiService.getContacts(search: query);
      if (!mounted) return;
      setState(() {
        _contacts = list;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.7,
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Text(
              'Teruskan ke...',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: TextField(
              controller: _search,
              onChanged: _load,
              decoration: InputDecoration(
                hintText: 'Cari nama / email / NIM...',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Text(_error!))
                    : _contacts.isEmpty
                        ? const Center(child: Text('Kontak tidak ditemukan'))
                        : ListView.builder(
                            itemCount: _contacts.length,
                            itemBuilder: (_, i) {
                              final u = _contacts[i];
                              return ListTile(
                                leading: ChatAvatar(
                                  name: u.displayName,
                                  seed: u.id,
                                  photoUrl: u.resolvedPhotoUrl,
                                ),
                                title: Text(u.displayName),
                                subtitle: Text(u.email),
                                onTap: () => Navigator.pop(context, u),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}
