
iimport 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:flutter_firebase/api/api_service.dart';
import 'package:flutter_firebase/fcm_token_card.dart';
import 'package:flutter_firebase/models/activity.dart';
import 'package:flutter_firebase/models/app_notification.dart';
import 'package:flutter_firebase/models/chat.dart';
import 'package:flutter_firebase/models/user_profile.dart';
import 'package:flutter_firebase/notification_detail_screen.dart';
import 'package:flutter_firebase/notification_service.dart';
import 'package:flutter_firebase/screens/chat_list_screen.dart';
import 'package:flutter_firebase/screens/inbox_screen.dart';
import 'package:flutter_firebase/screens/profile_screen.dart';
import 'package:flutter_firebase/widgets/chat_widgets.dart';
import 'package:flutter_firebase/widgets/dashboard_widgets.dart';

/// Dashboard setelah login.
///
/// Saat dibuka:
/// 1. POST /api/me/login untuk mengambil profil pengguna.
/// 2. POST /api/me/devices untuk mendaftarkan FCM token perangkat.
/// 3. GET /api/me/notifications untuk mengambil jumlah notifikasi belum dibaca.
/// 4. GET /api/me/chats untuk mengambil jumlah pesan chat belum dibaca.
class DashboardScreen extends StatefulWidget {
  final User user;

  const DashboardScreen({
    super.key,
    required this.user,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<UserProfile> _profileFuture;

  NotificationPage? _notifs;
  ChatList? _chats;

  StreamSubscription? _messageSub;
  Timer? _refreshTimer;

  int get _unread => _notifs?.unreadCount ?? 0;
  int get _chatUnread => _chats?.totalUnread ?? 0;

  @override
  void initState() {
    super.initState();

    _profileFuture = _syncWithBackend();

    // Perbarui jumlah notifikasi saat pesan FCM diterima di foreground.
    _messageSub = NotificationService.onForegroundMessage.listen((_) {
      _loadUnread();
    });

    // Perbarui badge chat dan notifikasi secara berkala.
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) {
        _loadChatUnread();
        _loadUnread();
      },
    );
  }

  @override
  void dispose() {
    _messageSub?.cancel();
    _refreshTimer?.cancel();
    super.dispose();
  }

  /// Sinkronisasi profil dan perangkat dengan backend.
  Future<UserProfile> _syncWithBackend() async {
    final profile = await ApiService.login();

    // Daftarkan FCM token perangkat ke backend.
    try {
      final token = await NotificationService.getToken();

      if (token != null) {
        await ApiService.registerDevice(token);
      }
    } on ApiException catch (e) {
      debugPrint('[API] Gagal mendaftarkan device: $e');
    }

    await _loadChatUnread();
    await _loadUnread();

    return profile;
  }

  /// Memuat daftar chat dan jumlah pesan yang belum dibaca.
  Future<void> _loadChatUnread() async {
    try {
      final chats = await ApiService.getChats();

      if (!mounted) return;

      setState(() {
        _chats = chats;
      });
    } on ApiException catch (e) {
      debugPrint('[API] Gagal memuat chat: $e');
    }
  }

  /// Memuat jumlah notifikasi yang belum dibaca.
  Future<void> _loadUnread() async {
    try {
      final page = await ApiService.getNotifications(
        unreadOnly: true,
      );

      if (!mounted) return;

      setState(() {
        _notifs = page;
      });
    } on ApiException catch (e) {
      debugPrint('[API] Gagal memuat notifikasi: $e');
    }
  }

  /// Mengulangi proses pengambilan profil ketika terjadi kegagalan.
  void _retry() {
    setState(() {
      _profileFuture = _syncWithBackend();
    });
  }

  /// Menghapus pendaftaran perangkat lalu logout dari Firebase.
  Future<void> _logout() async {
    try {
      final token = await NotificationService.getToken();

      if (token != null) {
        await ApiService.unregisterDevice(token);
      }
    } on ApiException catch (e) {
      debugPrint('[API] Gagal menghapus device: $e');
    }

    await FirebaseAuth.instance.signOut();
  }

  /// Membuka halaman profil dan memperbarui data jika ada perubahan.
  Future<void> _openProfile(UserProfile profile) async {
    final updated = await Navigator.push<UserProfile>(
      context,
      MaterialPageRoute(
        builder: (_) => ProfileScreen(profile: profile),
      ),
    );

    if (updated != null && mounted) {
      setState(() {
        _profileFuture = Future.value(updated);
      });
    }
  }

