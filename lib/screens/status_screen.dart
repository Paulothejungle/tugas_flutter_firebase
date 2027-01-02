import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_firebase/api/api_service.dart';
import 'package:flutter_firebase/models/chat.dart';
import 'package:flutter_firebase/models/status.dart';
import 'package:flutter_firebase/utils/chat_format.dart';
import 'package:flutter_firebase/widgets/chat_widgets.dart';
import 'package:image_picker/image_picker.dart';

class StatusScreen extends StatefulWidget {
  const StatusScreen({super.key});

  @override
  State<StatusScreen> createState() => _StatusScreenState();
}

class _StatusScreenState extends State<StatusScreen> {
  final _picker = ImagePicker();
  StatusFeed? _feed;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final feed = await ApiService.getStatuses();
      if (!mounted) return;
      setState(() {
        _feed = feed;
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

  Future<void> _openCreateText() async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CreateTextStatusScreen()),
    );
    if (created == true && mounted) _load();
  }

  Future<void> _pickImage(ImageSource source) async {
    final picked = await _picker.pickImage(
      source: source,
      imageQuality: 85,
      maxWidth: 1600,
    );
    if (picked == null || !mounted) return;

    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CreateImageStatusScreen(imageFile: File(picked.path)),
      ),
    );
    if (created == true && mounted) _load();
  }

  void _showImageSourceSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Pilih dari Galeri'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Ambil Foto Kamera'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.camera);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openViewer({
    required String title,
    String? avatarName,
    required int avatarSeed,
    String? photoUrl,
    required List<StatusItem> items,
  }) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => StatusViewerScreen(
          title: title,
          avatarName: avatarName,
          avatarSeed: avatarSeed,
          photoUrl: photoUrl,
          items: items,
        ),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: ChatColors.primary,
        foregroundColor: Colors.white,
        title: const Text('Status'),
      ),
      body: RefreshIndicator(onRefresh: _load, child: _buildBody()),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton.small(
            heroTag: 'status_text',
            backgroundColor: Colors.grey.shade200,
            foregroundColor: Colors.black87,
            tooltip: 'Buat status teks',
            onPressed: _openCreateText,
            child: const Icon(Icons.edit),
          ),
          const SizedBox(height: 12),
          FloatingActionButton(
            heroTag: 'status_photo',
            backgroundColor: ChatColors.accent,
            foregroundColor: Colors.white,
            tooltip: 'Buat status foto',
            onPressed: _showImageSourceSheet,
            child: const Icon(Icons.camera_alt),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading && _feed == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _feed == null) {
      return ListView(
        children: [
          const SizedBox(height: 120),
          const Icon(Icons.cloud_off, size: 64, color: Colors.grey),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(_error!, textAlign: TextAlign.center),
          ),
          Center(
            child: ElevatedButton(onPressed: _load, child: const Text('Coba lagi')),
          ),
        ],
      );
    }

    final feed = _feed ?? const StatusFeed(myStatuses: [], otherStatuses: []);
    final unviewed = feed.otherStatuses.where((g) => g.hasUnviewed).toList();
    final viewed = feed.otherStatuses.where((g) => !g.hasUnviewed).toList();

    return ListView(
      children: [
        _buildMyStatusTile(feed.myStatuses),
        if (unviewed.isNotEmpty) ...[
          const _SectionHeader(title: 'Pembaruan terkini'),
          for (final g in unviewed) _buildOtherTile(g, hasRing: true),
        ],
        if (viewed.isNotEmpty) ...[
          const _SectionHeader(title: 'Pembaruan yang telah dilihat'),
          for (final g in viewed) _buildOtherTile(g, hasRing: false),
        ],
        if (unviewed.isEmpty && viewed.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: 40),
            child: Text(
              'Belum ada status dari teman.\nBuat status teks atau foto dengan tombol di kanan bawah.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black54),
            ),
          ),
      ],
    );
  }

  Widget _buildMyStatusTile(List<StatusItem> myStatuses) {
    final hasAny = myStatuses.isNotEmpty;
    final latest = hasAny ? myStatuses.last : null;
    final hasUnviewed = hasAny && myStatuses.any((s) => !s.isViewed);
    final currentUser = FirebaseAuth.instance.currentUser;
    final myPhotoUrl = currentUser?.photoURL;
    final myName = (currentUser?.displayName?.trim().isNotEmpty ?? false)
        ? currentUser!.displayName!
        : (currentUser?.email ?? 'Saya');

    return ListTile(
      onTap: hasAny
          ? () => _openViewer(
                title: 'Status saya',
                avatarName: myName,
                avatarSeed: 0,
                photoUrl: myPhotoUrl,
                items: myStatuses,
              )
          : _showImageSourceSheet,
      leading: Stack(
        children: [
          _StatusAvatar(
            name: myName,
            seed: 0,
            photoUrl: myPhotoUrl,
            hasRing: hasAny,
            isUnviewed: hasUnviewed,
            previewItem: latest,
          ),
          if (!hasAny)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                decoration: const BoxDecoration(
                  color: ChatColors.accent,
                  shape: BoxShape.circle,
                ),
                padding: const EdgeInsets.all(2),
                child: const Icon(Icons.add, size: 16, color: Colors.white),
              ),
            ),
        ],
      ),
      title: const Text(
        'Status saya',
        style: TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        hasAny
            ? '${myStatuses.length} status • ${formatWaktuDaftar(latest!.createdAt)}'
            : 'Ketuk untuk menambah pembaruan status',
      ),
      trailing: hasAny
          ? IconButton(
              icon: const Icon(Icons.add_circle_outline),
              tooltip: 'Tambah status',
              onPressed: _openCreateText,
            )
          : null,
    );
  }

  Widget _buildOtherTile(UserStatusGroup group, {required bool hasRing}) {
    final latest = group.items.isNotEmpty ? group.items.last : null;
    return ListTile(
      onTap: () => _openViewer(
        title: group.user.displayName,
        avatarSeed: group.user.id,
        photoUrl: group.user.resolvedPhotoUrl,
        items: group.items,
      ),
      leading: _StatusAvatar(
        name: group.user.displayName,
        seed: group.user.id,
        photoUrl: group.user.resolvedPhotoUrl,
        hasRing: true,
        isUnviewed: hasRing,
        previewItem: latest,
      ),
      title: Text(
        group.user.displayName,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(formatWaktuDaftar(group.latestAt)),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Colors.black54,
        ),
      ),
    );
  }
}

