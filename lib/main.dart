import 'package:Signora/firebase_options.dart';
import 'package:Signora/screens/splash_screen.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:Signora/services/incoming_share_service.dart';
import 'package:Signora/theme/app_colors.dart';
import 'package:Signora/theme/theme_controller.dart';
import 'package:Signora/l10n/app_lang.dart';
import 'package:Signora/services/notification_service.dart';
import 'package:Signora/messaging/messaging_hub.dart';

void _rebuildAll(Element el) {
  el.markNeedsBuild();
  el.visitChildren(_rebuildAll);
}

// Must be a top-level function. FCM auto-displays notifications that carry a
// notification payload when the app is in the background/terminated.
@pragma('vm:entry-point')
Future<void> _fcmBackgroundHandler(RemoteMessage message) async {}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Portrait only: also stops Android's floating rotate button.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (!kIsWeb) FirebaseMessaging.onBackgroundMessage(_fcmBackgroundHandler);
  // Saved theme choice (dark by default).
  await loadThemeMode();
  // Saved display language (English by default).
  await loadAppLanguage();
  // Real on-device notifications + FCM server push (permission, reminders, inbox).
  NotificationService.instance.onAppStart();
  // Text shared into the app from WhatsApp etc.
  IncomingShareService.instance.init();
  // Messaging: presence, delivery receipts, unread badges, notifications.
  MessagingHub.instance.init();
  runApp(const SignoraApp());
}

bool _lastUrdu = false;

class SignoraApp extends StatelessWidget {
  const SignoraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: urduNotifier,
      builder: (context, urdu, _) => _buildApp(urdu),
    );
  }

  Widget _buildApp(bool urdu) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeModeNotifier,
      builder: (context, themeMode, _) {
        final changed = AppColors.dark != (themeMode == ThemeMode.dark) ||
            _lastUrdu != urdu;
        _lastUrdu = urdu;
        AppColors.dark = themeMode == ThemeMode.dark;
        // Colours come from AppColors getters, so repaint every widget.
        if (changed) {
          WidgetsBinding.instance.addPostFrameCallback(
              (_) => WidgetsBinding.instance.rootElement?.visitChildren(_rebuildAll));
        }
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Ishara',
          themeMode: themeMode,
          theme: ThemeData(
            fontFamily: 'Poppins',
            useMaterial3: true,
            brightness: Brightness.light,
            scaffoldBackgroundColor: const Color(0xFFF4F2FF),
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF7567F8),
              brightness: Brightness.light,
            ),
            cardColor: Colors.white,
            dividerColor: Colors.black12,
          ),
          darkTheme: ThemeData(
            fontFamily: 'Poppins',
            useMaterial3: true,
            brightness: Brightness.dark,
            scaffoldBackgroundColor: const Color(0xFF10172A),
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF5646D8),
              brightness: Brightness.dark,
            ),
            cardColor: const Color(0xFF293044),
            dividerColor: Colors.white12,
          ),
          // Phones with a big system font size otherwise overflow fixed-height
          // widgets (bottom nav, cards). Cap the scale so layouts stay intact.
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            final dark = Theme.of(context).brightness == Brightness.dark;
            return AnnotatedRegion<SystemUiOverlayStyle>(
              // Status bar icons must contrast with the page: dark icons on
              // the light theme, light icons on the dark theme.
              value: SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness:
                    dark ? Brightness.light : Brightness.dark,
                statusBarBrightness: dark ? Brightness.dark : Brightness.light,
              ),
              child: MediaQuery(
                data: mq.copyWith(
                  textScaler: mq.textScaler.clamp(
                      minScaleFactor: 0.85, maxScaleFactor: 1.15),
                ),
                child: child ?? const SizedBox.shrink(),
              ),
            );
          },
          home: const SplashScreen(),
        );
      },
    );
  }
}
