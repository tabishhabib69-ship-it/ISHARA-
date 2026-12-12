import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:Signora/screens/incoming_message_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The speech plugins don't exist in the test VM: answer their channels.
  setUp(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in const [
      'xyz.luan/audioplayers',
      'xyz.luan/audioplayers.global',
      'xyz.luan/audioplayers.global/events',
      'flutter_tts',
    ]) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (_) async => null);
    }
  });

  testWidgets('shared text shows signs: known word demo + fingerspelling',
      (tester) async {
    // Tall screen so every sign card is built (lists build lazily).
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
        home: IncomingMessageScreen(initialText: 'thank you qzx')));
    await tester.pump(); // start translate
    // Word demo JSON is read from the real asset bundle (real IO, not fake time).
    for (var i = 0;
        i < 30 && find.text('In sign language').evaluate().isEmpty;
        i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
      await tester.pump();
    }

    expect(find.text('Incoming message'), findsOneWidget);
    expect(find.text('In sign language'), findsOneWidget);
    expect(find.text('spelled out'), findsOneWidget); // "qzx"
    expect(find.byType(CustomPaint), findsWidgets); // animated hand demo

    // The text box holds the shared message.
    expect(find.text('thank you qzx'), findsOneWidget);
  });

  testWidgets('Paste copied message fills the box and shows signs', (tester) async {
    // Fake the system clipboard.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? <String, dynamic>{'text': 'thank you qzx'}
          : null,
    );
    await tester.pumpWidget(const MaterialApp(home: IncomingMessageScreen()));
    await tester.pump();
    await tester.tap(find.text('Paste copied message'));
    await tester.pump();
    for (var i = 0;
        i < 30 && find.text('In sign language').evaluate().isEmpty;
        i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
      await tester.pump();
    }
    expect(find.text('thank you qzx'), findsOneWidget);
    expect(find.text('In sign language'), findsOneWidget);
  });

  testWidgets('empty screen asks for a message', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: IncomingMessageScreen()));
    await tester.pump();
    expect(find.textContaining('Show signs'), findsWidgets);
    expect(find.text('In sign language'), findsNothing);
  });
}