  /// Membuka kotak masuk lalu memperbarui badge notifikasi.
  Future<void> _openInbox() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const InboxScreen(),
      ),
    );

    if (mounted) {
      await _loadUnread();
    }
  }

  /// Membuka daftar chat lalu memperbarui badge chat.
  Future<void> _openChats() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const ChatListScreen(),
      ),
    );

    if (mounted) {
      await _loadChatUnread();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          // Tombol chat dengan badge pesan belum dibaca.
          IconButton(
            tooltip: 'Chat',
            onPressed: _openChats,
            icon: Badge(
              isLabelVisible: _chatUnread > 0,
              label: Text('$_chatUnread'),
              child: const Icon(Icons.chat),
            ),
          ),

          // Tombol kotak masuk dengan badge notifikasi belum dibaca.
          IconButton(
            tooltip: 'Kotak Masuk',
            onPressed: _openInbox,
            icon: Badge(
              isLabelVisible: _unread > 0,
              label: Text('$_unread'),
              child: const Icon(Icons.notifications),
            ),
          ),

          // Tombol logout.
          IconButton(
            tooltip: 'Logout',
            onPressed: _logout,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: FutureBuilder<UserProfile>(
        future: _profileFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.cloud_off,
                      size: 64,
                      color: Colors.grey,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      snapshot.error.toString(),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _retry,
                      child: const Text('Coba lagi'),
                    ),
                  ],
                ),
              ),
            );
          }

          if (!snapshot.hasData) {
            return const Center(
              child: Text('Data profil tidak ditemukan'),
            );
          }

          return _buildProfile(snapshot.data!);
        },
      ),
    );
  }

  /// Tampilan utama dashboard dan informasi profil pengguna.
  Widget _buildProfile(UserProfile profile) {
    final photo = profile.photoUrl ?? widget.user.photoURL;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Foto profil.
        Center(
          child: CircleAvatar(
            radius: 48,
            backgroundImage: photo != null ? NetworkImage(photo) : null,
            child: photo == null
                ? Text(
                    profile.displayName.isNotEmpty
                        ? profile.displayName[0].toUpperCase()
                        : '?',
                    style: const TextStyle(fontSize: 36),
                  )
                : null,
          ),
        ),
        const SizedBox(height: 12),

        // Nama dan email pengguna.
        Text(
          profile.displayName,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          profile.email,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),

        // Peringatan jika profil belum lengkap.
        if (!profile.isComplete)
          Card(
            color: Colors.orange.shade50,
            child: ListTile(
              leading: const Icon(
                Icons.info,
                color: Colors.orange,
              ),
              title: const Text('Lengkapi profil Anda'),
              subtitle: const Text(
                'NIM dan Program Studi belum diisi',
              ),
              onTap: () => _openProfile(profile),
            ),
          ),

        // Informasi profil pengguna.
        Card(
          elevation: 2,
          child: Column(
            children: [
              _row('NIM', profile.nim),
              _row('Program Studi', profile.prodi),
              _row('Angkatan', profile.angkatan?.toString()),
              _row('No. HP', profile.phone),
              _row('Role', profile.role),
              ListTile(
                trailing: const Icon(Icons.edit),
                title: const Text('Ubah profil'),
                onTap: () => _openProfile(profile),
              ),
            ],
          ),
        ),

        // Kartu chat.
        Card(
          elevation: 2,
          child: ListTile(
            leading: const Icon(
              Icons.chat,
              color: Color(0xFF075E54),
            ),
            title: const Text('Chat'),
            subtitle: Text(
              _chatUnread > 0
                  ? '$_chatUnread pesan belum dibaca'
                  : 'Kirim pesan ke teman & dosen',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openChats,
          ),
        ),

        // Kartu kotak masuk.
        Card(
          elevation: 2,
          child: ListTile(
            leading: const Icon(Icons.inbox),
            title: const Text('Kotak Masuk'),
            subtitle: Text(
              _unread > 0
                  ? '$_unread belum dibaca'
                  : 'Semua sudah dibaca',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openInbox,
          ),
        ),

        const SizedBox(height: 8),

        // Informasi FCM token untuk kebutuhan pengujian.
        const ExpansionTile(
          title: Text('Info teknis: FCM Token'),
          children: [
            FcmTokenCard(),
          ],
        ),
      ],
    );
  }

  /// Membuat satu baris informasi profil.
  Widget _row(String label, String? value) {
    return ListTile(
      dense: true,
      title: Text(
        label,
        style: const TextStyle(color: Colors.grey),
      ),
      trailing: Text(
        value ?? '-',
        style: const TextStyle(fontSize: 15),
      ),
    );
  }
}
