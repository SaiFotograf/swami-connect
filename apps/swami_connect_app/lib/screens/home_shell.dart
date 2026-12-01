import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_selector/file_selector.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../services/notification_service.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import '../services/socket_service.dart';
import '../services/telemetry_service.dart';
import '../theme/swami_theme.dart';
import 'auth_screen.dart';
import 'group_chat_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _tab = 0;
  DateTime? _lastBackPressed;

  void _handleRootBack() {
    if (_sirenActive) {
      HapticFeedback.heavyImpact();
      return;
    }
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
      _syncProfileForm();
    _chatNotifSub = SwamiSocketService.chatStream.listen((msg) {
      final senderId = msg['senderId']?.toString();
      final gid = msg['groupId']?.toString();
      if (senderId == SwamiApiService.userId) return;
      if (SwamiSocketService.activeChatGroupId == gid) return;

      final groupName = (msg['groupName'] ?? 'Swami Group').toString();
      final senderName = (msg['sender']?['fullName'] ?? 'Swami').toString();
      final msgType = (msg['msgType'] ?? 'TEXT').toString();
      final preview = msgType == 'IMAGE'
          ? 'Sent a photo'
          : (msgType == 'LIVE_LOCATION'
              ? 'Shared Live Location'
              : (msgType == 'CURRENT_LOCATION'
                  ? 'Shared Current Location'
                  : (msg['content'] ?? 'New message').toString()));

      SwamiNotificationService.showChatNotification(
        groupName: groupName,
        senderName: senderName,
        body: preview,
      );
      if (mounted) {
        setState(() => _unreadChatCount++);
      }
    });
    SwamiSocketService.connect();
      SwamiTelemetryService.syncNow();
      _loadAll();
    }
  }
  TelemetrySnapshot _telemetry = SwamiTelemetryService.latest;
  List<Map<String, dynamic>> _events = [];
  List<Map<String, dynamic>> _groups = [];
  DateTime _selectedDay = DateTime.now();

  bool _sirenActive = false;
  String _sirenReason = '';
  Timer? _sirenBeepTimer;
  final _pinUnlockCtrl = TextEditingController();
  StreamSubscription? _chatNotifSub;
  int _unreadChatCount = 0;

  final _imgPicker = ImagePicker();
  final _pNameCtrl = TextEditingController();
  final _pPinCtrl = TextEditingController();
  final _pDaysCtrl = TextEditingController();
  final _pBloodCtrl = TextEditingController();
  final _pDobCtrl = TextEditingController();
  final _pHealthCtrl = TextEditingController();
  final _pAadhaar4Ctrl = TextEditingController();
  final _pNomNameCtrl = TextEditingController();
  final _pNomRelCtrl = TextEditingController();
  final _pNomMobCtrl = TextEditingController();
  final _pNomAddrCtrl = TextEditingController();
  String? _pPhotoUrl;
  String? _pAadhaarPdfUrl;
  String? _pAadhaarPdfName;
  bool _savingProfile = false;

  void _syncProfileForm() {
    final u = SwamiApiService.currentUser ?? {};
    final p = SwamiApiService.swamiProfile ?? {};
    _pNameCtrl.text = (u['fullName'] ?? '').toString();
    _pPinCtrl.text = (u['safetyPinHash'] ?? '1234').toString();
    _pDaysCtrl.text = (p['deekshaDays'] ?? 41).toString();
    _pBloodCtrl.text = (p['bloodGroup'] ?? '').toString();
    _pDobCtrl.text = (p['dob'] ?? '').toString();
    _pHealthCtrl.text = (p['healthNotes'] ?? '').toString();
    _pAadhaar4Ctrl.text = (p['aadhaarLast4'] ?? '').toString();
    _pNomNameCtrl.text = (p['nomineeName'] ?? '').toString();
    _pNomRelCtrl.text = (p['nomineeRelation'] ?? '').toString();
    _pNomMobCtrl.text = (p['nomineeMobile'] ?? '').toString();
    _pNomAddrCtrl.text = (p['nomineeAddress'] ?? '').toString();
    _pPhotoUrl = u['photoUrl']?.toString();
    _pAadhaarPdfUrl = p['aadhaarPdfUrl']?.toString();
    _pAadhaarPdfName = p['aadhaarPdfName']?.toString();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SwamiTelemetryService.onUpdate = (snap) {
      if (mounted) setState(() => _telemetry = snap);
    };
    SwamiTelemetryService.onTheftTrigger = (reason) {
      if (mounted) _activateSirenLock(reason);
    };
    SwamiSocketService.onRemoteSiren = (data) {
      if (mounted) {
        _activateSirenLock(data['reason']?.toString() ?? 'Admin triggered Anti-Theft Siren!');
      }
    };
    SwamiSocketService.onEventReminder = (data) {
      if (mounted) {
        final title = data['event']?['title']?.toString() ?? 'Pooja / Bhajana Reminder';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: SwamiColors.purple,
            content: Text('Reminder: $title'),
          ),
        );
        _loadAll();
      }
    };

    _syncProfileForm();
    _chatNotifSub = SwamiSocketService.chatStream.listen((msg) {
      final senderId = msg['senderId']?.toString();
      final gid = msg['groupId']?.toString();
      if (senderId == SwamiApiService.userId) return;
      if (SwamiSocketService.activeChatGroupId == gid) return;

      final groupName = (msg['groupName'] ?? 'Swami Group').toString();
      final senderName = (msg['sender']?['fullName'] ?? 'Swami').toString();
      final msgType = (msg['msgType'] ?? 'TEXT').toString();
      final preview = msgType == 'IMAGE'
          ? 'Sent a photo'
          : (msgType == 'LIVE_LOCATION'
              ? 'Shared Live Location'
              : (msgType == 'CURRENT_LOCATION'
                  ? 'Shared Current Location'
                  : (msg['content'] ?? 'New message').toString()));

      SwamiNotificationService.showChatNotification(
        groupName: groupName,
        senderName: senderName,
        body: preview,
      );
      if (mounted) {
        setState(() => _unreadChatCount++);
      }
    });
    SwamiSocketService.connect();
    SwamiTelemetryService.start();
    _loadAll();
  }

  @override
  void dispose() {
    _sirenBeepTimer?.cancel();
    _chatNotifSub?.cancel();
    _pinUnlockCtrl.dispose();
    _pNameCtrl.dispose();
    _pPinCtrl.dispose();
    _pDaysCtrl.dispose();
    _pBloodCtrl.dispose();
    _pDobCtrl.dispose();
    _pHealthCtrl.dispose();
    _pAadhaar4Ctrl.dispose();
    _pNomNameCtrl.dispose();
    _pNomRelCtrl.dispose();
    _pNomMobCtrl.dispose();
    _pNomAddrCtrl.dispose();
    SwamiTelemetryService.stop();
    WidgetsBinding.instance.removeObserver(this);
    SwamiSocketService.disconnect();
    super.dispose();
  }

  void _activateSirenLock(String reason) {
    setState(() {
      _sirenActive = true;
      _sirenReason = reason;
    });
    _sirenBeepTimer?.cancel();
    _sirenBeepTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      SystemSound.play(SystemSoundType.alert);
      HapticFeedback.heavyImpact();
    });
  }

  void _tryUnlockSiren() {
    if (_pinUnlockCtrl.text.trim() == SwamiApiService.safetyPin) {
      _sirenBeepTimer?.cancel();
      _pinUnlockCtrl.clear();
      setState(() => _sirenActive = false);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Incorrect 4-digit Safety PIN!')),
      );
    }
  }

  Future<void> _loadAll() async {
    try {
      await SwamiApiService.refreshMe();
    } catch (_) {}
    try {
      final ev = await SwamiApiService.listEvents();
      final gr = await SwamiApiService.listChatGroups();
      if (!mounted) return;
      SwamiSocketService.joinGroups(gr.map((g) => g['id'].toString()));
      _syncProfileForm();
      setState(() {
        _events = ev;
        _groups = gr;
      });
    } catch (_) {}
  }

  List<Map<String, dynamic>> _eventsForDay(DateTime day) {
    return _events.where((e) {
      final dt = DateTime.tryParse(e['eventDate']?.toString() ?? '')?.toLocal();
      return dt != null && dt.year == day.year && dt.month == day.month && dt.day == day.day;
    }).toList();
  }

  Future<void> _sendSos() async {
    await SwamiApiService.triggerAlert(
      type: 'SOS_EMERGENCY',
      message: 'SOS EMERGENCY from ${SwamiApiService.currentUser?['fullName'] ?? 'Swami'}!',
      latitude: _telemetry.latitude,
      longitude: _telemetry.longitude,
      batteryPercent: _telemetry.batteryPercent,
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: SwamiColors.danger,
          content: Text('SOS Emergency Alert sent to Admin & Guru with Live GPS!'),
        ),
      );
    }
  }

  ImageProvider? _avatarImage(dynamic rawUrl) {
    final s = rawUrl?.toString() ?? '';
    if (s.contains(',')) {
      try {
        return MemoryImage(base64Decode(s.split(',').last));
      } catch (_) {}
    }
    return null;
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good Morning !';
    if (h < 17) return 'Good Afternoon !';
    return 'Good Evening !';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleRootBack();
      },
      child: Stack(
      children: [
        Scaffold(
          backgroundColor: SwamiColors.canvas,
          body: SafeArea(
            bottom: false,
            child: _FadeIndexedStack(
              index: _tab,
              children: [
                _buildHomeTab(),
                _buildCalendarTab(),
                _buildGroupsTab(),
                _buildProfileTab(),
              ],
            ),
          ),
          extendBody: false,
          bottomNavigationBar: _buildFloatingPillNav(),
        ),
        if (_sirenActive) _buildSirenLockOverlay(),
      ],
    ),
    );
  }

  Widget _buildFloatingPillNav() {
    final icons = const [
      Icons.home_rounded,
      Icons.calendar_today_rounded,
      Icons.chat_bubble_rounded,
      Icons.person_rounded,
    ];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 0, 32, 14),
        child: Container(
          height: 68,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: SwamiColors.navDark,
            borderRadius: BorderRadius.circular(36),
            boxShadow: [
              BoxShadow(
                color: SwamiColors.ink.withValues(alpha: 0.22),
                blurRadius: 22,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(icons.length, (i) {
              final selected = _tab == i;
              final navAvatar = i == 3 ? _avatarImage(SwamiApiService.currentUser?['photoUrl']) : null;
              return GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _tab = i;
                    if (i == 2) _unreadChatCount = 0;
                  });
                },
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: selected ? SwamiColors.purple : Colors.white.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                        border: navAvatar != null && selected
                            ? Border.all(color: SwamiColors.purple, width: 2.5)
                            : null,
                      ),
                      child: navAvatar != null
                          ? Padding(
                              padding: const EdgeInsets.all(2),
                              child: CircleAvatar(backgroundImage: navAvatar),
                            )
                          : Icon(
                              icons[i],
                              color: selected ? Colors.white : Colors.white60,
                              size: 22,
                            ),
                    ),
                    if (i == 2 && _unreadChatCount > 0)
                      Positioned(
                        right: -2,
                        top: -2,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: const BoxDecoration(color: SwamiColors.danger, shape: BoxShape.circle),
                          child: Text(
                            '',
                            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _buildSirenLockOverlay() {
    return Positioned.fill(
      child: Material(
        color: SwamiColors.danger,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.warning_amber_rounded, size: 84, color: Colors.white),
                const SizedBox(height: 16),
                const Text(
                  'ANTI-THEFT SIREN ACTIVE',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 10),
                Text(
                  _sirenReason,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                ),
                const SizedBox(height: 28),
                TextField(
                  controller: _pinUnlockCtrl,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  maxLength: 4,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22, letterSpacing: 8, fontWeight: FontWeight.w800),
                  decoration: const InputDecoration(
                    hintText: 'Enter 4-digit PIN',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: SwamiColors.ink),
                    onPressed: _tryUnlockSiren,
                    child: const Text('STOP SIREN WITH SAFETY PIN'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHomeTab() {
    final user = SwamiApiService.currentUser ?? {};
    final prof = SwamiApiService.swamiProfile ?? {};
    final guru = prof['guru'] as Map?;
    final sleepArmed = prof['sleepGuardArmed'] == true;
    final todayEvents = _eventsForDay(DateTime.now());
    final nextEvent = todayEvents.isNotEmpty
        ? todayEvents.first
        : (_events.isNotEmpty ? _events.first : null);
    final lowBattery = _telemetry.batteryPercent <= 20 && !_telemetry.isCharging;
    final avatar = _avatarImage(user['photoUrl']);

    return RefreshIndicator(
      color: SwamiColors.purple,
      onRefresh: () async {
        await SwamiTelemetryService.syncNow();
        await _loadAll();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
        children: [
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _tab = 3);
                  },
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: SwamiColors.purple.withValues(alpha: 0.16),
                        backgroundImage: avatar,
                        child: avatar == null
                            ? const Icon(Icons.person_rounded, color: SwamiColors.purple)
                            : null,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _greeting(),
                              style: const TextStyle(color: SwamiColors.muted, fontSize: 12, fontWeight: FontWeight.w500),
                            ),
                            Text(
                              user['fullName']?.toString() ?? 'Swami',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: SwamiColors.ink, fontSize: 16, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              InkWell(
                onTap: () {
                  SwamiTelemetryService.syncNow();
                  _loadAll();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: SwamiColors.ink,
                      content: Text('Synced GPS & Battery (${_telemetry.batteryPercent}%)'),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: SwamiColors.border),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      const Icon(Icons.notifications_none_rounded, color: SwamiColors.ink, size: 22),
                      if (lowBattery || todayEvents.isNotEmpty)
                        Positioned(
                          top: 10,
                          right: 11,
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(color: SwamiColors.danger, shape: BoxShape.circle),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            todayEvents.isNotEmpty
                ? 'You have ${todayEvents.length}\npooja${todayEvents.length == 1 ? '' : 's'} for today'
                : 'Swamiye Saranam\nDeeksha Day Active',
            style: const TextStyle(
              fontSize: 30,
              height: 1.15,
              fontWeight: FontWeight.w900,
              color: SwamiColors.ink,
              letterSpacing: -0.7,
            ),
          ),
          if (lowBattery) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: SwamiColors.danger,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  const Icon(Icons.battery_alert_rounded, color: Colors.white),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Low Battery (${_telemetry.batteryPercent}%)! Alert sent to Admin & Guru.',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 22),
          Row(
            children: [
              Text(
                guru != null ? '${guru['batchName']}' : 'Guru Batch & Safety',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: SwamiColors.ink),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => setState(() => _tab = 2),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: const BoxDecoration(color: SwamiColors.purple, shape: BoxShape.circle),
                  child: const Icon(Icons.chat_rounded, color: Colors.white, size: 17),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 62,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _quickAvatarChip(
                  label: 'Guru',
                  bg: SwamiColors.purple.withValues(alpha: 0.16),
                  icon: Icons.temple_hindu_rounded,
                  iconColor: SwamiColors.purple,
                  onTap: () {
                    if (guru?['guruMobile'] != null) {
                      launchUrl(Uri.parse('tel:${guru!['guruMobile']}'));
                    }
                  },
                ),
                _quickAvatarChip(
                  label: '${_telemetry.batteryPercent}%',
                  bg: (lowBattery ? SwamiColors.danger : SwamiColors.sky).withValues(alpha: 0.22),
                  icon: _telemetry.isCharging ? Icons.battery_charging_full : Icons.battery_std_rounded,
                  iconColor: lowBattery ? SwamiColors.danger : SwamiColors.ink,
                  onTap: () => SwamiTelemetryService.syncNow(),
                ),
                _quickAvatarChip(
                  label: _telemetry.isGpsOn ? 'GPS ON' : 'GPS OFF',
                  bg: SwamiColors.amber.withValues(alpha: 0.28),
                  icon: _telemetry.isGpsOn ? Icons.gps_fixed_rounded : Icons.gps_off_rounded,
                  iconColor: SwamiColors.ink,
                  onTap: () => SwamiTelemetryService.syncNow(),
                ),
                _quickAvatarChip(
                  label: sleepArmed ? 'Armed' : 'Sleep',
                  bg: sleepArmed ? SwamiColors.ink : SwamiColors.pink.withValues(alpha: 0.26),
                  icon: Icons.nights_stay_rounded,
                  iconColor: sleepArmed ? SwamiColors.amber : SwamiColors.ink,
                  onTap: () async {
                    await SwamiApiService.setSleepGuard(!sleepArmed);
                    setState(() {});
                  },
                ),
                _quickAvatarChip(
                  label: 'SOS',
                  bg: SwamiColors.danger.withValues(alpha: 0.18),
                  icon: Icons.sos_rounded,
                  iconColor: SwamiColors.danger,
                  onTap: _sendSos,
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'Next Pooja & Guard',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: SwamiColors.ink),
          ),
          const SizedBox(height: 12),
          _buildStackedHeroCard(nextEvent, guru),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: sleepArmed ? SwamiColors.ink : SwamiColors.amber.withValues(alpha: 0.32),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Icon(
                            Icons.nights_stay_rounded,
                            color: sleepArmed ? SwamiColors.amber : SwamiColors.ink,
                          ),
                          Switch(
                            value: sleepArmed,
                            activeThumbColor: SwamiColors.purple,
                            onChanged: (v) async {
                              await SwamiApiService.setSleepGuard(v);
                              setState(() {});
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Night Guard',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: sleepArmed ? Colors.white : SwamiColors.ink,
                        ),
                      ),
                      Text(
                        sleepArmed ? 'Anti-Theft Armed' : 'Tap ON at Sannidhanam',
                        style: TextStyle(
                          fontSize: 11,
                          color: sleepArmed ? Colors.white70 : SwamiColors.ink.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: InkWell(
                  onTap: _sendSos,
                  borderRadius: BorderRadius.circular(24),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    height: 126,
                    decoration: BoxDecoration(
                      color: SwamiColors.pink.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: const BoxDecoration(color: SwamiColors.danger, shape: BoxShape.circle),
                          child: const Icon(Icons.sos_rounded, color: Colors.white, size: 20),
                        ),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'SOS Alert',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: SwamiColors.ink),
                            ),
                            Text(
                              'Send Live GPS now',
                              style: TextStyle(fontSize: 11, color: SwamiColors.ink),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _quickAvatarChip({
    required String label,
    required Color bg,
    required IconData icon,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(right: 14),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
              child: Icon(icon, color: iconColor, size: 21),
            ),
            const SizedBox(height: 3),
            Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: SwamiColors.ink)),
          ],
        ),
      ),
    );
  }

  Widget _buildStackedHeroCard(Map<String, dynamic>? nextEvent, Map? guru) {
    final title = nextEvent != null
        ? (nextEvent['title']?.toString() ?? 'Pooja Schedule')
        : 'Live GPS Tracking Active';
    final dt = nextEvent != null
        ? DateTime.tryParse(nextEvent['eventDate']?.toString() ?? '')?.toLocal()
        : null;
    final sub = nextEvent != null
        ? '${nextEvent['venueName'] ?? ''}${dt != null ? ' • ${DateFormat('hh:mm a').format(dt)}' : ''}'
        : _telemetry.statusText;

    return GestureDetector(
      onTap: () {
        if (nextEvent != null) {
          _openEventDetailSheet(nextEvent);
        } else {
          setState(() => _tab = 1);
        }
      },
      child: SizedBox(
        height: 206,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 18,
              right: 18,
              bottom: 0,
              child: Container(
                height: 36,
                decoration: BoxDecoration(
                  color: SwamiColors.purple.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
            ),
            Positioned(
              left: 9,
              right: 9,
              bottom: 7,
              child: Container(
                height: 44,
                decoration: BoxDecoration(
                  color: SwamiColors.purple.withValues(alpha: 0.62),
                  borderRadius: BorderRadius.circular(26),
                ),
              ),
            ),
            Positioned.fill(
              bottom: 14,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: SwamiColors.purple,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 21,
                                  fontWeight: FontWeight.w800,
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                sub,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white70, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${_telemetry.batteryPercent}%',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: SwamiColors.ink.withValues(alpha: 0.24),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.temple_hindu_rounded, color: SwamiColors.amber, size: 16),
                              const SizedBox(width: 6),
                              Text(
                                guru != null ? guru['guruName'].toString() : 'Swami Connect',
                                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        Container(
                          width: 42,
                          height: 42,
                          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                          child: const Icon(Icons.arrow_forward_rounded, color: SwamiColors.purple, size: 20),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCalendarTab() {
    final dayEvents = _eventsForDay(_selectedDay);
    final startOfWeek = _selectedDay.subtract(Duration(days: _selectedDay.weekday - 1));
    final weekDays = List.generate(7, (i) => startOfWeek.add(Duration(days: i)));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: Row(
            children: [
              _roundIconBtn(
                Icons.chevron_left_rounded,
                () => setState(() => _selectedDay = _selectedDay.subtract(const Duration(days: 7))),
              ),
              const Expanded(
                child: Text(
                  'Calendar',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: SwamiColors.ink),
                ),
              ),
              _roundIconBtn(
                Icons.chevron_right_rounded,
                () => setState(() => _selectedDay = _selectedDay.add(const Duration(days: 7))),
              ),
            ],
          ),
        ),
        Text(
          DateFormat('MMMM yyyy').format(_selectedDay),
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: SwamiColors.ink),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 76,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: weekDays.map((d) {
              final isSelected = d.year == _selectedDay.year &&
                  d.month == _selectedDay.month &&
                  d.day == _selectedDay.day;
              final hasEvents = _eventsForDay(d).isNotEmpty;
              return GestureDetector(
                onTap: () => setState(() => _selectedDay = d),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 46,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: isSelected ? SwamiColors.purple : Colors.transparent,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${d.day}',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: isSelected ? Colors.white : SwamiColors.ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        DateFormat('E').format(d),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isSelected ? Colors.white70 : SwamiColors.muted,
                        ),
                      ),
                      if (hasEvents && !isSelected)
                        Container(
                          margin: const EdgeInsets.only(top: 3),
                          width: 5,
                          height: 5,
                          decoration: const BoxDecoration(color: SwamiColors.purple, shape: BoxShape.circle),
                        ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: RefreshIndicator(
            color: SwamiColors.purple,
            onRefresh: _loadAll,
            child: dayEvents.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: SwamiColors.border),
                        ),
                        child: Column(
                          children: [
                            const Icon(Icons.event_available_rounded, size: 42, color: SwamiColors.purple),
                            const SizedBox(height: 10),
                            Text(
                              'No Pooja / Bhajana on ${DateFormat('dd MMM').format(_selectedDay)}',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Tap other dates in the strip above or pull down to refresh.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: SwamiColors.muted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 110),
                    itemCount: dayEvents.length,
                    itemBuilder: (_, idx) => _buildTimelineCard(dayEvents[idx], idx),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildTimelineCard(Map<String, dynamic> ev, int index) {
    final dt = DateTime.tryParse(ev['eventDate']?.toString() ?? '')?.toLocal();
    final timeStr = dt != null ? DateFormat('hh:mm a').format(dt) : '06:00 AM';
    final type = (ev['eventType'] ?? 'POOJA').toString();

    final isSplitCard = type == 'BHAJANA' || index % 3 == 1;
    final cardColor = type == 'POOJA'
        ? SwamiColors.pink
        : (type == 'BHAJANA'
            ? SwamiColors.peach
            : (type == 'PADI_POOJA' || type == 'ANNADANAM' ? SwamiColors.sky : SwamiColors.purple));

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: index == 0
                  ? Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                      decoration: BoxDecoration(
                        color: SwamiColors.ink,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        timeStr,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                      ),
                    )
                  : Text(
                      timeStr,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: SwamiColors.muted),
                    ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              onTap: () => _openEventDetailSheet(ev),
              child: isSplitCard
                  ? Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: SwamiColors.border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    ev['title']?.toString() ?? 'Bhajana',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: SwamiColors.ink,
                                    ),
                                  ),
                                ),
                                const Icon(Icons.more_vert_rounded, size: 18, color: SwamiColors.ink),
                              ],
                            ),
                          ),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                            color: cardColor,
                            child: Row(
                              children: [
                                const Icon(Icons.schedule_rounded, size: 15, color: SwamiColors.ink),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    '$timeStr • ${ev['venueName'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: SwamiColors.ink),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )
                  : Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: cardColor,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  ev['title']?.toString() ?? 'Pooja',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: SwamiColors.ink,
                                  ),
                                ),
                              ),
                              const Icon(Icons.more_vert_rounded, size: 18, color: SwamiColors.ink),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(Icons.schedule_rounded, size: 14, color: SwamiColors.ink),
                              const SizedBox(width: 5),
                              Text(
                                timeStr,
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: SwamiColors.ink),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Venue: ${ev['venueName'] ?? '-'}',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: SwamiColors.ink),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  void _openEventDetailSheet(Map<String, dynamic> ev) {
    final dt = DateTime.tryParse(ev['eventDate']?.toString() ?? '')?.toLocal();
    final timeBadge = dt != null ? DateFormat('dd MMM • hh:mm a').format(dt) : 'Scheduled';
    final lat = (ev['latitude'] as num?)?.toDouble();
    final lng = (ev['longitude'] as num?)?.toDouble();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(color: SwamiColors.border, borderRadius: BorderRadius.circular(4)),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _roundIconBtn(Icons.close_rounded, () => Navigator.pop(ctx)),
                _roundIconBtn(Icons.share_rounded, () {
                  Navigator.pop(ctx);
                  setState(() => _tab = 2);
                }),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: SwamiColors.ink,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Text(
                timeBadge,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              ev['title']?.toString() ?? 'Pooja / Bhajana',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: SwamiColors.ink),
            ),
            const SizedBox(height: 4),
            Text(
              ev['venueName']?.toString() ?? 'Sannidhanam Venue',
              textAlign: TextAlign.center,
              style: const TextStyle(color: SwamiColors.muted, fontSize: 13),
            ),
            const SizedBox(height: 22),
            const Text('Plan & Actions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: SwamiColors.ink)),
            const SizedBox(height: 12),
            _detailPlanCard(
              color: SwamiColors.purple,
              textColor: Colors.white,
              title: 'Venue: ${ev['venueName'] ?? '-'}',
              trailing: lat != null && lng != null ? 'Navigate →' : (ev['eventType']?.toString() ?? 'POOJA'),
              onTap: lat != null && lng != null
                  ? () => launchUrl(
                        Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng'),
                        mode: LaunchMode.externalApplication,
                      )
                  : null,
            ),
            const SizedBox(height: 10),
            _detailPlanCard(
              color: SwamiColors.amber,
              textColor: SwamiColors.ink,
              title: ev['hostName'] != null && ev['hostName'].toString().isNotEmpty
                  ? 'Host: ${ev['hostName']}'
                  : 'Deeksha Batch Gathering',
              trailing: ev['hostMobile']?.toString().isNotEmpty == true ? 'Call Host' : 'All Swamis',
              onTap: ev['hostMobile']?.toString().isNotEmpty == true
                  ? () => launchUrl(Uri.parse('tel:${ev['hostMobile']}'))
                  : null,
            ),
            const SizedBox(height: 10),
            _detailPlanCard(
              color: SwamiColors.pink,
              textColor: SwamiColors.ink,
              title: 'Share Location in Group Chat',
              trailing: 'Open Chat',
              onTap: () {
                Navigator.pop(ctx);
                setState(() => _tab = 2);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailPlanCard({
    required Color color,
    required Color textColor,
    required String title,
    required String trailing,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(color: textColor, fontWeight: FontWeight.w800, fontSize: 14),
              ),
            ),
            Text(
              trailing,
              style: TextStyle(color: textColor.withValues(alpha: 0.85), fontWeight: FontWeight.w700, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _roundIconBtn(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: SwamiColors.border),
        ),
        child: Icon(icon, color: SwamiColors.ink, size: 20),
      ),
    );
  }
  Widget _buildGroupsTab() {
    final palette = const [SwamiColors.purple, SwamiColors.sky, SwamiColors.amber, SwamiColors.pink];
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 14, 20, 10),
          child: Row(
            children: [
              Text(
                'Swami Groups',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: SwamiColors.ink),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: SwamiColors.purple,
            onRefresh: _loadAll,
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
              itemCount: _groups.length,
              itemBuilder: (_, idx) {
                final g = _groups[idx];
                final lastMsgs = g['messages'] as List?;
                final lastText = (lastMsgs != null && lastMsgs.isNotEmpty)
                    ? lastMsgs.first['content']?.toString() ?? 'Attachment'
                    : 'Tap to chat & share live location';
                final badgeColor = palette[idx % palette.length];
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: SwamiColors.border),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    leading: CircleAvatar(
                      radius: 24,
                      backgroundColor: badgeColor,
                      child: Icon(
                        g['type'] == 'ALL_SWAMIS' ? Icons.groups_rounded : Icons.temple_hindu_rounded,
                        color: badgeColor == SwamiColors.purple ? Colors.white : SwamiColors.ink,
                      ),
                    ),
                    title: Text(
                      g['name']?.toString() ?? 'Group',
                      style: const TextStyle(fontWeight: FontWeight.w800, color: SwamiColors.ink),
                    ),
                    subtitle: Text(
                      lastText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: SwamiColors.muted, fontSize: 12),
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15, color: SwamiColors.muted),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => GroupChatScreen(group: g)),
                      ).then((_) => _loadAll());
                    },
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _pickProfilePhoto() async {
    final file = await _imgPicker.pickImage(source: ImageSource.gallery, maxWidth: 800, imageQuality: 70);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final dataUri = 'data:image/jpeg;base64,${base64Encode(bytes)}';
    setState(() => _pPhotoUrl = dataUri);
    try {
      await SwamiApiService.updateProfile({'photoUrl': dataUri});
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile photo updated on Home & Profile!')),
        );
      }
    } catch (_) {}
  }

  Future<void> _pickAadhaarPdf() async {
    const typeGroup = XTypeGroup(label: 'PDF', extensions: ['pdf']);
    final xfile = await openFile(acceptedTypeGroups: [typeGroup]);
    if (xfile == null) return;
    final bytes = await xfile.readAsBytes();
    setState(() {
      _pAadhaarPdfName = xfile.name;
      _pAadhaarPdfUrl = 'data:application/pdf;base64,${base64Encode(bytes)}';
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Selected PDF: ${xfile.name} — Tap Save Profile to upload')),
      );
    }
  }

  Future<void> _saveProfile() async {
    if (_pNameCtrl.text.trim().isEmpty || _pNomNameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Swami Name and Nominee Name cannot be empty')),
      );
      return;
    }
    setState(() => _savingProfile = true);
    try {
      await SwamiApiService.updateProfile({
        'fullName': _pNameCtrl.text.trim(),
        'photoUrl': _pPhotoUrl,
        'safetyPin': _pPinCtrl.text.trim().isEmpty ? '1234' : _pPinCtrl.text.trim(),
        'deekshaDays': int.tryParse(_pDaysCtrl.text.trim()) ?? 41,
        'bloodGroup': _pBloodCtrl.text.trim(),
        'dob': _pDobCtrl.text.trim(),
        'healthNotes': _pHealthCtrl.text.trim(),
        'aadhaarLast4': _pAadhaar4Ctrl.text.trim(),
        'aadhaarPdfUrl': _pAadhaarPdfUrl,
        'aadhaarPdfName': _pAadhaarPdfName,
        'nomineeName': _pNomNameCtrl.text.trim(),
        'nomineeRelation': _pNomRelCtrl.text.trim(),
        'nomineeMobile': _pNomMobCtrl.text.trim(),
        'nomineeAddress': _pNomAddrCtrl.text.trim(),
      });
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: SwamiColors.safeGreen,
          content: Text('Profile & ID PDF saved successfully!'),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Save failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  Widget _buildProfileTab() {
    final user = SwamiApiService.currentUser ?? {};
    final prof = SwamiApiService.swamiProfile ?? {};
    final avatar = _avatarImage(_pPhotoUrl ?? user['photoUrl']);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 125),
      children: [
        Center(
          child: GestureDetector(
            onTap: _pickProfilePhoto,
            child: Stack(
              children: [
                CircleAvatar(
                  radius: 48,
                  backgroundColor: SwamiColors.purple.withValues(alpha: 0.16),
                  backgroundImage: avatar,
                  child: avatar == null
                      ? const Icon(Icons.person_rounded, size: 46, color: SwamiColors.purple)
                      : null,
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: SwamiColors.purple,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 16),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${prof['swamiCode'] ?? '-'} • ${user['mobile'] ?? ''}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: SwamiColors.muted, fontSize: 13, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 18),
        const Text('Basic & Safety Details', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: SwamiColors.ink)),
        const SizedBox(height: 10),
        TextField(controller: _pNameCtrl, decoration: const InputDecoration(labelText: 'Swami Full Name')),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _pDaysCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Deeksha Days'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _pPinCtrl,
                keyboardType: TextInputType.number,
                maxLength: 4,
                decoration: const InputDecoration(labelText: 'Anti-Theft PIN', counterText: ''),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const Text('ID PDF & Health', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: SwamiColors.ink)),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _pAadhaar4Ctrl,
                keyboardType: TextInputType.number,
                maxLength: 4,
                decoration: const InputDecoration(labelText: 'ID Last 4 Digits', counterText: ''),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _pBloodCtrl,
                decoration: const InputDecoration(labelText: 'Blood Group'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _pDobCtrl,
          keyboardType: TextInputType.datetime,
          decoration: InputDecoration(
            labelText: 'Date of Birth (as per ID, e.g. DD/MM/YYYY)',
            suffixIcon: IconButton(
              icon: const Icon(Icons.calendar_today_rounded),
              onPressed: () async {
                final now = DateTime.now();
                final picked = await showDatePicker(
                  context: context,
                  initialDate: DateTime(now.year - 25, now.month, now.day),
                  firstDate: DateTime(1920, 1, 1),
                  lastDate: now,
                );
                if (picked != null) {
                  final dd = picked.day.toString().padLeft(2, '0');
                  final mm = picked.month.toString().padLeft(2, '0');
                  final yyyy = picked.year.toString();
                  _pDobCtrl.text = '$dd/$mm/$yyyy';
                }
              },
            ),
          ),
        ),

        const SizedBox(height: 10),
        GestureDetector(
          onTap: _pickAadhaarPdf,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _pAadhaarPdfUrl != null ? SwamiColors.purple.withValues(alpha: 0.12) : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _pAadhaarPdfUrl != null ? SwamiColors.purple : SwamiColors.border),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  backgroundColor: SwamiColors.danger,
                  child: Icon(Icons.picture_as_pdf_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _pAadhaarPdfName ?? 'Upload ID Document (PDF)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, color: SwamiColors.ink),
                      ),
                      Text(
                        _pAadhaarPdfUrl != null ? 'PDF attached • Tap to replace' : 'Tap to select .pdf file',
                        style: const TextStyle(fontSize: 12, color: SwamiColors.muted),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.upload_file_rounded, color: SwamiColors.purple),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        TextField(controller: _pHealthCtrl, decoration: const InputDecoration(labelText: 'Health / Allergy Notes')),
        const SizedBox(height: 16),
        const Text('Nominee / Emergency Contact', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: SwamiColors.ink)),
        const SizedBox(height: 10),
        TextField(controller: _pNomNameCtrl, decoration: const InputDecoration(labelText: 'Nominee Full Name')),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: TextField(controller: _pNomRelCtrl, decoration: const InputDecoration(labelText: 'Relation'))),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _pNomMobCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Nominee Mobile'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(controller: _pNomAddrCtrl, decoration: const InputDecoration(labelText: 'Nominee Address')),
        const SizedBox(height: 18),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: SwamiColors.purple),
          onPressed: _savingProfile ? null : _saveProfile,
          icon: const Icon(Icons.save_rounded),
          label: Text(_savingProfile ? 'Saving Profile...' : 'Save Profile Changes'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () async {
            if (prof['sleepGuardArmed'] == true) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Turn OFF Night Guard before logging out!')),
              );
              return;
            }
            await SwamiApiService.logout();
            if (!mounted) return;
            Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const AuthScreen()));
          },
          icon: const Icon(Icons.logout_rounded, color: SwamiColors.danger),
          label: const Text('Logout', style: TextStyle(color: SwamiColors.danger, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

class _FadeIndexedStack extends StatefulWidget {
  final int index;
  final List<Widget> children;
  const _FadeIndexedStack({required this.index, required this.children});

  @override
  State<_FadeIndexedStack> createState() => _FadeIndexedStackState();
}

class _FadeIndexedStackState extends State<_FadeIndexedStack> with SingleTickerProviderStateMixin {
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
  void didUpdateWidget(covariant _FadeIndexedStack oldWidget) {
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