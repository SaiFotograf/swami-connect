import 'dart:async';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'admin_api_service.dart';

class AdminSocketService {
  static io.Socket? _socket;
  static final Set<String> _joinedGroups = <String>{};
  static String? activeChatGroupId;

  static final StreamController<Map<String, dynamic>> _chatCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  static final StreamController<Map<String, dynamic>> _liveLocCtrl =
      StreamController<Map<String, dynamic>>.broadcast();

  static Stream<Map<String, dynamic>> get chatStream => _chatCtrl.stream;
  static Stream<Map<String, dynamic>> get liveLocationStream => _liveLocCtrl.stream;

  static void Function(Map<String, dynamic>)? onTelemetry;
  static void Function(Map<String, dynamic>)? onSecurityAlert;

  static void connect() {
    disconnect();
    final socket = io.io(
      AdminApiService.socketUrl,
      io.OptionBuilder()
          .setTransports(['websocket', 'polling'])
          .enableAutoConnect()
          .enableReconnection()
          .build(),
    );

    socket.onConnect((_) {
      if (AdminApiService.isAdmin) {
        socket.emit('join:admin', {});
      } else if (AdminApiService.managedGuruId != null) {
        socket.emit('join:guru', {'guruId': AdminApiService.managedGuruId});
      }
      for (final gid in _joinedGroups) {
        socket.emit('join:group', {'groupId': gid});
      }
    });

    socket.on('swami:telemetry', (data) {
      if (data is Map) onTelemetry?.call(Map<String, dynamic>.from(data));
    });

    socket.on('security:alert', (data) {
      if (data is Map) onSecurityAlert?.call(Map<String, dynamic>.from(data));
    });

    socket.on('chat:message', (data) {
      if (data is Map) _chatCtrl.add(Map<String, dynamic>.from(data));
    });

    socket.on('chat:live_location:update', (data) {
      if (data is Map) _liveLocCtrl.add(Map<String, dynamic>.from(data));
    });

    _socket = socket;
  }

  static void joinGroup(String groupId) {
    _joinedGroups.add(groupId);
    _socket?.emit('join:group', {'groupId': groupId});
  }

  static void joinGroups(Iterable<String> groupIds) {
    for (final gid in groupIds) {
      joinGroup(gid);
    }
  }

  static void disconnect() {
    _socket?.dispose();
    _socket = null;
  }
}