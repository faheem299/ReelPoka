import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

// Pick the server at build time:
//   flutter build apk --dart-define=API_URL=https://your-app.herokuapp.com
// Without it, debug runs talk to the local dev server.
const baseUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'https://reelpoka-api-65f3fb19015c.herokuapp.com',
);

// Heroku may need a few seconds to wake a sleeping server.
const _timeout = Duration(seconds: 25);

class ApiException implements Exception {
  final int status; // 0 = couldn't reach the server
  final String message;
  ApiException(this.status, this.message);
  @override
  String toString() => message;
}

String dateKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class Api {
  Api._();
  static final instance = Api._();

  final _store = const FlutterSecureStorage();
  String? _access;
  String? _refresh;

  /// UI listens to this to switch between login screen and home.
  final loggedIn = ValueNotifier<bool>(false);

  Future<void> load() async {
    _access = await _store.read(key: 'access');
    _refresh = await _store.read(key: 'refresh');
    loggedIn.value = _refresh != null;
  }

  Future<void> _save(Map<String, dynamic> tokens) async {
    _access = tokens['access_token'] as String;
    _refresh = tokens['refresh_token'] as String;
    await _store.write(key: 'access', value: _access);
    await _store.write(key: 'refresh', value: _refresh);
    loggedIn.value = true;
  }

  /// Run on log out, e.g. to delete other people's photos from the phone.
  final logoutHooks = <Future<void> Function()>[];

  Future<void> logout() async {
    for (final hook in logoutHooks) {
      try {
        await hook();
      } catch (e) {
        debugPrint('logout hook failed: $e');
      }
    }
    _access = null;
    _refresh = null;
    await _store.delete(key: 'access');
    await _store.delete(key: 'refresh');
    loggedIn.value = false;
  }

  // ---------- Auth ----------

  Future<void> register(String username, String password) async {
    final data = await _call('POST', '/auth/register',
        body: {'username': username, 'password': password}, auth: false);
    await _save(data as Map<String, dynamic>);
  }

  Future<void> login(String username, String password) async {
    final data = await _call('POST', '/auth/login',
        body: {'username': username, 'password': password}, auth: false);
    await _save(data as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> me() async =>
      await _call('GET', '/auth/me') as Map<String, dynamic>;

  // ---------- Profile photo ----------

  /// Uploads a JPEG and returns the photo's new version.
  Future<int> uploadPhoto(Uint8List jpeg) async {
    final data = await _call('PUT', '/auth/me/photo', body: jpeg);
    return (data as Map<String, dynamic>)['photo'] as int;
  }

  Future<void> removePhoto() => _call('DELETE', '/auth/me/photo');

  /// A user's photo, or null if they have none (or you can't see it).
  Future<Uint8List?> photoBytes(int userId) async {
    final res = await _send('GET', '/users/$userId/photo');
    if (res.statusCode == 200) return res.bodyBytes;
    if (res.statusCode == 404) return null;
    throw ApiException(res.statusCode, _detail(res));
  }

  // ---------- Sync ----------

  Future<void> syncToday(int reels, double distanceCm) => _call(
        'PUT',
        '/sync/today',
        body: {
          'day': dateKey(DateTime.now()),
          'reels': reels,
          'distance_cm': distanceCm,
        },
      );

  // ---------- Friends ----------

  Future<List<dynamic>> friendsToday() async =>
      await _call('GET', '/friends/today') as List<dynamic>;

  Future<List<dynamic>> leaderboard() async => await _call(
      'GET', '/leaderboard?day=${dateKey(DateTime.now())}') as List<dynamic>;

  Future<List<dynamic>> searchUsers(String q) async => await _call(
      'GET', '/friends/search?q=${Uri.encodeQueryComponent(q)}') as List<dynamic>;

  Future<String> sendRequest(String username) async {
    final data = await _call('POST', '/friends/request',
        body: {'username': username}) as Map<String, dynamic>;
    return data['status'] as String; // "pending" or "accepted"
  }

  Future<List<dynamic>> incomingRequests() async =>
      await _call('GET', '/friends/requests') as List<dynamic>;

  Future<void> acceptRequest(int id) =>
      _call('POST', '/friends/requests/$id/accept');

  Future<void> removeFriend(int userId) => _call('DELETE', '/friends/$userId');

  // ---------- Plumbing ----------

  Future<http.Response> _raw(String method, String path, Object? body,
      {required bool auth}) {
    final uri = Uri.parse('$baseUrl$path');
    // Bytes go up as they are (photos); anything else is sent as JSON.
    final isBytes = body is Uint8List;
    final headers = {
      'Content-Type': isBytes ? 'image/jpeg' : 'application/json',
      if (auth && _access != null) 'Authorization': 'Bearer $_access',
    };
    final Object? b = body == null
        ? null
        : isBytes
            ? body
            : jsonEncode(body);
    switch (method) {
      case 'GET':
        return http.get(uri, headers: headers);
      case 'POST':
        return http.post(uri, headers: headers, body: b);
      case 'PUT':
        return http.put(uri, headers: headers, body: b);
      case 'DELETE':
        return http.delete(uri, headers: headers);
    }
    throw ArgumentError('Unknown method $method');
  }

  /// Sends a request, refreshing the login once if it has expired.
  /// Returns the response whatever its status; network problems throw.
  Future<http.Response> _send(String method, String path,
      {Object? body, bool auth = true}) async {
    try {
      var res = await _raw(method, path, body, auth: auth).timeout(_timeout);
      if (auth && res.statusCode == 401 && _refresh != null) {
        if (await _refreshTokens()) {
          res = await _raw(method, path, body, auth: auth).timeout(_timeout);
        }
      }
      return res;
    } on TimeoutException {
      throw ApiException(0, "Can't reach the server");
    } on SocketException {
      throw ApiException(0, "Can't reach the server");
    } on http.ClientException {
      throw ApiException(0, "Can't reach the server");
    }
  }

  Future<dynamic> _call(String method, String path,
      {Object? body, bool auth = true}) async {
    final res = await _send(method, path, body: body, auth: auth);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (res.body.isEmpty) return null;
      return jsonDecode(utf8.decode(res.bodyBytes));
    }
    throw ApiException(res.statusCode, _detail(res));
  }

  Future<bool> _refreshTokens() async {
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/auth/refresh'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'refresh_token': _refresh}),
          )
          .timeout(_timeout);
      if (res.statusCode == 200) {
        await _save(jsonDecode(res.body) as Map<String, dynamic>);
        return true;
      }
      if (res.statusCode == 401) await logout(); // refresh token dead
    } catch (_) {}
    return false;
  }

  String _detail(http.Response res) {
    try {
      final d = jsonDecode(utf8.decode(res.bodyBytes))['detail'];
      if (d is String) return d;
      if (d is List && d.isNotEmpty) {
        final m = (d.first as Map)['msg']?.toString() ?? 'Invalid input';
        return m.replaceFirst('Value error, ', '');
      }
    } catch (_) {}
    return 'Error ${res.statusCode}';
  }
}