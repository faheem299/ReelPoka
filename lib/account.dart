import 'package:flutter/foundation.dart';

import 'api.dart';
import 'photo.dart';

/// The logged-in user, as the screens show it.
@immutable
class Me {
  final int id;
  final String username;
  final int? photo; // photo version, null = no photo

  const Me({required this.id, required this.username, required this.photo});

  Me withPhoto(int? version) => Me(id: id, username: username, photo: version);
}

/// Shared by the home screen's top bar and the profile screen, so a new
/// photo shows up in both at once.
class Account {
  Account._();
  static final instance = Account._();

  final me = ValueNotifier<Me?>(null);

  Future<void> load() async {
    final m = await Api.instance.me();
    me.value = Me(
      id: m['id'] as int,
      username: m['username'] as String,
      photo: m['photo'] as int?,
    );
  }

  /// Uploads a new photo (a small JPEG) and keeps a copy on the phone, so it
  /// never has to be downloaded again.
  Future<void> setPhoto(Uint8List jpeg) async {
    final version = await Api.instance.uploadPhoto(jpeg);
    final current = me.value;
    if (current == null) return;
    await PhotoCache.instance.put(current.id, version, jpeg);
    me.value = current.withPhoto(version);
  }

  Future<void> removePhoto() async {
    await Api.instance.removePhoto();
    me.value = me.value?.withPhoto(null);
  }

  void clear() => me.value = null;
}
