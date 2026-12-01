import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/admin_api_service.dart';
import '../services/admin_socket_service.dart';
import '../theme/admin_theme.dart';

class AdminChatScreen extends StatefulWidget {
  final JsonMap group;
  const AdminChatScreen({super.key, required this.group});

  @override
  State<AdminChatScreen> createState() => _AdminChatScreenState();
}

class _AdminChatScreenState extends State<AdminChatScreen> {
  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _picker = ImagePicker();

  List<JsonMap> _messages = [];
  List<JsonMap> _liveShares = [];
  bool _adminOnly = false;
  bool _loading = true;
  StreamSubscription? _chatSub;
  StreamSubscription? _liveSub;

  String get _groupId => widget.group['id'].toString();

  @override
  void initState() {
    super.initState();
    _adminOnly = widget.group['adminOnlyMode'] == true;
    AdminSocketService.activeChatGroupId = _groupId;
    AdminSocketService.joinGroup(_groupId);
    _chatSub = AdminSocketService.chatStream.listen((msg) {
      if (msg['groupId']?.toString() == _groupId && mounted) {
        if (!_messages.any((m) => m['id'] == msg['id'])) {
          setState(() => _messages.add(msg));
          _scrollToBottom();
        }
        _loadLive();
      }
    });
    _liveSub = AdminSocketService.liveLocationStream.listen((data) {
      if (data['groupId']?.toString() == _groupId && mounted) _loadLive();
    });
    _load();
  }

  @override
  void dispose() {
    if (AdminSocketService.activeChatGroupId == _groupId) AdminSocketService.activeChatGroupId = null;
    _chatSub?.cancel();
    _liveSub?.cancel();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final msgs = await AdminApiService.listMessages(_groupId);
      final live = await AdminApiService.getActiveLiveLocations(_groupId);
      if (!mounted) return;
      setState(() {
        _messages = msgs;
        _liveShares = live;
        _loading = false;
      });
      _scrollToBottom();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadLive() async {
    try {
      final live = await AdminApiService.getActiveLiveLocations(_groupId);
      if (mounted) setState(() => _liveShares = live);
    } catch (_) {}
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent + 80,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendText() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    _msgCtrl.clear();
    await AdminApiService.sendMessage(_groupId, msgType: 'TEXT', content: text);
  }

  Future<void> _sendPhoto() async {
    final f = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 900, imageQuality: 70);
    if (f == null) return;
    final b64 = 'data:image/jpeg;base64,${base64Encode(await f.readAsBytes())}';
    await AdminApiService.sendMessage(_groupId, msgType: 'IMAGE', mediaUrl: b64, content: 'Photo');
  }

  Future<void> _sendVenuePin() async {
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return;
    final pos = await Geolocator.getCurrentPosition();
    await AdminApiService.sendMessage(
      _groupId,
      msgType: 'CURRENT_LOCATION',
      latitude: pos.latitude,
      longitude: pos.longitude,
      placeLabel: 'Pooja / Sannidhanam Pin (Admin)',
      content: 'Admin shared Pooja / Sannidhanam Location',
    );
  }