class _StatusAvatar extends StatelessWidget {
  final String name;
  final int seed;
  final String? photoUrl;
  final bool hasRing;
  final bool isUnviewed;
  final StatusItem? previewItem;

  const _StatusAvatar({
    required this.name,
    required this.seed,
    this.photoUrl,
    required this.hasRing,
    required this.isUnviewed,
    this.previewItem,
  });

  @override
  Widget build(BuildContext context) {
    final letterAvatar = ChatAvatar(name: name, seed: seed, radius: 24);
    Widget fallback = letterAvatar;
    if (photoUrl != null && photoUrl!.isNotEmpty) {
      fallback = ClipOval(
        child: SizedBox(
          width: 48,
          height: 48,
          child: Image.network(
            photoUrl!,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => letterAvatar,
          ),
        ),
      );
    }
    Widget inner = fallback;

    final item = previewItem;
    if (item != null) {
      if (item.isImage && item.resolvedImageUrl != null) {
        inner = ClipOval(
          child: SizedBox(
            width: 48,
            height: 48,
            child: Image.network(
              item.resolvedImageUrl!,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback,
            ),
          ),
        );
      } else if (!item.isImage && item.text.isNotEmpty) {
        inner = CircleAvatar(
          radius: 24,
          backgroundColor: item.parsedColor,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Text(
              item.text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                height: 1.1,
              ),
            ),
          ),
        );
      }
    }

    if (!hasRing) return inner;
    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: isUnviewed ? ChatColors.accent : Colors.grey.shade400,
          width: 2.5,
        ),
      ),
      child: inner,
    );
  }
}

// ================================================================
//  BUAT STATUS TEKS
// ================================================================
class CreateTextStatusScreen extends StatefulWidget {
  const CreateTextStatusScreen({super.key});

  @override
  State<CreateTextStatusScreen> createState() => _CreateTextStatusScreenState();
}

class _CreateTextStatusScreenState extends State<CreateTextStatusScreen> {
  static const _palette = [
    '#075E54',
    '#128C7E',
    '#6A1B9A',
    '#C62828',
    '#1565C0',
    '#EF6C00',
    '#2E7D32',
    '#37474F',
  ];

  final _controller = TextEditingController();
  int _colorIdx = 0;
  bool _saving = false;

  Color get _bgColor {
    final hex = _palette[_colorIdx].replaceFirst('#', '');
    return Color(int.parse('FF$hex', radix: 16));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _saving) return;

    setState(() => _saving = true);
    try {
      await ApiService.createTextStatus(
        text: text,
        backgroundColor: _palette[_colorIdx],
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.palette_outlined),
            tooltip: 'Ganti warna',
            onPressed: () {
              setState(() => _colorIdx = (_colorIdx + 1) % _palette.length);
            },
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: TextField(
            controller: _controller,
            autofocus: true,
            maxLines: null,
            maxLength: 500,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.w500,
            ),
            decoration: const InputDecoration(
              hintText: 'Ketik status...',
              hintStyle: TextStyle(color: Colors.white60),
              border: InputBorder.none,
              counterText: '',
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: ChatColors.accent,
        foregroundColor: Colors.white,
        onPressed: _saving ? null : _submit,
        child: _saving
            ? const CircularProgressIndicator(color: Colors.white)
            : const Icon(Icons.send),
      ),
    );
  }
}

