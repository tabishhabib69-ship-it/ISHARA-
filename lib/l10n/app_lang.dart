import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'translations.dart';

/// App display language (English or Urdu). Lives in its own file so every
/// screen shares one notifier, same idea as the theme controller.
final ValueNotifier<bool> urduNotifier = ValueNotifier<bool>(false);

const _prefKey = 'signora_app_urdu';

/// True when the app is currently shown in Urdu.
bool get isUrdu => urduNotifier.value;

/// Picks the Urdu text when the app language is Urdu, else the English text.
String tr(String en, String ur) => urduNotifier.value ? ur : en;

/// Loads the saved language. Call once at start-up.
Future<void> loadAppLanguage() async {
  final prefs = await SharedPreferences.getInstance();
  urduNotifier.value = prefs.getBool(_prefKey) ?? false;
}

/// Switches the app language and remembers it.
Future<void> setAppUrdu(bool urdu) async {
  urduNotifier.value = urdu;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_prefKey, urdu);
}

/// Translates a fixed UI string (hint text, tooltip, ...) when in Urdu.
String tl(String s) => urduNotifier.value ? translateUi(s) : s;
