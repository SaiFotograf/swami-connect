import 'package:path_provider/path_provider.dart';
import 'dart:io';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/admin_api_service.dart';
import '../services/admin_socket_service.dart';
import '../services/admin_notification_service.dart';
import '../theme/admin_theme.dart';
import 'admin_chat_screen.dart';
import 'admin_login_screen.dart';

class AdminHomeShell extends StatefulWidget {
  const AdminHomeShell({super.key});

  @override
  State<AdminHomeShell> createState() => _AdminHomeShellState();
}

class _AdminHomeShellState extends State<AdminHomeShell> with WidgetsBindingObserver {
  int _tab = 0;
  DateTime? _lastBackPressed;

  void _handleRootBack() {
    if (_tab != 0) {
      HapticFeedback.selectionClick();
      setState(() => _tab = 0);
      return;
    }
    final now = DateTime.now();
    if (_lastBackPressed == null || now.difference(_lastBackPressed!) > const Duration(seconds: 2)) {
      _lastBackPressed = now;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Press back again to exit'),
            duration: Duration(seconds: 2),
          ),
        );
      return;
    }
    SystemNavigator.pop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _chatNotifSub = AdminSocketService.chatStream.listen((msg) {
      if (msg['senderId']?.toString() == AdminApiService.userId) return;
      if (AdminSocketService.activeChatGroupId == msg['groupId']?.toString()) return;
      final grp = (msg['groupName'] ?? 'Swami Group').toString();
      
      AdminNotificationService.showNotification(
        channelId: 'admin_chat_v1',
        channelName: 'Swami Group Chat',
        title: grp,
        body: ': ',
      );
      if (mounted) setState(() => _unreadChatCount++);
    });
    AdminSocketService.connect();
      _loadAll();
    }
  }
  final MapController _mapCtrl = MapController();
  final _searchCtrl = TextEditingController();

  List<JsonMap> _gurus = [];
  List<JsonMap> _swamis = [];
  List<JsonMap> _safeZones = [];
  List<JsonMap> _alerts = [];
  List<JsonMap> _events = [];
  List<JsonMap> _groups = [];

  String? _filterGuruId;
  JsonMap? _urgentBannerAlert;
  Timer? _pollTimer;
  StreamSubscription? _chatNotifSub;
  int _unreadChatCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AdminSocketService.onTelemetry = (data) {
      if (!mounted) return;
      final sId = data['swamiId']?.toString();
      setState(() {
        for (final s in _swamis) {
          if (s['id']?.toString() == sId) {
            s['lastLat'] = data['latitude'];
            s['lastLng'] = data['longitude'];
            s['batteryPercent'] = data['batteryPercent'];
            s['isCharging'] = data['isCharging'];
            s['lastSeenAt'] = data['updatedAt'];
          }
        }
      });
    };

    AdminSocketService.onSecurityAlert = (alert) {
      if (!mounted) return;
      SystemSound.play(SystemSoundType.alert);
      AdminNotificationService.showNotification(
        channelId: 'admin_security_v1',
        channelName: 'Night Guard & Battery Alerts',
        title: (alert['type'] ?? 'URGENT ALERT').toString(),
        body: (alert['message'] ?? 'Security alert triggered!').toString(),
      );
      HapticFeedback.heavyImpact();
      setState(() {
        _urgentBannerAlert = alert;
        _alerts.insert(0, alert);
      });
    };

    _chatNotifSub = AdminSocketService.chatStream.listen((msg) {
      if (msg['senderId']?.toString() == AdminApiService.userId) return;
      if (AdminSocketService.activeChatGroupId == msg['groupId']?.toString()) return;
      final grp = (msg['groupName'] ?? 'Swami Group').toString();
      
      AdminNotificationService.showNotification(
        channelId: 'admin_chat_v1',
        channelName: 'Swami Group Chat',
        title: grp,
        body: ': ',
      );
      if (mounted) setState(() => _unreadChatCount++);
    });
    AdminSocketService.connect();
    _loadAll();
    _pollTimer = Timer.periodic(const Duration(seconds: 25), (_) => _loadAll());
  }

  @override
  void dispose() {
    _chatNotifSub?.cancel();
    _pollTimer?.cancel();
    _searchCtrl.dispose();
    WidgetsBinding.instance.removeObserver(this);
    AdminSocketService.disconnect();
    super.dispose();
  }

  Future<void> _loadAll() async {
    try {
      final results = await Future.wait([
        AdminApiService.listGuruGroups(),
        AdminApiService.listSwamis(guruId: _filterGuruId),
        AdminApiService.listSafeZones(),
        AdminApiService.listAlerts(),
        AdminApiService.listEvents(),
        AdminApiService.listChatGroups(),
      ]);
      if (!mounted) return;
      setState(() {
        _gurus = results[0];
        // Refresh swami profiles
        _swamis = List<JsonMap>.from(results[1]);
        _safeZones = results[2];
        _alerts = results[3];
        _events = results[4];
        _groups = results[5];
      AdminSocketService.joinGroups(_groups.map((g) => g['id'].toString()));
      });
    } catch (_) {}
  }

  int get _openAlertCount =>
      _alerts.where((a) => (a['status'] ?? 'OPEN').toString() == 'OPEN').length;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleRootBack();
      },
      child: Scaffold(
      appBar: AppBar(
        title: Text(
          const [
            'Live Swami Map',
            'Night Guard & Alerts',
            'Swamis & KYC',
            'Pooja Calendar',
            'Group Chat',
          ][_tab],
        ),
        actions: [
          IconButton(onPressed: _loadAll, icon: const Icon(Icons.refresh)),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: () async {
              await AdminApiService.logout();
              if (!mounted) return;
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const AdminLoginScreen()),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          if (_urgentBannerAlert != null)
            Container(
              color: AdminColors.danger,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, color: Colors.white),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _urgentBannerAlert!['message']?.toString() ?? 'URGENT SECURITY ALERT',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _urgentBannerAlert = null;
                      _tab = 1;
                    }),
                    child: const Text('OPEN', style: TextStyle(color: Colors.yellow, fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _AdminFadeIndexedStack(
              index: _tab,
              children: [
                _buildLiveMapTab(),
                _buildGuardAlertsTab(),
                _buildSwamisTab(),
                _buildCalendarTab(),
                _buildGroupsTab(),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Container(
            height: 66,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: AdminColors.navDark,
              borderRadius: BorderRadius.circular(34),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _pillNavBtn(0, Icons.map_rounded),
                _pillNavBtn(1, Icons.shield_rounded, badgeCount: _openAlertCount),
                _pillNavBtn(2, Icons.people_rounded),
                _pillNavBtn(3, Icons.calendar_today_rounded),
                _pillNavBtn(4, Icons.chat_bubble_rounded, badgeCount: _unreadChatCount),
              ],
            ),
          ),
        ),
      ),
    ),
    );
  }

  Widget _pillNavBtn(int idx, IconData icon, {int badgeCount = 0}) {
    final selected = _tab == idx;
    return GestureDetector(
      onTap: () { HapticFeedback.selectionClick(); setState(() { _tab = idx; if (idx == 4) _unreadChatCount = 0; }); },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: selected ? AdminColors.purple : Colors.white.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: selected ? Colors.white : Colors.white60, size: 21),
          ),
          if (badgeCount > 0)
            Positioned(
              right: -2,
              top: -2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: const BoxDecoration(color: AdminColors.danger, shape: BoxShape.circle),
                child: Text('$badgeCount', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900)),
              ),
            ),
        ],
      ),
    );
  }

  // ==================== TAB 1: MULTI-SWAMI LIVE MAP ====================
  Widget _buildLiveMapTab() {
    LatLng center = const LatLng(17.3850, 78.4867);
    for (final s in _swamis) {
      if (s['lastLat'] != null && s['lastLng'] != null) {
        center = LatLng((s['lastLat'] as num).toDouble(), (s['lastLng'] as num).toDouble());
        break;
      }
    }

    final circles = _safeZones
        .where((z) => z['isArmed'] == true)
        .map(
          (z) => CircleMarker(
            point: LatLng((z['centerLat'] as num).toDouble(), (z['centerLng'] as num).toDouble()),
            radius: (z['radiusMeters'] as num).toDouble(),
            useRadiusInMeter: true,
            color: AdminColors.danger.withValues(alpha: 0.16),
            borderColor: AdminColors.danger,
            borderStrokeWidth: 2,
          ),
        )
        .toList();

    final markers = _swamis
        .where((s) => s['lastLat'] != null && s['lastLng'] != null)
        .map((s) {
          final lat = (s['lastLat'] as num).toDouble();
          final lng = (s['lastLng'] as num).toDouble();
          final batt = (s['batteryPercent'] as num?)?.toInt() ?? 100;
          final lowBatt = batt <= 20 && s['isCharging'] != true;
          final name = s['user']?['fullName']?.toString() ?? 'Swami';
          return Marker(
            point: LatLng(lat, lng),
            width: 120,
            height: 66,
            child: GestureDetector(
              onTap: () => _showSwamiDetailSheet(s),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: lowBatt ? AdminColors.danger : AdminColors.ink,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$name • $batt%',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                    ),
                  ),
                  Icon(
                    Icons.location_pin,
                    size: 34,
                    color: lowBatt ? AdminColors.danger : AdminColors.saffron,
                  ),
                ],
              ),
            ),
          );
        })
        .toList();

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapCtrl,
          options: MapOptions(initialCenter: center, initialZoom: 13),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.swamiconnect.swami_admin_app',
            ),
            CircleLayer(circles: circles),
            MarkerLayer(markers: markers),
          ],
        ),
        if (AdminApiService.isAdmin && _gurus.isNotEmpty)
          Positioned(
            top: 10,
            left: 10,
            right: 10,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: Text('All Swamis (${_swamis.length})'),
                    selected: _filterGuruId == null,
                    onSelected: (_) {
                      setState(() => _filterGuruId = null);
                      _loadAll();
                    },
                  ),
                  const SizedBox(width: 6),
                  ..._gurus.map(
                    (g) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(g['guruName']?.toString() ?? 'Guru'),
                        selected: _filterGuruId == g['id']?.toString(),
                        onSelected: (_) {
                          setState(() => _filterGuruId = g['id']?.toString());
                          _loadAll();
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Positioned(
          bottom: 14,
          left: 14,
          right: 14,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 8)],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _kpiMini('Tracked', '${markers.length}/${_swamis.length}', AdminColors.safeGreen),
                _kpiMini(
                  'Low Batt',
                  '${_swamis.where((s) => ((s['batteryPercent'] as num?)?.toInt() ?? 100) <= 20).length}',
                  AdminColors.danger,
                ),
                _kpiMini('Open Alerts', '$_openAlertCount', AdminColors.saffron),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _kpiMini(String label, String val, Color c) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(val, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: c)),
          Text(label, style: const TextStyle(fontSize: 11, color: AdminColors.muted)),
        ],
      );

  // ==================== TAB 2: SANNIDHANAM NIGHT GUARD & ALERTS ====================
  Widget _buildGuardAlertsTab() {
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          ElevatedButton.icon(
            onPressed: _createSafeZoneDialog,
            icon: const Icon(Icons.add_location_alt),
            label: const Text('Mark Sannidhanam Safe Zone (Night Guard)'),
          ),
          const SizedBox(height: 14),
          const Text('Sannidhanam Safe Zones', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 8),
          if (_safeZones.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text('No Safe Zone set yet. Tap above to mark Sannidhanam sleep range.'),
              ),
            )
          else
            ..._safeZones.map((z) {
              final armed = z['isArmed'] == true;
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: armed ? AdminColors.danger : Colors.grey.shade300,
                    child: Icon(Icons.nights_stay, color: armed ? Colors.white : Colors.black54),
                  ),
                  title: Text(z['zoneName']?.toString() ?? 'Safe Zone', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(
                    'Radius: ${z['radiusMeters']}m • Sleep: ${z['activeFrom']} - ${z['activeTo']}\n${armed ? 'ARMED (Theft Geofence Active)' : 'Disarmed'}',
                  ),
                  trailing: Switch(
                    value: armed,
                    activeThumbColor: AdminColors.danger,
                    onChanged: (v) async {
                      await AdminApiService.toggleSafeZone(z['id'].toString(), v);
                      _loadAll();
                    },
                  ),
                ),
              );
            }),
          const SizedBox(height: 16),
          const Text('Live Battery & Anti-Theft Alerts', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 8),
          if (_alerts.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text('All Swamis are safe — no active alerts.'),
              ),
            )
          else
            ..._alerts.map((a) {
              final open = (a['status'] ?? 'OPEN').toString() == 'OPEN';
              final type = a['type']?.toString() ?? 'ALERT';
              final swami = a['swami'] as Map?;
              final mobile = swami?['user']?['mobile']?.toString();
              final swamiId = a['swamiId']?.toString();
              return Card(
                color: open ? const Color(0xFFFEF2F2) : Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: open ? AdminColors.danger : Colors.grey,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              type,
                              style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                            ),
                          ),
                          const Spacer(),
                          Text(open ? 'OPEN' : 'RESOLVED', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(a['message']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          if (mobile != null)
                            OutlinedButton.icon(
                              onPressed: () => launchUrl(Uri.parse('tel:$mobile')),
                              icon: const Icon(Icons.call, size: 16),
                              label: const Text('Call'),
                            ),
                          if (swamiId != null)
                            OutlinedButton.icon(
                              onPressed: () async {
                                await AdminApiService.ringRemoteSiren(swamiId);
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Remote Anti-Theft Siren triggered!')),
                                  );
                                }
                              },
                              icon: const Icon(Icons.notifications_active, size: 16, color: AdminColors.danger),
                              label: const Text('Ring Siren'),
                            ),
                          if (open)
                            ElevatedButton(
                              onPressed: () async {
                                await AdminApiService.resolveAlert(a['id'].toString());
                                _loadAll();
                              },
                              child: const Text('Resolve'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Future<void> _createSafeZoneDialog() async {
    final nameCtrl = TextEditingController(text: 'Sannidhanam Main Mandapam');
    final radiusCtrl = TextEditingController(text: '100');
    double lat = 17.3850;
    double lng = 78.4867;

    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm != LocationPermission.denied && perm != LocationPermission.deniedForever) {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(timeLimit: Duration(seconds: 8)),
        );
        lat = pos.latitude;
        lng = pos.longitude;
      }
    } catch (_) {}

    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mark Sannidhanam Safe Zone'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Zone Name')),
            const SizedBox(height: 10),
            TextField(
              controller: radiusCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Allowed Radius (Meters)'),
            ),
            const SizedBox(height: 8),
            Text(
              'Center GPS: ${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}',
              style: const TextStyle(fontSize: 12, color: AdminColors.muted),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save & Arm')),
        ],
      ),
    );

    if (ok == true) {
      await AdminApiService.createSafeZone(
        zoneName: nameCtrl.text,
        centerLat: lat,
        centerLng: lng,
        radiusMeters: int.tryParse(radiusCtrl.text) ?? 100,
      );
      _loadAll();
    }
  }

  // ==================== TAB 3: SWAMIS DIRECTORY & KYC / NOMINEE ====================
  Widget _buildSwamisTab() {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = _swamis.where((s) {
      if (q.isEmpty) return true;
      final name = (s['user']?['fullName'] ?? '').toString().toLowerCase();
      final mob = (s['user']?['mobile'] ?? '').toString().toLowerCase();
      final code = (s['swamiCode'] ?? '').toString().toLowerCase();
      return name.contains(q) || mob.contains(q) || code.contains(q);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Search Swami name, mobile, or code...',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
              ),
              if (AdminApiService.isAdmin) ...[
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _createGuruDialog,
                  icon: const Icon(Icons.group_add),
                  tooltip: 'Add Guru Batch',
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadAll,
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: filtered.length,
              itemBuilder: (_, idx) {
                final s = filtered[idx];
                final u = s['user'] as Map? ?? {};
                final batt = (s['batteryPercent'] as num?)?.toInt();
                final low = batt != null && batt <= 20 && s['isCharging'] != true;
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: AdminColors.saffron,
                      backgroundImage: u['photoUrl'] != null && u['photoUrl'].toString().contains(',')
                          ? MemoryImage(base64Decode(u['photoUrl'].toString().split(',').last))
                          : null,
                      child: u['photoUrl'] == null ? const Icon(Icons.person, color: Colors.white) : null,
                    ),
                    title: Text(u['fullName']?.toString() ?? 'Swami', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(
                      '${u['mobile'] ?? ''} • ${s['swamiCode'] ?? ''}\nNominee: ${s['nomineeName'] ?? '-'} (${s['nomineeMobile'] ?? '-'})',
                    ),
                    isThreeLine: true,
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          batt != null ? '$batt%' : '--',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: low ? AdminColors.danger : AdminColors.safeGreen,
                          ),
                        ),
                        const Icon(Icons.chevron_right, size: 18),
                      ],
                    ),
                    onTap: () => _showSwamiDetailSheet(s),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  void _showSwamiDetailSheet(JsonMap s) {
    final u = s['user'] as Map? ?? {};
    final lat = (s['lastLat'] as num?)?.toDouble();
    final lng = (s['lastLng'] as num?)?.toDouble();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        builder: (_, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.all(18),
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: AdminColors.saffron,
                  backgroundImage: u['photoUrl'] != null && u['photoUrl'].toString().contains(',')
                      ? MemoryImage(base64Decode(u['photoUrl'].toString().split(',').last))
                      : null,
                  child: u['photoUrl'] == null ? const Icon(Icons.person, color: Colors.white, size: 32) : null,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(u['fullName']?.toString() ?? 'Swami', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                      Text('${u['mobile'] ?? ''} • ${s['swamiCode'] ?? ''}'),
                      Text('Battery: ${s['batteryPercent'] ?? '--'}% • Guru: ${s['guru']?['guruName'] ?? '-'}'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  onPressed: () => launchUrl(Uri.parse('tel:${u['mobile']}')),
                  icon: const Icon(Icons.call, size: 16),
                  label: const Text('Call Swami'),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: AdminColors.ink),
                  onPressed: () => launchUrl(Uri.parse('tel:${s['nomineeMobile']}')),
                  icon: const Icon(Icons.contact_phone, size: 16),
                  label: const Text('Call Nominee'),
                ),
                if (lat != null && lng != null)
                  OutlinedButton.icon(
                    onPressed: () => launchUrl(
                      Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng'),
                      mode: LaunchMode.externalApplication,
                    ),
                    icon: const Icon(Icons.navigation, size: 16),
                    label: const Text('Navigate'),
                  ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await AdminApiService.setTravelPass(s['id'].toString(), 4);
                    if (ctx.mounted) Navigator.pop(ctx);
                    _loadAll();
                  },
                  icon: const Icon(Icons.directions_bus, size: 16),
                  label: const Text('4hr Pooja Travel Pass'),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: AdminColors.danger),
                  onPressed: () async {
                    await AdminApiService.ringRemoteSiren(s['id'].toString());
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  icon: const Icon(Icons.notifications_active, size: 16),
                  label: const Text('Ring Theft Siren'),
                ),
              ],
            ),
            const Divider(height: 24),
            _kv('Date of Birth (as per ID)', (s['dob']?.toString().trim().isNotEmpty ?? false) ? s['dob'].toString().trim() : '-'),
            _kv('Deeksha Days', '${s['deekshaDays'] ?? 41} Days'),
            _kv('Blood Group', s['bloodGroup']?.toString() ?? '-'),
            _kv('Health Notes', s['healthNotes']?.toString() ?? 'None'),
            _kv('ID Verification (Last 4)', s['aadhaarLast4'] != null ? 'Verified (Ending ${s['aadhaarLast4']})' : 'Pending'),
            _kv('Nominee Name', '${s['nomineeName'] ?? '-'} (${s['nomineeRelation'] ?? '-'})'),
            _kv('Nominee Mobile', s['nomineeMobile']?.toString() ?? '-'),
            _kv('Nominee Address', s['nomineeAddress']?.toString() ?? '-'),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AdminColors.saffron.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AdminColors.saffron.withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.picture_as_pdf, color: AdminColors.saffron),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s['aadhaarPdfName'] != null ? s['aadhaarPdfName'].toString() : 'ID PDF Not Uploaded',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (s['aadhaarPdfUrl'] != null && s['aadhaarPdfUrl'].toString().contains(','))
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.download, size: 18),
                        label: const Text('Download ID PDF'),
                        onPressed: () async {
                          try {
                            final rawUrl = s['aadhaarPdfUrl'].toString();
                            Uint8List bytes;
      try {
        bytes = base64Decode(rawUrl.split(',').last.trim());
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Invalid PDF data stored. Please re-upload PDF from Swami Connect.')),
          );
        }
        return;
      }
                            final rawName = (s['aadhaarPdfName']?.toString().trim().isNotEmpty ?? false)
                                  ? s['aadhaarPdfName'].toString().trim()
                                  : 'swami_id_${s['swamiCode'] ?? 'document'}.pdf';
                              final safeName = rawName.toLowerCase().endsWith('.pdf') ? rawName : '$rawName.pdf';
                              const pdfChannel = MethodChannel('swami_admin/pdf');
                              final savedPath = await pdfChannel.invokeMethod<String>('saveAndOpenPdf', {
                                'fileName': safeName,
                                'bytes': bytes,
                              });
                              if (ctx.mounted) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(content: Text('Saved to ${savedPath ?? 'Downloads'}')),
                                );
                            }
                          } catch (e) {
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(content: Text('PDF download failed: ${e}')),
                              );
                            }
                          }
                        },
                      ),
                    )
                  else
                    const Text('No PDF attached yet.', style: TextStyle(color: AdminColors.muted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k, style: const TextStyle(color: AdminColors.muted, fontWeight: FontWeight.w600)),
            Flexible(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w800))),
          ],
        ),
      );

  Future<void> _createGuruDialog() async {
    final nameCtrl = TextEditingController();
    final mobCtrl = TextEditingController();
    final batchCtrl = TextEditingController();
    final templeCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Guru / Batch'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Guru Name')),
              const SizedBox(height: 8),
              TextField(controller: mobCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Guru Mobile')),
              const SizedBox(height: 8),
              TextField(controller: batchCtrl, decoration: const InputDecoration(labelText: 'Batch Name')),
              const SizedBox(height: 8),
              TextField(controller: templeCtrl, decoration: const InputDecoration(labelText: 'Temple Location')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create')),
        ],
      ),
    );

    if (ok == true && nameCtrl.text.trim().isNotEmpty && mobCtrl.text.trim().isNotEmpty) {
      await AdminApiService.createGuruGroup(
        guruName: nameCtrl.text,
        guruMobile: mobCtrl.text,
        batchName: batchCtrl.text.isEmpty ? '${nameCtrl.text} Batch' : batchCtrl.text,
        templeLocation: templeCtrl.text,
      );
      _loadAll();
    }
  }

  // ==================== TAB 4: POOJA & BHAJANA CALENDAR ====================
  Widget _buildCalendarTab() {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AdminColors.saffron,
        foregroundColor: Colors.white,
        onPressed: _createEventDialog,
        icon: const Icon(Icons.add),
        label: const Text('Add Pooja / Bhajana'),
      ),
      body: RefreshIndicator(
        onRefresh: _loadAll,
        child: _events.isEmpty
            ? const Center(child: Text('No Pooja or Bhajana scheduled yet.'))
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 80),
                itemCount: _events.length,
                itemBuilder: (_, idx) {
                  final ev = _events[idx];
                  final dt = DateTime.tryParse(ev['eventDate']?.toString() ?? '')?.toLocal();
                  final timeStr = dt != null ? DateFormat('dd MMM yyyy • hh:mm a').format(dt) : '';
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Chip(label: Text(ev['eventType']?.toString() ?? 'POOJA')),
                              const Spacer(),
                              Text(timeStr, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                            ],
                          ),
                          Text(ev['title']?.toString() ?? '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                          Text('Venue: ${ev['venueName'] ?? '-'}', style: const TextStyle(color: AdminColors.muted)),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              ElevatedButton.icon(
                                onPressed: () async {
                                  await AdminApiService.sendEventReminderNow(ev['id'].toString());
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('Instant Reminder broadcasted to Swamis!')),
                                    );
                                  }
                                },
                                icon: const Icon(Icons.notifications_active, size: 16),
                                label: const Text('Remind Now'),
                              ),
                              const Spacer(),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, color: AdminColors.danger),
                                onPressed: () async {
                                  await AdminApiService.deleteEvent(ev['id'].toString());
                                  _loadAll();
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Future<void> _createEventDialog() async {
    final titleCtrl = TextEditingController();
    final venueCtrl = TextEditingController();
    final hostCtrl = TextEditingController();
    final hostMobCtrl = TextEditingController();
    String eventType = 'POOJA';
    DateTime pickedDate = DateTime.now().add(const Duration(hours: 2));

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Schedule Pooja / Bhajana'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: eventType,
                  decoration: const InputDecoration(labelText: 'Event Type'),
                  items: const ['POOJA', 'BHAJANA', 'PADI_POOJA', 'ANNADANAM', 'OTHER']
                      .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                      .toList(),
                  onChanged: (v) => setDlg(() => eventType = v ?? 'POOJA'),
                ),
                const SizedBox(height: 8),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title (e.g. Evening Bhajana) *')),
                const SizedBox(height: 8),
                TextField(controller: venueCtrl, decoration: const InputDecoration(labelText: 'Venue / Temple / House *')),
                const SizedBox(height: 8),
                TextField(controller: hostCtrl, decoration: const InputDecoration(labelText: 'Host Name (Optional)')),
                const SizedBox(height: 8),
                TextField(controller: hostMobCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Host Mobile')),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      firstDate: DateTime.now().subtract(const Duration(days: 1)),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                      initialDate: pickedDate,
                    );
                    if (d == null || !ctx.mounted) return;
                    final t = await showTimePicker(context: ctx, initialTime: TimeOfDay.fromDateTime(pickedDate));
                    if (t != null) {
                      setDlg(() => pickedDate = DateTime(d.year, d.month, d.day, t.hour, t.minute));
                    }
                  },
                  icon: const Icon(Icons.schedule),
                  label: Text(DateFormat('dd MMM yyyy • hh:mm a').format(pickedDate)),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Schedule')),
          ],
        ),
      ),
    );

    if (ok == true && titleCtrl.text.trim().isNotEmpty && venueCtrl.text.trim().isNotEmpty) {
      await AdminApiService.createEvent({
        'title': titleCtrl.text.trim(),
        'eventType': eventType,
        'eventDate': pickedDate.toUtc().toIso8601String(),
        'venueName': venueCtrl.text.trim(),
        'hostName': hostCtrl.text.trim(),
        'hostMobile': hostMobCtrl.text.trim(),
      });
      _loadAll();
    }
  }

  // ==================== TAB 5: GROUP CHAT ====================
  Widget _buildGroupsTab() {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AdminColors.saffron,
        foregroundColor: Colors.white,
        onPressed: _createGroupDialog,
        icon: const Icon(Icons.add_comment),
        label: const Text('New Group'),
      ),
      body: RefreshIndicator(
        onRefresh: _loadAll,
        child: ListView.separated(
          itemCount: _groups.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (_, idx) {
            final g = _groups[idx];
            return ListTile(
              leading: CircleAvatar(
                backgroundColor: AdminColors.saffron,
                child: Icon(g['type'] == 'ALL_SWAMIS' ? Icons.groups : Icons.temple_hindu, color: Colors.white),
              ),
              title: Text(g['name']?.toString() ?? 'Group', style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(g['adminOnlyMode'] == true ? 'Announcement Mode' : 'Open Community Group'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => AdminChatScreen(group: g)),
                ).then((_) => _loadAll());
              },
            );
          },
        ),
      ),
    );
  }

  Future<void> _createGroupDialog() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Custom Chat Group'),
        content: TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'Group Name (e.g. Bus 1 Swamis)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create')),
        ],
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      await AdminApiService.createCustomGroup(ctrl.text.trim());
      _loadAll();
    }
  }
}
class _AdminFadeIndexedStack extends StatefulWidget {
  final int index;
  final List<Widget> children;
  const _AdminFadeIndexedStack({required this.index, required this.children});

  @override
  State<_AdminFadeIndexedStack> createState() => _AdminFadeIndexedStackState();
}

class _AdminFadeIndexedStackState extends State<_AdminFadeIndexedStack> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 220), value: 1.0);
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);
    _slide = Tween<Offset>(begin: const Offset(0, 0.02), end: Offset.zero).animate(_fade);
  }

  @override
  void didUpdateWidget(covariant _AdminFadeIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _ctrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(
        position: _slide,
        child: IndexedStack(index: widget.index, children: widget.children),
      ),
    );
  }
}