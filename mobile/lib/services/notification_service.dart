import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const String channelId = 'sup_messages_v2';
  static const String channelName = 'رسائل sup الجديدة';
  static const String channelDesc = 'إشعارات فورية عند وصول رسالة مجهولة جديدة';

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<bool> init({bool requestPermission = true}) async {
    if (_initialized) {
      if (requestPermission) {
        final androidImpl = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
        await androidImpl?.requestNotificationsPermission();
      }
      return true;
    }
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const settings = InitializationSettings(android: androidInit);
      await _plugin.initialize(settings);

      final androidImpl = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.createNotificationChannel(
        const AndroidNotificationChannel(
          channelId,
          channelName,
          description: channelDesc,
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
        ),
      );
      if (requestPermission) {
        await androidImpl?.requestNotificationsPermission();
      }
      _initialized = true;
      return true;
    } catch (e) {
      debugPrint('[NotificationService] init error: $e');
      return false;
    }
  }

  Future<bool> showNewMessage(String messageBody, {String title = 'رسالة مجهولة جديدة 💌'}) async {
    try {
      if (!_initialized) {
        final ok = await init(requestPermission: false);
        if (!ok) return false;
      }
      const androidDetails = AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDesc,
        importance: Importance.max,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
        ticker: 'رسالة جديدة على sup',
      );
      const details = NotificationDetails(android: androidDetails);
      await _plugin.show(
        DateTime.now().millisecondsSinceEpoch.remainder(100000),
        title,
        messageBody,
        details,
      );
      return true;
    } catch (e) {
      debugPrint('[NotificationService] show error: $e');
      return false;
    }
  }
}
