import 'package:Signora/theme/theme_controller.dart';
import 'package:Signora/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('theme mode switch flips Theme brightness and AppColors', (tester) async {
    themeModeNotifier.value = ThemeMode.dark;
    late BuildContext ctx;
    await tester.pumpWidget(ValueListenableBuilder<ThemeMode>(
      valueListenable: themeModeNotifier,
      builder: (_, mode, __) => MaterialApp(
        themeMode: mode,
        theme: ThemeData(brightness: Brightness.light),
        darkTheme: ThemeData(brightness: Brightness.dark),
        home: Builder(builder: (c) {
          ctx = c;
          return const SizedBox();
        }),
      ),
    ));
    expect(Theme.of(ctx).brightness, Brightness.dark);
    themeModeNotifier.value = ThemeMode.light;
    await tester.pumpAndSettle();
    expect(Theme.of(ctx).brightness, Brightness.light);
    AppColors.dark = false;
    expect(AppColors.textDark, const Color(0xFF1B2236));
    AppColors.dark = true;
  });
}
