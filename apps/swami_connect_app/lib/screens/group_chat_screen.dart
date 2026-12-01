import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import '../services/socket_service.dart';
import '../services/telemetry_service.dart';
import '../theme/swami_theme.dart';

class GroupChatScreen extends StatefulWidget {
  final Map<String, dynamic> group;
  const GroupChatScreen({super.key, required this.group});

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen> {
  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _picker = ImagePicker();

  List<Map<String, dynamic>> _messages = [];
  List<Map<String, dynamic>> _liveShares = [];
  bool _loading = true;
  String? _myActiveShareId;
  Timer? _liveShareTimer;
  StreamSubscription? _chatSub;
  StreamSubscription? _liveSub;

  String get _groupId => widget.group['id'].toString();

  @override
  void initState() {
    super.initState();
    SwamiSocketService.activeChatGroupId = _groupId;
    SwamiSocketService.joinGroup(_groupId);
    _chatSub = SwamiSocketService.chatStream.listen((msg) {
      if (msg['groupId']?.toString() == _groupId && mounted) {
        final exists = _messages.any((m) => m['id'] == msg['id']);
        if (!exists) {
          setState(() => _messages.add(msg));
          _scrollToBottom();
        }
        _loadLiveShares();
      }
    });
    _liveSub = SwamiSocketService.liveLocationStream.listen((data) {
      if (data['groupId']?.toString() == _groupId && mounted) {
        _loadLiveShares();
      }
    });
    _loadData();
  }

  @override
  void dispose() {
    if (SwamiSocketService.activeChatGroupId == _groupId) SwamiSocketService.activeChatGroupId = null;
    _chatSub?.cancel();
    _liveSub?.cancel();
    _liveShareTimer?.cancel();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final msgs = await SwamiApiService.listMessages(_groupId);
      final live = await SwamiApiService.getActiveLiveLocations(_groupId);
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

  Future<void> _loadLiveShares() async {
    try {
      final live = await SwamiApiService.getActiveLiveLocations(_groupId);
      if (mounted) setState(() => _liveShares = live);
    } catch (_) {}
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent + 80,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendText() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    _msgCtrl.clear();
    try {
      await SwamiApiService.sendMessage(_groupId, msgType: 'TEXT', content: text);
    } catch (e) {
      _toast('Send failed: $e');
    }
  }

  Future<void> _sendPhoto() async {
    final file = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 900, imageQuality: 70);
    if (file == null) return;
    final b64 = 'data:image/jpeg;base64,${base64Encode(await file.readAsBytes())}';
    try {
      await SwamiApiService.sendMessage(_groupId, msgType: 'IMAGE', mediaUrl: b64, content: 'Photo');
    } catch (e) {
      _toast('Photo upload failed: $e');
    }
  }

  Future<void> _sendCurrentLocation() async {
    final labelCtrl = TextEditingController(text: 'Pooja / Bhajana Venue');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send Current Location'),
        content: TextField(
          controller: labelCtrl,
          decoration: const InputDecoration(labelText: 'Place / Pooja Note'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Send Pin')),
        ],
      ),
    );
    if (ok != true) return;

    final pos = await SwamiTelemetryService.getCurrentPositionSafe();
    if (pos == null) {
      _toast('Enable GPS to share your current location');
      return;
    }

    await SwamiApiService.sendMessage(
      _groupId,
      msgType: 'CURRENT_LOCATION',
      latitude: pos.latitude,
      longitude: pos.longitude,
      placeLabel: labelCtrl.text.trim(),
      content: 'Shared Current Location: ${labelCtrl.text.trim()}',
    );
  }

