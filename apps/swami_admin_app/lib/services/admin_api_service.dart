import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

typedef JsonMap = Map<String, dynamic>;

class AdminApiService {
  static const _keyBaseUrl = 'swami_admin_base_url';
  static const _keyUserJson = 'swami_admin_user_json';

  static String baseUrl = 'https://swami-connect.onrender.com/api/v1';
  static JsonMap? currentUser;

  static String get socketUrl => baseUrl.replaceAll(RegExp(r'/api/v1/?$'), '');
  static String? get userId => currentUser?['id']?.toString();
  static String get role => (currentUser?['role'] ?? 'ADMIN').toString();
  static bool get isAdmin => role == 'ADMIN';

  static String? get managedGuruId {
    final gurus = currentUser?['managedGurus'];
    if (gurus is List && gurus.isNotEmpty && gurus.first is Map) {
      return (gurus.first as Map)['id']?.toString();
    }
    return null;
  }

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final savedUrl = prefs.getString(_keyBaseUrl);
    if (savedUrl != null && savedUrl.trim().startsWith('https://')) {
      baseUrl = savedUrl.trim();
    }
    final raw = prefs.getString(_keyUserJson);
    if (raw != null && raw.isNotEmpty) {
      try {
        currentUser = Map<String, dynamic>.from(jsonDecode(raw) as Map);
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
    final uRole = (user['role'] ?? '').toString();
    if (uRole != 'ADMIN' && uRole != 'GURU') {
      throw Exception('Only Admin or Guru accounts can sign in here.');
    }
    await saveUser(user);
    return user;
  }

  static Future<List<JsonMap>> listGuruGroups() async {
    final res = await http
        .get(Uri.parse('$baseUrl/swamis/gurus'), headers: _headers())
        .timeout(const Duration(seconds: 12));
    return _toList(_decode(res));
  }

  static Future<JsonMap> createGuruGroup({
    required String guruName,
    required String guruMobile,
    required String batchName,
    String? templeLocation,
  }) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/swamis/gurus'),
          headers: _headers(),
          body: jsonEncode({
            'guruName': guruName,
            'guruMobile': guruMobile,
            'batchName': batchName,
            if (templeLocation != null) 'templeLocation': templeLocation,
          }),
        )
        .timeout(const Duration(seconds: 15));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  static Future<List<JsonMap>> listSwamis({String? guruId}) async {
    final effectiveGuru = guruId ?? (!isAdmin ? managedGuruId : null);
    final uri = effectiveGuru != null
        ? Uri.parse('$baseUrl/swamis?guruId=$effectiveGuru')
        : Uri.parse('$baseUrl/swamis');
    final res = await http.get(uri, headers: _headers()).timeout(const Duration(seconds: 12));
    return _toList(_decode(res));
  }

  static Future<void> setTravelPass(String swamiId, int hours) async {
    final res = await http
        .patch(
          Uri.parse('$baseUrl/swamis/$swamiId/travel-pass'),
          headers: _headers(),
          body: jsonEncode({'hours': hours}),
        )
        .timeout(const Duration(seconds: 12));
    _decode(res);
  }

  static Future<List<JsonMap>> listSafeZones() async {
    final uri = !isAdmin && managedGuruId != null
        ? Uri.parse('$baseUrl/safe-zones?guruId=$managedGuruId')
        : Uri.parse('$baseUrl/safe-zones');
    final res = await http.get(uri, headers: _headers()).timeout(const Duration(seconds: 12));
    return _toList(_decode(res));
  }

  static Future<JsonMap> createSafeZone({
    required String zoneName,
    required double centerLat,
    required double centerLng,
    required int radiusMeters,
    String activeFrom = '22:00',
    String activeTo = '04:30',
    String? guruId,
  }) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/safe-zones'),
          headers: _headers(),
          body: jsonEncode({
            'zoneName': zoneName,
            'centerLat': centerLat,
            'centerLng': centerLng,
            'radiusMeters': radiusMeters,
            'activeFrom': activeFrom,
            'activeTo': activeTo,
            'isArmed': true,
            if (guruId != null) 'guruId': guruId,
          }),
        )
        .timeout(const Duration(seconds: 15));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  static Future<void> toggleSafeZone(String zoneId, bool isArmed) async {
    final res = await http
        .patch(
          Uri.parse('$baseUrl/safe-zones/$zoneId/arm'),
          headers: _headers(),
          body: jsonEncode({'isArmed': isArmed}),
        )
        .timeout(const Duration(seconds: 12));
    _decode(res);
  }

  static Future<List<JsonMap>> listAlerts() async {
    final res = await http
        .get(Uri.parse('$baseUrl/safe-zones/alerts'), headers: _headers())
        .timeout(const Duration(seconds: 12));
    return _toList(_decode(res));
  }

  static Future<void> resolveAlert(String alertId) async {
    final res = await http
        .patch(
          Uri.parse('$baseUrl/safe-zones/alerts/$alertId/resolve'),
          headers: _headers(),
        )
        .timeout(const Duration(seconds: 12));
    _decode(res);
  }

  static Future<void> ringRemoteSiren(String swamiId, {String? reason}) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/safe-zones/remote-siren/$swamiId'),
          headers: _headers(),
          body: jsonEncode({
            'reason': reason ?? 'Admin triggered Anti-Theft Siren from Control Center',
          }),
        )
        .timeout(const Duration(seconds: 12));
    _decode(res);
  }

  static Future<List<JsonMap>> listEvents() async {
    final res = await http
        .get(Uri.parse('$baseUrl/events'), headers: _headers())
        .timeout(const Duration(seconds: 12));
    return _toList(_decode(res));
  }

  static Future<JsonMap> createEvent(JsonMap payload) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/events'),
          headers: _headers(),
          body: jsonEncode({
            ...payload,
            if (userId != null) 'createdById': userId,
          }),
        )
        .timeout(const Duration(seconds: 15));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  static Future<void> sendEventReminderNow(String eventId) async {
    final res = await http
        .post(Uri.parse('$baseUrl/events/$eventId/remind-now'), headers: _headers())
        .timeout(const Duration(seconds: 12));
    _decode(res);
  }

  static Future<void> deleteEvent(String eventId) async {
    final res = await http
        .delete(Uri.parse('$baseUrl/events/$eventId'), headers: _headers())
        .timeout(const Duration(seconds: 12));
    _decode(res);
  }

  static Future<List<JsonMap>> listChatGroups() async {
    final res = await http
        .get(Uri.parse('$baseUrl/chat/groups'), headers: _headers())
        .timeout(const Duration(seconds: 12));
    return _toList(_decode(res));
  }

  static Future<JsonMap> createCustomGroup(String name, {String? guruId}) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/chat/groups'),
          headers: _headers(),
          body: jsonEncode({'name': name, if (guruId != null) 'guruId': guruId}),
        )
        .timeout(const Duration(seconds: 12));
    return Map<String, dynamic>.from(_decode(res) as Map);
  }

  static Future<void> updateGroupSettings(String groupId, {bool? adminOnlyMode}) async {
    final res = await http
        .patch(
          Uri.parse('$baseUrl/chat/groups/$groupId/settings'),
          headers: _headers(),
          body: jsonEncode({
            if (adminOnlyMode != null) 'adminOnlyMode': adminOnlyMode,
          }),
        )
        .timeout(const Duration(seconds: 12));
    _decode(res);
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

  static Future<void> deleteMessage(String messageId) async {
    await http
        .delete(Uri.parse('$baseUrl/chat/messages/$messageId'), headers: _headers())
        .timeout(const Duration(seconds: 10));
  }
}