import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class SwamiNotificationService {
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static Future<void> init() async {
    if (_ready) return;
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: androidInit);
    await _plugin.initialize(settings);

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestNotificationsPermission();
    _ready = true;
  }

  static Future<void> showChatNotification({
    required String groupName,
    required String senderName,
    required String body,
  }) async {
    if (!_ready) await init();
    const androidDetails = AndroidNotificationDetails(
      'swami_group_chat_v1',
      'Swami Group Messages',
      channelDescription: 'WhatsApp-style notifications for Swami Connect group chats',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
    );
    await _plugin.show(
      DateTime.now().millisecondsSinceEpoch.remainder(100000),
      groupName,
      '$senderName: $body',
      const NotificationDetails(android: androidDetails),
    );
  }

  static Future<void> showReminderNotification({
    required String title,
    required String body,
  }) async {
    if (!_ready) await init();
    const androidDetails = AndroidNotificationDetails(
      'swami_pooja_reminders_v1',
      'Pooja & Bhajana Reminders',
      channelDescription: 'Daily Pooja and Bhajana schedule reminders',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
    );
    await _plugin.show(
      DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title,
      body,
      const NotificationDetails(android: androidDetails),
    );
  }
}