  void _openLiveMap(double lat, double lng, String title, {bool allLive = false}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.72,
        child: Column(
          children: [
            ListTile(
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
              trailing: ElevatedButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng'),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.navigation, size: 16),
                label: const Text('Navigate'),
              ),
            ),
            Expanded(
              child: FlutterMap(
                options: MapOptions(initialCenter: LatLng(lat, lng), initialZoom: 15),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.swamiconnect.swami_admin_app',
                  ),
                  MarkerLayer(
                    markers: allLive && _liveShares.isNotEmpty
                        ? _liveShares.map((s) {
                            final sLat = (s['latitude'] as num).toDouble();
                            final sLng = (s['longitude'] as num).toDouble();
                            return Marker(
                              point: LatLng(sLat, sLng),
                              width: 110,
                              height: 58,
                              child: Column(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: AdminColors.ink,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      s['user']?['fullName']?.toString() ?? 'Swami',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: Colors.white, fontSize: 10),
                                    ),
                                  ),
                                  const Icon(Icons.location_pin, color: AdminColors.saffron, size: 30),
                                ],
                              ),
                            );
                          }).toList()
                        : [
                            Marker(
                              point: LatLng(lat, lng),
                              width: 44,
                              height: 44,
                              child: const Icon(Icons.location_pin, color: AdminColors.saffron, size: 40),
                            ),
                          ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.group['name']?.toString() ?? 'Group', style: const TextStyle(fontSize: 16)),
            Text(
              _adminOnly ? 'Announcement Mode (Admin/Guru Only)' : 'All Swamis can message',
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          if (_liveShares.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.share_location, color: AdminColors.gold),
              tooltip: 'View Swami Live Locations',
              onPressed: () {
                final f = _liveShares.first;
                _openLiveMap(
                  (f['latitude'] as num).toDouble(),
                  (f['longitude'] as num).toDouble(),
                  'Active Group Live Locations',
                  allLive: true,
                );
              },
            ),
          IconButton(
            icon: Icon(_adminOnly ? Icons.lock : Icons.lock_open),
            tooltip: 'Toggle Admin-Only Mode',
            onPressed: () async {
              final next = !_adminOnly;
              await AdminApiService.updateGroupSettings(_groupId, adminOnlyMode: next);
              setState(() => _adminOnly = next);
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.all(12),
                    itemCount: _messages.length,
                    itemBuilder: (_, idx) => _buildBubble(_messages[idx]),
                  ),
          ),
          SafeArea(
            child: Container(
              padding: const EdgeInsets.all(8),
              color: Colors.white,
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.photo, color: AdminColors.saffron),
                    onPressed: _sendPhoto,
                  ),
                  IconButton(
                    icon: const Icon(Icons.location_on, color: AdminColors.safeGreen),
                    onPressed: _sendVenuePin,
                  ),
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      decoration: const InputDecoration(
                        hintText: 'Send Admin / Guru update...',
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      onSubmitted: (_) => _sendText(),
                    ),
                  ),
                  const SizedBox(width: 6),
                  CircleAvatar(
                    backgroundColor: AdminColors.saffron,
                    child: IconButton(
                      icon: const Icon(Icons.send, color: Colors.white, size: 18),
                      onPressed: _sendText,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBubble(JsonMap msg) {
    final isMe = msg['senderId']?.toString() == AdminApiService.userId;
    final sender = msg['sender']?['fullName']?.toString() ?? 'Swami';
    final type = msg['msgType']?.toString() ?? 'TEXT';
    final dt = DateTime.tryParse(msg['createdAt']?.toString() ?? '')?.toLocal();
    final timeStr = dt != null ? DateFormat('hh:mm a').format(dt) : '';

    return GestureDetector(
      onLongPress: () async {
        await AdminApiService.deleteMessage(msg['id'].toString());
        _load();
      },
      child: Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.all(10),
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
          decoration: BoxDecoration(
            color: isMe ? const Color(0xFFEEEBFF) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.black12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                sender,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AdminColors.deepSaffron,
                ),
              ),
              if (type == 'IMAGE' && msg['mediaUrl'] != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    base64Decode(msg['mediaUrl'].toString().split(',').last),
                    height: 160,
                    width: 210,
                    fit: BoxFit.cover,
                  ),
                )
              else if (type == 'CURRENT_LOCATION' || type == 'LIVE_LOCATION')
                InkWell(
                  onTap: () {
                    final lat = (msg['latitude'] as num?)?.toDouble();
                    final lng = (msg['longitude'] as num?)?.toDouble();
                    if (lat != null && lng != null) {
                      _openLiveMap(
                        lat,
                        lng,
                        msg['placeLabel']?.toString() ?? 'Swami Location',
                        allLive: type == 'LIVE_LOCATION',
                      );
                    }
                  },
                  child: Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: type == 'LIVE_LOCATION' ? Colors.blue.shade50 : Colors.green.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          type == 'LIVE_LOCATION' ? Icons.share_location : Icons.location_pin,
                          color: type == 'LIVE_LOCATION' ? Colors.blue : AdminColors.safeGreen,
                        ),
                        const SizedBox(width: 6),
                        Flexible(child: Text(msg['placeLabel']?.toString() ?? 'Tap to view map')),
                      ],
                    ),
                  ),
                )
              else
                Text(msg['content']?.toString() ?? ''),
              const SizedBox(height: 3),
              Align(
                alignment: Alignment.bottomRight,
                child: Text(timeStr, style: const TextStyle(fontSize: 10, color: AdminColors.muted)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}