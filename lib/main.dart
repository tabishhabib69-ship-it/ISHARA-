import 'package:Signora/screens/splash_screen.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'services/notification_service.dart';
import 'services/voice_guide_service.dart';

final themeModeNotifier = ValueNotifier<ThemeMode>(ThemeMode.light);

// Must be a top-level function. FCM auto-displays notifications that carry a
// notification payload when the app is in the background/terminated.
@pragma('vm:entry-point')
Future<void> _fcmBackgroundHandler(RemoteMessage message) async {}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  FirebaseMessaging.onBackgroundMessage(_fcmBackgroundHandler);
  final prefs = await SharedPreferences.getInstance();
  final isDark = prefs.getBool('isDarkMode') ?? false;
  themeModeNotifier.value = isDark ? ThemeMode.dark : ThemeMode.light;
  // Real on-device notifications + FCM server push (permission, reminders, inbox).
  NotificationService.instance.onAppStart();
  // Accessibility: load the persisted Voice Guidance preference.
  VoiceGuideService.instance.init();
  runApp(const SignoraApp());
}

class SignoraApp extends StatelessWidget {
  const SignoraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeModeNotifier,
      builder: (context, themeMode, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Signora',
          themeMode: themeMode,
          theme: ThemeData(
            fontFamily: 'Poppins',
            useMaterial3: true,
            brightness: Brightness.light,
            scaffoldBackgroundColor: Colors.white,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF0052D4),
              brightness: Brightness.light,
            ),
          ),
          darkTheme: ThemeData(
            fontFamily: 'Poppins',
            useMaterial3: true,
            brightness: Brightness.dark,
            scaffoldBackgroundColor: const Color(0xFF0F172A),
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF0052D4),
              brightness: Brightness.dark,
            ),
            cardColor: const Color(0xFF1E293B),
            dividerColor: Colors.white12,
          ),
          home: const SplashScreen(),
        );
      },
    );
  }
}
