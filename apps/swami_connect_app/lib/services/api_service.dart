import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

typedef JsonMap = Map<String, dynamic>;

class SwamiApiService {
  static const _keyBaseUrl = 'swami_api_base_url';
  static const _keyUserJson = 'swami_user_json';

  static String baseUrl = 'https://swami-connect.onrender.com/api/v1';
  static JsonMap? currentUser;

  static String get socketUrl => baseUrl.replaceAll(RegExp(r'/api/v1/?$'), '');
  static String? get userId => currentUser?['id']?.toString();
  static JsonMap? get swamiProfile =>
      currentUser?['swamiProfile'] is Map ? Map<String, dynamic>.from(currentUser!['swamiProfile'] as Map) : null;
  static String? get swamiId => swamiProfile?['id']?.toString();
  static String? get guruId => swamiProfile?['guruId']?.toString();
  static String get safetyPin => (currentUser?['safetyPinHash'] ?? '1234').toString();

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final savedUrl = prefs.getString(_keyBaseUrl);
    if (savedUrl != null && savedUrl.trim().startsWith('https://')) {
      baseUrl = savedUrl.trim();
    }
    final rawUser = prefs.getString(_keyUserJson);
    if (rawUser != null && rawUser.isNotEmpty) {
      try {
        currentUser = Map<String, dynamic>.from(jsonDecode(rawUser) as Map);
      } catch (_) {
        currentUser = null;
      }
    }
  }

  static Future<void> setBaseUrl(String url) async {
    final cleaned = url.trim().replaceAll(RegExp(r'/+$'), '');
    baseUrl = cleaned.endsWith('/api/v1') ? cleaned : '$cleaned/api/v1';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyBaseUrl, baseUrl);
  }

  static Future<void> saveUser(JsonMap user) async {
    currentUser = user;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyUserJson, jsonEncode(user));
  }

  static Future<void> logout() async {
    currentUser = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyUserJson);
  }

  static Map<String, String> _headers() => {
        'Content-Type': 'application/json',
        if (userId != null) 'x-user-id': userId!,
      };

  static dynamic _decode(http.Response res) {
    final body = res.body.isNotEmpty ? jsonDecode(res.body) : {};
    if (res.statusCode >= 200 && res.statusCode < 300) return body;
    final msg = body is Map && body['message'] != null
        ? body['message'].toString()
        : 'Server error (${res.statusCode})';
    throw Exception(msg);
  }

  static List<JsonMap> _toList(dynamic data) {
    if (data is! List) return <JsonMap>[];
    return data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  static Future<JsonMap> login(String mobile) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/auth/login'),
          headers: _headers(),
          body: jsonEncode({'mobile': mobile.trim()}),
        )
        .timeout(const Duration(seconds: 15));
    final data = Map<String, dynamic>.from(_decode(res) as Map);
    final user = Map<String, dynamic>.from(data['user'] as Map);
    await saveUser(user);
    return user;
  }

  static Future<JsonMap> registerSwami(JsonMap payload) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/auth/register-swami'),
          headers: _headers(),
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 25));
    final data = Map<String, dynamic>.from(_decode(res) as Map);
    final user = Map<String, dynamic>.from(data['user'] as Map);
    await saveUser(user);
    return user;
  }

  static Future<JsonMap> refreshMe() async {
    final res = await http
        .get(Uri.parse('$baseUrl/auth/me'), headers: _headers())
        .timeout(const Duration(seconds: 12));
    final data = Map<String, dynamic>.from(_decode(res) as Map);
    final user = Map<String, dynamic>.from(data['user'] as Map);
    await saveUser(user);
    return user;
  }

  static Future<List<JsonMap>> listGuruGroups() async {
    final res = await http
        .get(Uri.parse('$baseUrl/swamis/gurus'), headers: _headers())
        .timeout(const Duration(seconds: 12));
    return _toList(_decode(res));
  }
  static Future<List<dynamic>> listGurus() async {
    return await listGuruGroups();
  }

  static Future<JsonMap> sendTelemetry({
    required double latitude,
    required double longitude,
    required int batteryPercent,
    required bool isCharging,
    required bool isGpsOn,
  }) async {
    if (swamiId == null) return {'ok': false};
    final res = await http
        .post(
          Uri.parse('$baseUrl/swamis/telemetry'),
          headers: _headers(),
          body: jsonEncode({
            'swamiId': swamiId,
            'latitude': latitude,
            'longitude': longitude,
            'batteryPercent': batteryPercent,
            'isCharging': isCharging,
            'isGpsOn': isGpsOn,
          }),
        )
        .timeout(const Duration(seconds: 12));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  static Future<void> triggerAlert({
    required String type,
    required String message,
    double? latitude,
    double? longitude,
    int? batteryPercent,
  }) async {
    if (swamiId == null) return;
    await http
        .post(
          Uri.parse('$baseUrl/swamis/$swamiId/alert'),
          headers: _headers(),
          body: jsonEncode({
            'type': type,
            'message': message,
            if (latitude != null) 'latitude': latitude,
            if (longitude != null) 'longitude': longitude,
            if (batteryPercent != null) 'batteryPercent': batteryPercent,
          }),
        )
        .timeout(const Duration(seconds: 12));
  }

  static Future<void> setSleepGuard(bool armed) async {
    if (swamiId == null) return;
    final res = await http
        .patch(
          Uri.parse('$baseUrl/swamis/$swamiId/sleep-guard'),
          headers: _headers(),
          body: jsonEncode({'armed': armed}),
        )
        .timeout(const Duration(seconds: 12));
    _decode(res);
    if (currentUser?['swamiProfile'] is Map) {
      (currentUser!['swamiProfile'] as Map)['sleepGuardArmed'] = armed;
      await saveUser(currentUser!);
    }
  }

  static Future<List<JsonMap>> listEvents() async {
    final uri = guruId != null
        ? Uri.parse('$baseUrl/events?guruId=$guruId')
        : Uri.parse('$baseUrl/events');
    final res = await http.get(uri, headers: _headers()).timeout(const Duration(seconds: 12));
    return _toList(_decode(res));
  }

  static Future<List<JsonMap>> listChatGroups() async {
    final res = await http
        .get(Uri.parse('$baseUrl/chat/groups'), headers: _headers())
        .timeout(const Duration(seconds: 12));
    return _toList(_decode(res));
  }

  static Future<List<JsonMap>> listMessages(String groupId) async {
    final res = await http
        .get(Uri.parse('$baseUrl/chat/groups/$groupId/messages'), headers: _headers())
        .timeout(const Duration(seconds: 12));
    return _toList(_decode(res));
  }

  static Future<JsonMap> sendMessage(
    String groupId, {
    String msgType = 'TEXT',
    String? content,
    String? mediaUrl,
    double? latitude,
    double? longitude,
    String? placeLabel,
    int? liveDurationMins,
  }) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/chat/groups/$groupId/messages'),
          headers: _headers(),
          body: jsonEncode({
            'senderId': userId,
            'msgType': msgType,
            if (content != null) 'content': content,
            if (mediaUrl != null) 'mediaUrl': mediaUrl,
            if (latitude != null) 'latitude': latitude,
            if (longitude != null) 'longitude': longitude,
            if (placeLabel != null) 'placeLabel': placeLabel,
            if (liveDurationMins != null) 'liveDurationMins': liveDurationMins,
          }),
        )
        .timeout(const Duration(seconds: 20));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  static Future<List<JsonMap>> getActiveLiveLocations(String groupId) async {
    final res = await http
        .get(Uri.parse('$baseUrl/chat/groups/$groupId/live-locations'), headers: _headers())
        .timeout(const Duration(seconds: 12));
    return _toList(_decode(res));
  }

  static Future<void> updateLiveLocation(String shareId, double lat, double lng) async {
    await http
        .patch(
          Uri.parse('$baseUrl/chat/live-locations/$shareId'),
          headers: _headers(),
          body: jsonEncode({'latitude': lat, 'longitude': lng}),
        )
        .timeout(const Duration(seconds: 10));
  }

  static Future<void> stopLiveLocation(String shareId) async {
    await http
        .patch(Uri.parse('$baseUrl/chat/live-locations/$shareId/stop'), headers: _headers())
        .timeout(const Duration(seconds: 10));
  }

  static Future<JsonMap> updateProfile(JsonMap payload) async {
    final res = await http
        .patch(
          Uri.parse('$baseUrl/auth/profile'),
          headers: _headers(),
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 25));
    final data = Map<String, dynamic>.from(_decode(res) as Map);
    final user = Map<String, dynamic>.from(data['user'] as Map);
    await saveUser(user);
    return user;
  }
}