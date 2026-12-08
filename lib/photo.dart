import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'api.dart';

// ---------------- Letter fallback ----------------

/// The letter shown for someone without a photo.
String photoInitial(String name) {
  for (final r in name.runes) {
    final ch = String.fromCharCode(r);
    if (RegExp(r'[A-Za-z0-9]').hasMatch(ch)) return ch.toUpperCase();
  }
  return '?';
}

const _letterColours = <Color>[
  Color(0xFFEF6C57),
  Color(0xFFF2A93B),
  Color(0xFF7CB861),
  Color(0xFF2BA6A0),
  Color(0xFF3D9BE0),
  Color(0xFF6A73D9),
  Color(0xFF9B6BE0),
  Color(0xFFE0619B),
];

/// The same name always gets the same colour.
Color photoColor(String name) {
  var h = 0;
  for (final c in name.toLowerCase().codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return _letterColours[h % _letterColours.length];
}

// ---------------- Disk cache ----------------

/// Profile photos saved on the phone, one small JPEG per person, named
/// `<userId>_<version>.jpg`. A photo is downloaded once, and again only when
/// its version changes. Old versions are deleted, and log out clears it all.
class PhotoCache {
  PhotoCache({
    required this._directory,
    required this._fetch,
    this._maxDownloads = 4,
  });

  /// Replaceable in tests.
  static PhotoCache instance = PhotoCache(
    directory: () async =>
        Directory('${(await getApplicationCacheDirectory()).path}/photos'),
    fetch: Api.instance.photoBytes,
  );

  final Future<Directory> Function() _directory;
  final Future<Uint8List?> Function(int userId) _fetch;
  final int _maxDownloads;

  final _ready = <int, ({int version, File file})>{};
  final _pending = <String, Future<File?>>{};
  final _waiting = Queue<Completer<void>>();
  int _downloading = 0;
  Directory? _dir;

  Future<Directory> _folder() async {
    final d = _dir ??= await _directory();
    if (!d.existsSync()) await d.create(recursive: true);
    return d;
  }

  /// The photo if it's already on the phone, without waiting.
  File? cached(int userId, int version) {
    final r = _ready[userId];
    return r != null && r.version == version ? r.file : null;
  }

  /// The photo's file, downloading it if needed. Null if there is no photo
  /// or it couldn't be fetched.
  Future<File?> file(int userId, int version) {
    final hit = cached(userId, version);
    if (hit != null) return Future.value(hit);
    final key = '${userId}_$version';
    // The block body matters: returning the removed future here would make
    // the download wait for itself and never finish.
    return _pending[key] ??= _load(userId, version).whenComplete(() {
      _pending.remove(key);
    });
  }

  /// Saves your own new photo right after uploading it.
  Future<void> put(int userId, int version, Uint8List bytes) async {
    await _write(userId, version, bytes);
  }

  Future<void> clear() async {
    _ready.clear();
    final d = _dir ?? await _directory();
    if (d.existsSync()) await d.delete(recursive: true);
  }

  // A photo is a nice extra: any failure here just leaves the letter showing.
  Future<File?> _load(int userId, int version) async {
    try {
      final d = await _folder();
      final f = File('${d.path}/${userId}_$version.jpg');
      if (f.existsSync()) {
        _ready[userId] = (version: version, file: f);
        return f;
      }
      final Uint8List? bytes;
      await _slot();
      try {
        bytes = await _fetch(userId);
      } finally {
        _release();
      }
      if (bytes == null) return null;
      return await _write(userId, version, bytes);
    } catch (e) {
      debugPrint('photo $userId: $e');
      return null;
    }
  }

  Future<File> _write(int userId, int version, Uint8List bytes) async {
    final d = await _folder();
    final f = File('${d.path}/${userId}_$version.jpg');
    // Write to a temp name first so a half-written file is never shown.
    final tmp = File('${f.path}.part');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(f.path);
    // Compare names, not paths: Windows lists "\\" where we built "/".
    final keep = '${userId}_$version.jpg';
    for (final old in d.listSync()) {
      final name = old.uri.pathSegments.last;
      if (name.startsWith('${userId}_') && name != keep) {
        try {
          old.deleteSync();
        } catch (_) {}
      }
    }
    _ready[userId] = (version: version, file: f);
    return f;
  }

  // At most a few downloads at once, so a long friends list doesn't flood
  // the connection.
  Future<void> _slot() async {
    if (_downloading < _maxDownloads) {
      _downloading++;
      return;
    }
    final c = Completer<void>();
    _waiting.add(c);
    await c.future;
  }

  void _release() {
    if (_waiting.isNotEmpty) {
      _waiting.removeFirst().complete(); // hand the slot straight over
    } else {
      _downloading--;
    }
  }
}

// ---------------- Widget ----------------

/// A round profile photo. Without one, a coloured circle with the first
/// letter of the name. Photos fade in when they arrive.
class ProfilePhoto extends StatefulWidget {
  final int userId;
  final int? version; // null = no photo
  final String name;
  final double radius;

  /// A photo that isn't uploaded yet (shown while it uploads).
  final Uint8List? preview;

  /// Decode the whole stored picture even when shown small. Used for your
  /// own photo in the top bar, so it matches the profile screen's copy and
  /// the photo flies between them without reloading.
  final bool fullResolution;

  const ProfilePhoto({
    super.key,
    required this.userId,
    required this.version,
    required this.name,
    this.radius = 20,
    this.preview,
    this.fullResolution = false,
  });

  @override
  State<ProfilePhoto> createState() => _ProfilePhotoState();
}

class _ProfilePhotoState extends State<ProfilePhoto> {
  File? _file;
  // Once a picture has shown, later ones swap in place without fading out.
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(ProfilePhoto old) {
    super.didUpdateWidget(old);
    if (old.userId != widget.userId || old.version != widget.version) {
      _resolve();
    }
  }

  void _resolve() {
    final v = widget.version;
    if (v == null) {
      _file = null;
      return;
    }
    final cache = PhotoCache.instance;
    _file = cache.cached(widget.userId, v);
    if (_file != null) return;
    final userId = widget.userId;
    cache.file(userId, v).then((f) {
      if (mounted && widget.userId == userId && widget.version == v) {
        setState(() => _file = f);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.radius * 2;
    final bg = photoColor(widget.name);
    final letter = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [bg, Color.lerp(bg, Colors.black, 0.3)!],
        ),
      ),
      // Scales with the circle, so it looks right mid-animation too.
      child: FractionallySizedBox(
        widthFactor: 0.5,
        heightFactor: 0.5,
        child: FittedBox(
          child: Text(
            photoInitial(widget.name),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 40,
              height: 1,
            ),
          ),
        ),
      ),
    );

    // Small photos are decoded small, which keeps memory low in long lists.
    // Big ones (the profile screen) use the stored 256 px picture as is.
    final px = (size * MediaQuery.devicePixelRatioOf(context)).round();
    final cacheSize = widget.fullResolution || px >= 200 ? null : px;
    final ImageProvider? provider = widget.preview != null
        ? MemoryImage(widget.preview!)
        : _file != null
            ? FileImage(_file!)
            : null;

    return Semantics(
      label: '${widget.name}\'s photo',
      image: true,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeSemantics(child: letter),
            if (provider != null)
              ClipOval(
                child: Image(
                  image: ResizeImage.resizeIfNeeded(cacheSize, cacheSize, provider),
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  frameBuilder: (_, child, frame, sync) {
                    if (sync) return child;
                    if (frame != null) _shown = true;
                    return AnimatedOpacity(
                      opacity: _shown ? 1 : 0,
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOut,
                      child: child,
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
