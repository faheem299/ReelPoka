import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'account.dart';
import 'api.dart';
import 'photo.dart';
import 'photo_editor.dart';

/// Shared by the top-bar photo and the big one here, so it flies between them.
const myPhotoHeroTag = 'my-photo';

enum _PhotoAction { gallery, camera, remove }

class ProfilePage extends StatefulWidget {
  final VoidCallback onAbout;
  final Future<void> Function() onLogout;

  const ProfilePage({
    super.key,
    required this.onAbout,
    required this.onLogout,
  });

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  Uint8List? _uploading; // shown right away while it uploads
  bool _busy = false;

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _photoOptions() async {
    final me = Account.instance.me.value;
    if (me == null || _busy) return;
    final cs = Theme.of(context).colorScheme;
    final action = await showModalBottomSheet<_PhotoAction>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text('Profile photo', style: Theme.of(ctx).textTheme.titleLarge),
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, _PhotoAction.gallery),
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: const Icon(Icons.photo_camera_rounded),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, _PhotoAction.camera),
            ),
            if (me.photo != null)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: Icon(Icons.delete_outline_rounded, color: cs.error),
                title: Text('Remove photo', style: TextStyle(color: cs.error)),
                onTap: () => Navigator.pop(ctx, _PhotoAction.remove),
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (action) {
      case _PhotoAction.gallery:
        await _change(ImageSource.gallery);
      case _PhotoAction.camera:
        await _change(ImageSource.camera);
      case _PhotoAction.remove:
        await _remove();
      case null:
        break;
    }
  }

  Future<void> _change(ImageSource source) async {
    final jpeg = await pickAndCropPhoto(context, source);
    if (jpeg == null || !mounted) return;
    setState(() {
      _uploading = jpeg;
      _busy = true;
    });
    try {
      await Account.instance.setPhoto(jpeg);
      HapticFeedback.lightImpact();
      _toast('Photo updated');
    } on ApiException catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) {
        setState(() {
          _uploading = null;
          _busy = false;
        });
      }
    }
  }

  Future<void> _remove() async {
    setState(() => _busy = true);
    try {
      await Account.instance.removePhoto();
      _toast('Photo removed');
    } on ApiException catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text(
            "Your reel counts stay on this phone. You'll need your username and password to log back in."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (ok == true) await widget.onLogout();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ValueListenableBuilder<Me?>(
        valueListenable: Account.instance.me,
        builder: (context, me, _) {
          if (me == null) return const Center(child: CircularProgressIndicator());
          final hasPhoto = me.photo != null || _uploading != null;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              Center(
                child: Semantics(
                  button: true,
                  label: hasPhoto ? 'Change photo' : 'Add photo',
                  child: GestureDetector(
                    onTap: _photoOptions,
                    child: SizedBox.square(
                      dimension: 136,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Hero(
                            tag: myPhotoHeroTag,
                            child: ProfilePhoto(
                              userId: me.id,
                              version: me.photo,
                              name: me.username,
                              radius: 64,
                              preview: _uploading,
                              fullResolution: true,
                            ),
                          ),
                          // Ring while the photo uploads. Built only then:
                          // a hidden spinner would still use the CPU.
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            child: _busy
                                ? const SizedBox.square(
                                    dimension: 136,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 3),
                                  )
                                : const SizedBox.shrink(),
                          ),
                          Positioned(
                            right: 6,
                            bottom: 6,
                            child: ExcludeSemantics(
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: cs.primary,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: cs.surface, width: 3),
                                ),
                                child: Icon(Icons.photo_camera_rounded,
                                    size: 18, color: cs.onPrimary),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                me.username,
                textAlign: TextAlign.center,
                style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Center(
                child: TextButton.icon(
                  onPressed: _busy ? null : _photoOptions,
                  icon: Icon(hasPhoto
                      ? Icons.edit_rounded
                      : Icons.add_a_photo_rounded),
                  label: Text(hasPhoto ? 'Change photo' : 'Add photo'),
                ),
              ),
              const SizedBox(height: 20),
              Card(
                clipBehavior: Clip.antiAlias,
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: const Text('About Reelpoka'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: widget.onAbout,
                ),
              ),
              const SizedBox(height: 12),
              Card(
                clipBehavior: Clip.antiAlias,
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: Icon(Icons.logout_rounded, color: cs.error),
                  title: Text('Log out', style: TextStyle(color: cs.error)),
                  onTap: _logout,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Only your friends, and people you have a friend request with, can see your photo.',
                textAlign: TextAlign.center,
                style: tt.bodySmall,
              ),
            ],
          );
        },
      ),
    );
  }
}
