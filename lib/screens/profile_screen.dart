import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_firebase/api/api_service.dart';
import 'package:flutter_firebase/models/user_profile.dart';
import 'package:image_picker/image_picker.dart';
 
/// Halaman ubah profil → PUT /api/me
/// Mengembalikan UserProfile terbaru lewat Navigator.pop jika berhasil disimpan.
class ProfileScreen extends StatefulWidget {
  final UserProfile profile;
 
  const ProfileScreen({super.key, required this.profile});
 
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}
 
class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();
  late UserProfile _profile = widget.profile;
  late final _name = TextEditingController(text: widget.profile.name);
  late final _nim = TextEditingController(text: widget.profile.nim);
  late final _prodi = TextEditingController(text: widget.profile.prodi);
  late final _angkatan =
      TextEditingController(text: widget.profile.angkatan?.toString());
  late final _phone = TextEditingController(text: widget.profile.phone);

  bool _saving = false;
  bool _uploadingPhoto = false;
  bool _photoChanged = false;
  String? _error;
 
  /// Error per field dari server (422 / 409), contoh {"nim": "NIM sudah terdaftar"}
  Map<String, String> _serverErrors = {};
 
  Future<void> _pickAndUploadPhoto(ImageSource source) async {
    final picked = await _picker.pickImage(
      source: source,
      imageQuality: 85,
      maxWidth: 1024,
    );
    if (picked == null || !mounted) return;

    setState(() {
      _uploadingPhoto = true;
      _error = null;
    });
    try {
      final updated = await ApiService.uploadProfilePhoto(File(picked.path));
      await FirebaseAuth.instance.currentUser
          ?.updatePhotoURL(updated.resolvedPhotoUrl)
          .catchError((_) {});
      if (!mounted) return;
      setState(() {
        _profile = updated;
        _photoChanged = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Foto profil diperbarui')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengunggah foto: ${e.message}')),
      );
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  Future<void> _deletePhoto() async {
    setState(() => _uploadingPhoto = true);
    try {
      final updated = await ApiService.deleteProfilePhoto();
      await FirebaseAuth.instance.currentUser
          ?.updatePhotoURL(null)
          .catchError((_) {});
      if (!mounted) return;
      setState(() {
        _profile = updated;
        _photoChanged = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Foto profil dihapus')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menghapus foto: ${e.message}')),
      );
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  void _showPhotoOptions() {
    if (_uploadingPhoto) return;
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
                _pickAndUploadPhoto(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Ambil Foto Kamera'),
              onTap: () {
                Navigator.pop(ctx);
                _pickAndUploadPhoto(ImageSource.camera);
              },
            ),
            if (_profile.photoUrl != null && _profile.photoUrl!.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text(
                  'Hapus Foto Profil',
                  style: TextStyle(color: Colors.red),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _deletePhoto();
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    // 1. Validasi di sisi aplikasi dulu (hemat request)
    if (!_formKey.currentState!.validate()) return;
 
    setState(() {
      _saving = true;
      _error = null;
      _serverErrors = {};
    });
    try {
      // 2. Kirim ke API
      final updated = await ApiService.updateProfile(
        name: _name.text.trim(),
        nim: _nim.text.trim(),
        prodi: _prodi.text.trim(),
        angkatan: int.tryParse(_angkatan.text.trim()),
        phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profil tersimpan')),
      );
      Navigator.pop(context, updated);
    } on ApiException catch (e) {
      // 3. Validasi di sisi server (misalnya NIM sudah dipakai orang lain)
      setState(() {
        _error = e.message;
        _serverErrors = e.fieldErrors;
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
 
  @override
  void dispose() {
    for (final c in [_name, _nim, _prodi, _angkatan, _phone]) {
      c.dispose();
    }
    super.dispose();
  }
 
  String? _required(String? value) =>
      (value == null || value.trim().isEmpty) ? 'Wajib diisi' : null;
 
  @override
  Widget build(BuildContext context) {
    final photoUrl = _profile.resolvedPhotoUrl;
    final initial = (_profile.displayName.isNotEmpty
            ? _profile.displayName[0]
            : '?')
        .toUpperCase();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.pop(context, _photoChanged ? _profile : null);
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Profil Saya')),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Center(
                child: GestureDetector(
                  onTap: _showPhotoOptions,
                  child: Stack(
                    children: [
                      ClipOval(
                        child: SizedBox(
                          width: 96,
                          height: 96,
                          child: photoUrl != null
                              ? Image.network(
                                  photoUrl,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => CircleAvatar(
                                    radius: 48,
                                    child: Text(
                                      initial,
                                      style: const TextStyle(fontSize: 32),
                                    ),
                                  ),
                                )
                              : CircleAvatar(
                                  radius: 48,
                                  child: Text(
                                    initial,
                                    style: const TextStyle(fontSize: 32),
                                  ),
                                ),
                        ),
                      ),
                      if (_uploadingPhoto)
                        const Positioned.fill(
                          child: CircleAvatar(
                            backgroundColor: Colors.black45,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                            ),
                          ),
                        ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(
                            Icons.camera_alt,
                            size: 18,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(_profile.email,
                  style: const TextStyle(color: Colors.grey),
                  textAlign: TextAlign.center),
              const SizedBox(height: 16),
            if (_error != null) ...[
              Text(_error!, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _name,
              decoration: InputDecoration(
                labelText: 'Nama lengkap',
                border: const OutlineInputBorder(),
                errorText: _serverErrors['name'],
              ),
              validator: _required,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _nim,
              decoration: InputDecoration(
                labelText: 'NIM',
                border: const OutlineInputBorder(),
                errorText: _serverErrors['nim'],
              ),
              validator: _required,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _prodi,
              decoration: InputDecoration(
                labelText: 'Program Studi',
                border: const OutlineInputBorder(),
                errorText: _serverErrors['prodi'],
              ),
              validator: _required,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _angkatan,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Angkatan (contoh: 2024)',
                border: const OutlineInputBorder(),
                errorText: _serverErrors['angkatan'],
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: 'No. HP',
                border: const OutlineInputBorder(),
                errorText: _serverErrors['phone'],
              ),
            ),
            const SizedBox(height: 24),
            _saving
                ? const Center(child: CircularProgressIndicator())
                : ElevatedButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.save),
                    label: const Text('Simpan'),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 50),
                    ),
                  ),
          ],
        ),
      ),
    ),
    );
  }
}

