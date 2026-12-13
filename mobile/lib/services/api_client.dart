import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/sup_models.dart';

class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  static const String defaultServerUrl = 'https://rust-cord.onrender.com';
  String _baseUrl = defaultServerUrl;
  String _token = '';

  String get baseUrl => _baseUrl;
  String get token => _token;
  bool get hasToken => _token.isNotEmpty;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    var saved = prefs.getString('sup_server_url');
    if (prefs.getBool('sup_url_migrated_v2') != true) {
      if (saved == null || saved.isEmpty || saved.contains('10.0.2.2') || saved.contains('127.0.0.1') || saved.contains('192.168.')) {
        saved = defaultServerUrl;
        await prefs.setString('sup_server_url', defaultServerUrl);
      }
      await prefs.setBool('sup_url_migrated_v2', true);
    }
    _baseUrl = (saved == null || saved.isEmpty) ? defaultServerUrl : saved;
    _token = prefs.getString('sup_auth_token') ?? '';
  }

  Future<void> setServerUrl(String url) async {
    final clean = url.trim().replaceAll(RegExp(r'/+$'), '');
    _baseUrl = clean.isEmpty ? defaultServerUrl : clean;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('sup_server_url', _baseUrl);
  }

  Future<void> setToken(String token) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    if (token.isEmpty) {
      await prefs.remove('sup_auth_token');
    } else {
      await prefs.setString('sup_auth_token', token);
    }
  }

  Map<String, String> _headers({bool json = true}) {
    final h = <String, String>{
      'User-Agent': 'SupAndroidApp/1.0',
    };
    if (json) h['Content-Type'] = 'application/json';
    if (_token.isNotEmpty) h['Authorization'] = 'Bearer $_token';
    return h;
  }

  Future<Map<String, dynamic>> _request(String method, String path, {Map<String, dynamic>? body}) async {
    final uri = Uri.parse('$_baseUrl$path');
    late http.Response res;
    if (method == 'GET') {
      res = await http.get(uri, headers: _headers()).timeout(const Duration(seconds: 45));
    } else if (method == 'POST') {
      res = await http.post(uri, headers: _headers(), body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 45));
    } else if (method == 'PATCH') {
      res = await http.patch(uri, headers: _headers(), body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 45));
    } else if (method == 'DELETE') {
      res = await http.delete(uri, headers: _headers()).timeout(const Duration(seconds: 45));
    } else {
      throw Exception('Unsupported method');
    }

    final decoded = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    if (res.statusCode >= 400) {
      throw Exception(decoded['error']?.toString() ?? 'خطأ في الاتصال (${res.statusCode})');
    }
    return decoded;
  }

  Future<Map<String, dynamic>> pingServer() => _request('GET', '/api/health');

  Future<SupUser> login(String username, String password) async {
    final res = await _request('POST', '/api/auth/login', body: {
      'username': username.trim(),
      'password': password,
    });
    await setToken(res['token'].toString());
    return SupUser.fromJson(Map<String, dynamic>.from(res['user'] as Map));
  }

  Future<SupUser> register(String username, String password, String displayName) async {
    final res = await _request('POST', '/api/auth/register', body: {
      'username': username.trim(),
      'password': password,
      'displayName': displayName.trim(),
    });
    await setToken(res['token'].toString());
    return SupUser.fromJson(Map<String, dynamic>.from(res['user'] as Map));
  }

  Future<({SupUser user, List<SupTemplate> templates, String shareUrl})> getMe() async {
    final res = await _request('GET', '/api/me');
    final user = SupUser.fromJson(Map<String, dynamic>.from(res['user'] as Map));
    final templates = ((res['templates'] as List?) ?? [])
        .map((e) => SupTemplate.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final shareUrl = res['shareUrl']?.toString() ?? '$_baseUrl/u/${user.username}';
    return (user: user, templates: templates, shareUrl: shareUrl);
  }

  Future<SupUser> updateMe(Map<String, dynamic> patch) async {
    final res = await _request('PATCH', '/api/me', body: patch);
    return SupUser.fromJson(Map<String, dynamic>.from(res['user'] as Map));
  }

  Future<SupUser> uploadImage(File file, String kind) async {
    final req = http.MultipartRequest('POST', Uri.parse('$_baseUrl/api/me/upload'));
    req.headers['Authorization'] = 'Bearer $_token';
    req.fields['kind'] = kind;
    req.files.add(await http.MultipartFile.fromPath('image', file.path));
    final streamed = await req.send().timeout(const Duration(seconds: 20));
    final body = await streamed.stream.bytesToString();
    final decoded = jsonDecode(body) as Map<String, dynamic>;
    if (streamed.statusCode >= 400) {
      throw Exception(decoded['error']?.toString() ?? 'فشل رفع الصورة');
    }
    return SupUser.fromJson(Map<String, dynamic>.from(decoded['user'] as Map));
  }

  Future<void> deleteAccount() async {
    await _request('DELETE', '/api/me');
    await setToken('');
  }

  Future<void> registerFcmToken(String fcmToken) async {
    if (_token.isEmpty || fcmToken.isEmpty) return;
    try {
      await _request('POST', '/api/me/fcm-token', body: {'token': fcmToken});
    } catch (_) {}
  }

  Future<List<SupMessage>> getMessages() async {
    final res = await _request('GET', '/api/messages');
    return ((res['messages'] as List?) ?? [])
        .map((e) => SupMessage.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> markRead(String id) async {
    await _request('POST', '/api/messages/$id/read');
  }

  Future<SupMessage> fetchHints(String id) async {
    final res = await _request('POST', '/api/messages/$id/hints');
    return SupMessage.fromJson(Map<String, dynamic>.from(res['message'] as Map));
  }

  Future<void> deleteMessage(String id) async {
    await _request('DELETE', '/api/messages/$id');
  }

  Future<void> reportMessage(String id, String reason) async {
    await _request('POST', '/api/messages/$id/report', body: {'reason': reason});
  }

  Future<void> blockSender(String id) async {
    await _request('POST', '/api/messages/$id/block-sender');
  }

  Future<List<SupView>> getViews() async {
    final res = await _request('GET', '/api/views');
    return ((res['views'] as List?) ?? [])
        .map((e) => SupView.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  // ==================== Admin Endpoints ====================

  Future<Map<String, dynamic>> adminOverview() => _request('GET', '/api/admin/overview');

  Future<List<SupUser>> adminUsers() async {
    final res = await _request('GET', '/api/admin/users');
    return ((res['users'] as List?) ?? [])
        .map((e) => SupUser.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> adminUpdateUser(String username, Map<String, dynamic> patch) async {
    await _request('PATCH', '/api/admin/users/$username', body: patch);
  }

  Future<void> adminDeleteUser(String username) async {
    await _request('DELETE', '/api/admin/users/$username');
  }

  Future<List<SupMessage>> adminMessages() async {
    final res = await _request('GET', '/api/admin/messages');
    return ((res['messages'] as List?) ?? [])
        .map((e) => SupMessage.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> adminDeleteMessage(String id) async {
    await _request('DELETE', '/api/admin/messages/$id');
  }

  Future<List<Map<String, dynamic>>> adminReports() async {
    final res = await _request('GET', '/api/admin/reports');
    return ((res['reports'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<void> adminResolveReport(String id, String status) async {
    await _request('PATCH', '/api/admin/reports/$id', body: {'status': status});
  }

  Future<void> adminUpdateConfig(Map<String, dynamic> patch) async {
    await _request('PATCH', '/api/admin/config', body: patch);
  }

  Future<void> adminSetSenderAlias({String? senderToken, String? ipHash, required String alias}) async {
    await _request('PATCH', '/api/admin/sender-alias', body: {
      'senderToken': senderToken ?? '',
      'ipHash': ipHash ?? '',
      'alias': alias,
    });
  }

  Future<int> adminBroadcast(String body, {String? targetUsername}) async {
    final res = await _request('POST', '/api/admin/broadcast', body: {
      'body': body,
      if (targetUsername != null && targetUsername.isNotEmpty) 'targetUsername': targetUsername,
    });
    return (res['sentCount'] as num?)?.toInt() ?? 0;
  }
}
