// notification_service.dart
// ===========================================================
// Real on-device notifications via flutter_local_notifications:
//   • fires actual notifications into the phone's notification tray
//   • schedules a daily practice reminder (best-effort)
//   • keeps an in-app inbox (history) shown when the user taps the bell
//
// This needs NO server — it's genuine local push. For server-sent push to
// closed apps (FCM), see the note in the chat.

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tzdata;

class AppNotification {
  final String title;
  final String body;
  final DateTime time;
  final String type; // welcome | reminder | streak | update | general
  AppNotification({
    required this.title,
    required this.body,
    required this.time,
    this.type = 'general',
  });

  Map<String, dynamic> toJson() => {
        'title': title,
        'body': body,
        'time': time.toIso8601String(),
        'type': type,
      };

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        title: j['title'] ?? '',
        body: j['body'] ?? '',
        time: DateTime.tryParse(j['time'] ?? '') ?? DateTime.now(),
        type: j['type'] ?? 'general',
      );
}

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static const _inboxKey = 'signora_notifications';
  static const _seededKey = 'signora_notif_seeded';
  bool _ready = false;

  /// Bumped every time the inbox changes — lets the inbox screen update in
  /// REAL TIME (e.g. an FCM push arriving while the list is open).
  final ValueNotifier<int> inboxVersion = ValueNotifier<int>(0);

  Future<void> init() async {
    if (_ready) return;
    try {
      const androidInit =
          AndroidInitializationSettings('@mipmap/launcher_icon');
      await _plugin.initialize(
          settings: const InitializationSettings(android: androidInit));

      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();

      tzdata.initializeTimeZones();
      try {
        final info = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(info.identifier));
      } catch (_) {/* keep default */}

      _ready = true;
    } catch (_) {
      // Never let notification setup crash the app.
    }
  }

  AndroidNotificationDetails get _androidDetails =>
      const AndroidNotificationDetails(
        'signora_general',
        'Ishara',
        channelDescription: 'Ishara updates, reminders and tips',
        importance: Importance.high,
        priority: Priority.high,
        icon: '@mipmap/launcher_icon',
      );

  /// Fire a real notification NOW (appears in the phone's tray) + log to inbox.
  Future<void> show(String title, String body, {String type = 'general'}) async {
    await init();
    try {
      final id = DateTime.now().millisecondsSinceEpoch.remainder(100000);
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(android: _androidDetails),
      );
    } catch (_) {/* ignore */}
    await _addToInbox(
        AppNotification(title: title, body: body, time: DateTime.now(), type: type));
  }

  /// Chat message / connection request notification. Uses its own channel
  /// and is NOT logged to the tips inbox (chats have their own unread list).
  Future<void> showMessage(String title, String body) async {
    await init();
    try {
      final id = DateTime.now().millisecondsSinceEpoch.remainder(100000);
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'ishara_messages',
            'Messages',
            channelDescription: 'New chat messages and connection requests',
            importance: Importance.high,
            priority: Priority.high,
            icon: '@mipmap/launcher_icon',
            category: AndroidNotificationCategory.message,
          ),
        ),
      );
    } catch (_) {/* ignore */}
  }

  /// Schedule a daily reminder at [hour]:[minute] (best-effort).
  Future<void> _scheduleDaily(
      int id, int hour, int minute, String title, String body) async {
    try {
      final now = tz.TZDateTime.now(tz.local);
      var when =
          tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
      if (when.isBefore(now)) when = when.add(const Duration(days: 1));
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: when,
        notificationDetails: NotificationDetails(android: _androidDetails),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time, // repeat daily
      );
    } catch (_) {/* scheduling unsupported on some devices — ignore */}
  }

  /// Call once on app start: seed the inbox, fire a welcome (first run only),
  /// and (re)schedule the daily reminders.
  Future<void> onAppStart() async {
    await init();
    final prefs = await SharedPreferences.getInstance();
    final seeded = prefs.getBool(_seededKey) ?? false;

    if (!seeded) {
      await _addToInbox(AppNotification(
        title: 'New: Numbers detection 🔢',
        body: 'You can now detect numbers 0–9 in the camera.',
        time: DateTime.now().subtract(const Duration(hours: 5)),
        type: 'update',
      ));
      await _addToInbox(AppNotification(
        title: 'Build your streak 🔥',
        body: 'Practice a few signs daily to keep your streak alive.',
        time: DateTime.now().subtract(const Duration(days: 1)),
        type: 'reminder',
      ));
      // One real welcome notification into the tray (show() also logs it to
      // the inbox — so it is NOT pre-seeded above, avoiding a duplicate).
      await show('Welcome to Ishara 👋',
          'Translate sign language into text & voice — anytime.',
          type: 'welcome');
      await prefs.setBool(_seededKey, true);
    }

    await _scheduleDaily(1001, 19, 0, 'Time to practice ✋',
        'Keep your streak going — practice a few signs now.');
    await _scheduleDaily(1002, 20, 30, 'Don\'t lose your streak 🔥',
        'A quick practice keeps your daily streak alive.');

    // Server push (FCM) — broadcast topic + foreground routing.
    await setupFcm();
  }

  // ── Firebase Cloud Messaging (server push) ────────────────────────────────

  /// Wire up FCM: permission, subscribe to the broadcast topic, and route
  /// incoming messages. Send a push from Firebase Console → Cloud Messaging
  /// (target Topic "all", or a specific device token from [getFcmToken]).
  Future<void> setupFcm() async {
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      await messaging.subscribeToTopic('all');
      final token = await messaging.getToken();
      debugPrint('🔑 FCM TOKEN: $token');

      // Foreground: FCM does NOT auto-display, so show it ourselves + log it.
      FirebaseMessaging.onMessage.listen((RemoteMessage msg) {
        // Chat pushes: the running app already shows these (MessagingHub).
        if (msg.data['type'] == 'chat') return;
        final n = msg.notification;
        final title = n?.title ?? msg.data['title'] ?? 'Ishara';
        final body = n?.body ?? msg.data['body'] ?? '';
        if (n != null || body.isNotEmpty) {
          show(title, body, type: 'update');
        }
      });

      // Tapped from background/terminated → record it in the inbox.
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage msg) {
        final n = msg.notification;
        if (n != null) {
          _addToInbox(AppNotification(
            title: n.title ?? 'Ishara',
            body: n.body ?? '',
            time: DateTime.now(),
            type: 'update',
          ));
        }
      });
    } catch (_) {/* never crash on messaging setup */}
  }

  Future<String?> getFcmToken() async {
    try {
      return await FirebaseMessaging.instance.getToken();
    } catch (_) {
      return null;
    }
  }

  // ── Inbox (history) ───────────────────────────────────────────────────────

  Future<void> _addToInbox(AppNotification n) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_inboxKey) ?? [];
    list.insert(0, jsonEncode(n.toJson()));
    if (list.length > 50) list.removeRange(50, list.length);
    await prefs.setStringList(_inboxKey, list);
    inboxVersion.value++; // notify any open inbox screen in real time
  }

  Future<List<AppNotification>> getInbox() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_inboxKey) ?? [];
    return list
        .map((s) {
          try {
            return AppNotification.fromJson(
                jsonDecode(s) as Map<String, dynamic>);
          } catch (_) {
            return null;
          }
        })
        .whereType<AppNotification>()
        .toList();
  }

  Future<void> clearInbox() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_inboxKey);
    inboxVersion.value++;
  }
}