// ================================================================
//  BUAT STATUS FOTO
// ================================================================
class CreateImageStatusScreen extends StatefulWidget {
  final File imageFile;
  const CreateImageStatusScreen({super.key, required this.imageFile});

  @override
  State<CreateImageStatusScreen> createState() =>
      _CreateImageStatusScreenState();
}

class _CreateImageStatusScreenState extends State<CreateImageStatusScreen> {
  final _caption = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ApiService.createImageStatus(
        imageFile: widget.imageFile,
        caption: _caption.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Kirim Status Foto'),
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: Image.file(widget.imageFile, fit: BoxFit.contain),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _caption,
                      maxLength: 500,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Tambah keterangan...',
                        hintStyle: const TextStyle(color: Colors.white54),
                        filled: true,
                        fillColor: Colors.white12,
                        counterText: '',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FloatingActionButton(
                    backgroundColor: ChatColors.accent,
                    foregroundColor: Colors.white,
                    onPressed: _saving ? null : _submit,
                    child: _saving
                        ? const CircularProgressIndicator(color: Colors.white)
                        : const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ================================================================
//  STORY VIEWER (LIHAT STATUS)
// ================================================================
class StatusViewerScreen extends StatefulWidget {
  final String title;
  final String? avatarName;
  final int avatarSeed;
  final String? photoUrl;
  final List<StatusItem> items;

  const StatusViewerScreen({
    super.key,
    required this.title,
    this.avatarName,
    required this.avatarSeed,
    this.photoUrl,
    required this.items,
  });

  @override
  State<StatusViewerScreen> createState() => _StatusViewerScreenState();
}

class _StatusViewerScreenState extends State<StatusViewerScreen>
    with SingleTickerProviderStateMixin {
  late List<StatusItem> _items;
  late AnimationController _progress;
  final _random = Random();
  int _index = 0;
  bool _isHolding = false;

  StatusItem get _current => _items[_index];

  @override
  void initState() {
    super.initState();
    _items = List.of(widget.items);
    _progress = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) _next();
      });
    _startCurrent();
  }