  Future<void> _startLiveLocation() async {
    int selectedMins = 60;
    final labelCtrl = TextEditingController(text: 'Traveling for Pooja');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Share Live Location'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(labelText: 'Note (e.g. Going to Padi Pooja)'),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [15, 60, 480].map((m) {
                  final label = m == 15 ? '15 min' : (m == 60 ? '1 hour' : '8 hours');
                  return ChoiceChip(
                    label: Text(label),
                    selected: selectedMins == m,
                    onSelected: (_) => setDlg(() => selectedMins = m),
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Start Live')),
          ],
        ),
      ),
    );
    if (ok != true) return;

    final pos = await SwamiTelemetryService.getCurrentPositionSafe();
    if (pos == null) {
      _toast('Enable GPS to share Live Location');
      return;
    }

    final sent = await SwamiApiService.sendMessage(
      _groupId,
      msgType: 'LIVE_LOCATION',
      latitude: pos.latitude,
      longitude: pos.longitude,
      placeLabel: labelCtrl.text.trim(),
      content: 'Live Location ($selectedMins mins) • ${labelCtrl.text.trim()}',
      liveDurationMins: selectedMins,
    );

    final shareId = sent['liveShare']?['id']?.toString();
    if (shareId != null) {
      setState(() => _myActiveShareId = shareId);
      if (SwamiSocketService.activeChatGroupId == _groupId) SwamiSocketService.activeChatGroupId = null;
    _chatSub?.cancel();
    _liveSub?.cancel();
    _liveShareTimer?.cancel();
      _liveShareTimer = Timer.periodic(const Duration(seconds: 10), (_) async {
        final p = await SwamiTelemetryService.getCurrentPositionSafe();
        if (p != null && _myActiveShareId != null) {
          await SwamiApiService.updateLiveLocation(_myActiveShareId!, p.latitude, p.longitude);
        }
      });
    }
  }

  Future<void> _stopLiveLocation() async {
    if (_myActiveShareId == null) return;
    if (SwamiSocketService.activeChatGroupId == _groupId) SwamiSocketService.activeChatGroupId = null;
    _chatSub?.cancel();
    _liveSub?.cancel();
    _liveShareTimer?.cancel();
    await SwamiApiService.stopLiveLocation(_myActiveShareId!);
    setState(() => _myActiveShareId = null);
    _loadLiveShares();
    _toast('Live location sharing stopped');
  }

  void _openAttachSheet() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            runSpacing: 8,
            children: [
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: SwamiColors.saffron,
                  child: Icon(Icons.photo, color: Colors.white),
                ),
                title: const Text('Send Photo'),
                subtitle: const Text('Share Pooja or Bhajana photo'),
                onTap: () {
                  Navigator.pop(ctx);
                  _sendPhoto();
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: SwamiColors.safeGreen,
                  child: Icon(Icons.location_on, color: Colors.white),
                ),
                title: const Text('Send Current Location'),
                subtitle: const Text('Pin exact Pooja venue for other Swamis'),
                onTap: () {
                  Navigator.pop(ctx);
                  _sendCurrentLocation();
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Colors.blue,
                  child: Icon(Icons.share_location, color: Colors.white),
                ),
                title: const Text('Share Live Location'),
                subtitle: const Text('Real-time moving pin while traveling (15m / 1h / 8h)'),
                onTap: () {
                  Navigator.pop(ctx);
                  _startLiveLocation();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openMapModal(double lat, double lng, String title, {bool showAllLive = false}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.72,
        child: Column(
          children: [
            ListTile(
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}'),
              trailing: ElevatedButton.icon(
                onPressed: () {
                  launchUrl(
                    Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng'),
                    mode: LaunchMode.externalApplication,
                  );
                },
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
                    userAgentPackageName: 'com.swamiconnect.swami_connect_app',
                  ),
                  MarkerLayer(
                    markers: showAllLive && _liveShares.isNotEmpty
                        ? _liveShares.map((s) {
                            final sLat = (s['latitude'] as num).toDouble();
                            final sLng = (s['longitude'] as num).toDouble();
                            final name = s['user']?['fullName']?.toString() ?? 'Swami';
                            return Marker(
                              point: LatLng(sLat, sLng),
                              width: 110,
                              height: 60,
                              child: Column(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: SwamiColors.ink,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: Colors.white, fontSize: 10),
                                    ),
                                  ),
                                  const Icon(Icons.location_pin, color: SwamiColors.saffron, size: 32),
                                ],
                              ),
                            );
                          }).toList()
                        : [
                            Marker(
                              point: LatLng(lat, lng),
                              width: 44,
                              height: 44,
                              child: const Icon(Icons.location_pin, color: SwamiColors.saffron, size: 40),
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

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.group['name']?.toString() ?? 'Group Chat', style: const TextStyle(fontSize: 16)),
            Text(
              _liveShares.isNotEmpty
                  ? '${_liveShares.length} Swami(s) sharing Live Location'
                  : 'Swami Connect Community',
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          if (_liveShares.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.map_outlined, color: SwamiColors.gold),
              tooltip: 'View Live Locations',
              onPressed: () {
                final first = _liveShares.first;
                _openMapModal(
                  (first['latitude'] as num).toDouble(),
                  (first['longitude'] as num).toDouble(),
                  'Active Group Live Locations',
                  showAllLive: true,
                );
              },
            ),
        ],
      ),
      body: Column(
        children: [
          if (_myActiveShareId != null)
            Container(
              color: Colors.blue.shade50,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  const Icon(Icons.share_location, color: Colors.blue, size: 20),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'You are sharing your Live Location in this group',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: _stopLiveLocation,
                    child: const Text('STOP', style: TextStyle(color: SwamiColors.danger, fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),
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
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              color: Colors.white,
              child: Row(
                children: [
                  IconButton(
                    onPressed: _openAttachSheet,
                    icon: const Icon(Icons.add_circle, color: SwamiColors.saffron, size: 30),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      decoration: const InputDecoration(
                        hintText: 'Message Swamis...',
                        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      ),
                      onSubmitted: (_) => _sendText(),
                    ),
                  ),
                  const SizedBox(width: 6),
                  CircleAvatar(
                    backgroundColor: SwamiColors.saffron,
                    child: IconButton(
                      onPressed: _sendText,
                      icon: const Icon(Icons.send, color: Colors.white, size: 20),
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

  Widget _buildBubble(Map<String, dynamic> msg) {
    final isMe = msg['senderId']?.toString() == SwamiApiService.userId;
    final senderName = msg['sender']?['fullName']?.toString() ?? 'Swami';
    final msgType = msg['msgType']?.toString() ?? 'TEXT';
    final createdAt = DateTime.tryParse(msg['createdAt']?.toString() ?? '')?.toLocal();
    final timeStr = createdAt != null ? DateFormat('hh:mm a').format(createdAt) : '';

    return Align(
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
            if (!isMe)
              Text(
                senderName,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: SwamiColors.deepSaffron,
                ),
              ),
            if (msgType == 'IMAGE' && msg['mediaUrl'] != null) ...[
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.memory(
                  base64Decode(msg['mediaUrl'].toString().split(',').last),
                  height: 170,
                  width: 220,
                  fit: BoxFit.cover,
                ),
              ),
            ] else if (msgType == 'CURRENT_LOCATION' || msgType == 'LIVE_LOCATION') ...[
              const SizedBox(height: 4),
              InkWell(
                onTap: () {
                  final lat = (msg['latitude'] as num?)?.toDouble();
                  final lng = (msg['longitude'] as num?)?.toDouble();
                  if (lat != null && lng != null) {
                    _openMapModal(
                      lat,
                      lng,
                      msg['placeLabel']?.toString() ?? 'Shared Location',
                      showAllLive: msgType == 'LIVE_LOCATION',
                    );
                  }
                },
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: msgType == 'LIVE_LOCATION' ? Colors.blue.shade50 : Colors.green.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        msgType == 'LIVE_LOCATION' ? Icons.share_location : Icons.location_pin,
                        color: msgType == 'LIVE_LOCATION' ? Colors.blue : SwamiColors.safeGreen,
                        size: 28,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              msgType == 'LIVE_LOCATION' ? 'LIVE LOCATION' : 'CURRENT LOCATION',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11),
                            ),
                            Text(
                              msg['placeLabel']?.toString() ?? 'Tap to view map & navigate',
                              style: const TextStyle(fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ] else ...[
              Text(msg['content']?.toString() ?? '', style: const TextStyle(fontSize: 14)),
            ],
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.bottomRight,
              child: Text(timeStr, style: const TextStyle(fontSize: 10, color: SwamiColors.muted)),
            ),
          ],
        ),
      ),
    );
  }
}