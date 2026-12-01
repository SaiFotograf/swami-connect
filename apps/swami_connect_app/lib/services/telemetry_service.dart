import 'dart:async';
import 'package:battery_plus/battery_plus.dart';
import 'package:geolocator/geolocator.dart';
import 'api_service.dart';

class TelemetrySnapshot {
  final double? latitude;
  final double? longitude;
  final int batteryPercent;
  final bool isCharging;
  final bool isGpsOn;
  final DateTime? lastSyncAt;
  final String statusText;

  TelemetrySnapshot({
    this.latitude,
    this.longitude,
    required this.batteryPercent,
    required this.isCharging,
    required this.isGpsOn,
    this.lastSyncAt,
    required this.statusText,
  });
}

class SwamiTelemetryService {
  static final Battery _battery = Battery();
  static Timer? _timer;
  static StreamSubscription<BatteryState>? _batterySub;
  static bool _wasCharging = false;

  static TelemetrySnapshot latest = TelemetrySnapshot(
    batteryPercent: 100,
    isCharging: false,
    isGpsOn: true,
    statusText: 'Initializing GPS & Battery sync...',
  );

  static void Function(TelemetrySnapshot)? onUpdate;
  static void Function(String reason)? onTheftTrigger;

  static Future<Position?> getCurrentPositionSafe() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return null;

    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      return null;
    }

    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 12),
      ),
    );
  }

  static Future<void> start() async {
    stop();
    await syncNow();

    _batterySub = _battery.onBatteryStateChanged.listen((state) {
      final nowCharging = state == BatteryState.charging || state == BatteryState.full;
      final sleepArmed = SwamiApiService.swamiProfile?['sleepGuardArmed'] == true;
      if (sleepArmed && _wasCharging && !nowCharging) {
        SwamiApiService.triggerAlert(
          type: 'CHARGER_UNPLUGGED',
          message:
              'THEFT ALERT: ${SwamiApiService.currentUser?['fullName'] ?? 'Swami'} phone unplugged during Night Sleep Guard!',
          latitude: latest.latitude,
          longitude: latest.longitude,
          batteryPercent: latest.batteryPercent,
        );
        onTheftTrigger?.call('Phone unplugged during Night Sleep Guard!');
      }
      _wasCharging = nowCharging;
    });

    _timer = Timer.periodic(const Duration(seconds: 20), (_) {
      syncNow();
    });
  }

  static Future<void> syncNow() async {
    try {
      final level = await _battery.batteryLevel;
      final bState = await _battery.batteryState;
      final isCharging = bState == BatteryState.charging || bState == BatteryState.full;
      _wasCharging = isCharging;

      final gpsEnabled = await Geolocator.isLocationServiceEnabled();
      Position? pos;
      if (gpsEnabled) {
        pos = await getCurrentPositionSafe();
      }

      if (pos != null) {
        await SwamiApiService.sendTelemetry(
          latitude: pos.latitude,
          longitude: pos.longitude,
          batteryPercent: level,
          isCharging: isCharging,
          isGpsOn: true,
        );
        latest = TelemetrySnapshot(
          latitude: pos.latitude,
          longitude: pos.longitude,
          batteryPercent: level,
          isCharging: isCharging,
          isGpsOn: true,
          lastSyncAt: DateTime.now(),
          statusText: level <= 20 && !isCharging
              ? 'LOW BATTERY ($level%) - Alert sent to Admin & Guru!'
              : 'Live Tracking Active • Battery $level%',
        );
      } else {
        latest = TelemetrySnapshot(
          latitude: latest.latitude,
          longitude: latest.longitude,
          batteryPercent: level,
          isCharging: isCharging,
          isGpsOn: false,
          lastSyncAt: DateTime.now(),
          statusText: 'GPS Disabled / Permission Needed • Battery $level%',
        );
      }
      onUpdate?.call(latest);
    } catch (e) {
      latest = TelemetrySnapshot(
        latitude: latest.latitude,
        longitude: latest.longitude,
        batteryPercent: latest.batteryPercent,
        isCharging: latest.isCharging,
        isGpsOn: latest.isGpsOn,
        lastSyncAt: latest.lastSyncAt,
        statusText: 'Sync retrying... ($e)',
      );
      onUpdate?.call(latest);
    }
  }

  static void stop() {
    _timer?.cancel();
    _timer = null;
    _batterySub?.cancel();
    _batterySub = null;
  }
}