  Widget _buildHeaderAvatar() {
    final fallback = ChatAvatar(
      name: widget.avatarName ?? widget.title,
      seed: widget.avatarSeed,
      radius: 18,
    );
    final url = widget.photoUrl;
    if (url == null || url.isEmpty) return fallback;
    return ClipOval(
      child: SizedBox(
        width: 36,
        height: 36,
        child: Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  void _startCurrent() {
    _progress.forward(from: 0);
    if (!_current.isViewed) {
      ApiService.markStatusViewed(_current.id).catchError((_) {});
    }
  }

  void _next() {
    if (_index + 1 < _items.length) {
      setState(() => _index++);
      _startCurrent();
    } else if (mounted) {
      Navigator.pop(context);
    }
  }

  void _prev() {
    if (_index > 0) {
      setState(() => _index--);
      _startCurrent();
    } else {
      _startCurrent();
    }
  }

  void _pause({bool holding = false}) {
    _progress.stop();
    if (holding && !_isHolding) {
      setState(() => _isHolding = true);
    }
  }

  void _resume() {
    if (_isHolding) {
      setState(() => _isHolding = false);
    }
    if (mounted) _progress.forward();
  }

  Future<void> _replyToCurrent() async {
    _pause();
    final item = _current;

    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _StatusReplySheet(
        ownerName: widget.title,
        item: item,
        random: _random,
      ),
    );

    if (sent == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Balasan terkirim ke ${widget.title}')),
      );
    }
    _resume();
  }

  Future<void> _showViewers() async {
    _progress.stop();
    try {
      final viewers = await ApiService.getStatusViews(_current.id);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Dilihat oleh ${viewers.length}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (viewers.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(bottom: 24),
                  child: Text(
                    'Belum ada yang melihat status ini.',
                    style: TextStyle(color: Colors.black54),
                  ),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: viewers.length,
                    itemBuilder: (_, i) {
                      final v = viewers[i];
                      return ListTile(
                        leading: ChatAvatar(name: v.displayName, seed: v.id),
                        title: Text(v.displayName),
                        subtitle: Text(formatJam(v.viewedAt)),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) _progress.forward();
    }
  }

  Future<void> _deleteCurrent() async {
    _progress.stop();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus status?'),
        content: const Text('Status ini akan dihapus secara permanen.'),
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
    if (ok != true) {
      if (mounted) _progress.forward();
      return;
    }

    try {
      await ApiService.deleteStatus(_current.id);
      if (!mounted) return;
      _items.removeAt(_index);
      if (_items.isEmpty) {
        Navigator.pop(context);
      } else {
        setState(() {
          if (_index >= _items.length) _index = _items.length - 1;
        });
        _startCurrent();
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
      _progress.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = _current;
    final bg = item.isImage ? Colors.black : item.parsedColor;

    return Scaffold(
      backgroundColor: bg,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPressStart: (_) => _pause(holding: true),
        onLongPressEnd: (_) => _resume(),
        onLongPressCancel: _resume,
        onTapUp: (details) {
          final width = MediaQuery.of(context).size.width;
          if (details.globalPosition.dx < width * 0.3) {
            _prev();
          } else {
            _next();
          }
        },
        child: SafeArea(
          child: Stack(
            children: [
              // Konten utama (teks atau foto)
              Center(
                child: item.isImage
                    ? Image.network(
                        item.resolvedImageUrl!,
                        fit: BoxFit.contain,
                        loadingBuilder: (_, child, progress) =>
                            progress == null
                                ? child
                                : const CircularProgressIndicator(
                                    color: Colors.white,
                                  ),
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.broken_image,
                          color: Colors.white54,
                          size: 64,
                        ),
                      )
                    : Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        child: Text(
                          item.text,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
              ),

              // Progress bar + header (disembunyikan saat ditahan seperti WA)
              if (!_isHolding)
                Positioned(
                  top: 8,
                  left: 8,
                  right: 8,
                child: Column(
                  children: [
                    AnimatedBuilder(
                      animation: _progress,
                      builder: (_, _) => Row(
                        children: [
                          for (var i = 0; i < _items.length; i++)
                            Expanded(
                              child: Container(
                                margin: const EdgeInsets.symmetric(horizontal: 2),
                                height: 3,
                                child: LinearProgressIndicator(
                                  value: i < _index
                                      ? 1
                                      : i == _index
                                          ? _progress.value
                                          : 0,
                                  backgroundColor: Colors.white30,
                                  valueColor: const AlwaysStoppedAnimation(
                                    Colors.white,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.arrow_back, color: Colors.white),
                          onPressed: () => Navigator.pop(context),
                        ),
                        _buildHeaderAvatar(),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.title,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                formatJam(item.createdAt),
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (item.isMine)
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              color: Colors.white,
                            ),
                            tooltip: 'Hapus status',
                            onPressed: _deleteCurrent,
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              // Caption (jika foto punya teks) + penonton / tombol balas
              if (!_isHolding)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 16,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (item.isImage && item.text.isNotEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            item.text,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      if (item.isMine)
                        InkWell(
                          onTap: _showViewers,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black45,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.remove_red_eye_outlined,
                                  color: Colors.white,
                                  size: 18,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '${item.viewCount}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        InkWell(
                          onTap: _replyToCurrent,
                          borderRadius: BorderRadius.circular(24),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black45,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: Colors.white30),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.reply,
                                  color: Colors.white,
                                  size: 18,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Balas status',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusReplySheet extends StatefulWidget {
  final String ownerName;
  final StatusItem item;
  final Random random;

  const _StatusReplySheet({
    required this.ownerName,
    required this.item,
    required this.random,
  });

  @override
  State<_StatusReplySheet> createState() => _StatusReplySheetState();
}

class _StatusReplySheetState extends State<_StatusReplySheet> {
  final _controller = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _sendReply() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);

    final item = widget.item;
    final preview = item.text.trim();
    final shortPreview =
        preview.length > 60 ? '${preview.substring(0, 60)}...' : preview;
    final fullBody = StatusReplyPreview.encode(
      statusId: item.id,
      userId: item.userId,
      type: item.isImage ? 'image' : 'text',
      preview: shortPreview,
      backgroundColor: item.isImage ? null : item.backgroundColor,
      imagePath: item.isImage ? item.imagePath : null,
      replyText: text,
    );
    final clientId =
        '${DateTime.now().microsecondsSinceEpoch}-${widget.random.nextInt(1 << 32)}';

    try {
      final chat = await ApiService.openChat(item.userId);
      await ApiService.sendMessage(chat.id, fullBody, clientId);
      if (!mounted) return;
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membalas: ${e.message}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        MediaQuery.of(context).viewInsets.bottom + 12,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Balas status ${widget.ownerName}',
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
          if (widget.item.text.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              widget.item.text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.black54, fontSize: 13),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  autofocus: true,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 500,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: 'Ketik balasan...',
                    counterText: '',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FloatingActionButton.small(
                backgroundColor: ChatColors.primary,
                foregroundColor: Colors.white,
                onPressed: _sending ? null : _sendReply,
                child: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
