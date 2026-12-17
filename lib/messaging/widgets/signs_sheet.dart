import 'package:flutter/material.dart';

import '../../screens/incoming_message_screen.dart';
import '../../services/text_to_sign_service.dart';
import '../../theme/app_colors.dart';

/// Shows [text] as signs: every word the app knows is played as an animated
/// hand, any other word is fingerspelled letter by letter. For people who
/// cannot read the message.
Future<void> showSignsSheet(BuildContext context, String text) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.backgroundDark,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _SignsSheet(text: text),
  );
}

class _SignsSheet extends StatefulWidget {
  final String text;
  const _SignsSheet({required this.text});

  @override
  State<_SignsSheet> createState() => _SignsSheetState();
}

class _SignsSheetState extends State<_SignsSheet> {
  late final Future<List<SignStep>> _steps =
      const TextToSignService().translate(widget.text);

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (_, scroll) => Column(children: [
        const SizedBox(height: 8),
        Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
                color: Colors.white24, borderRadius: BorderRadius.circular(2))),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(children: [
            const Icon(Icons.sign_language_rounded,
                color: AppColors.secondary, size: 22),
            const SizedBox(width: 8),
            const Text('In sign language',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700)),
            const Spacer(),
            IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: Colors.white70)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(widget.text,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white60, fontSize: 13)),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<SignStep>>(
            future: _steps,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              final steps = snap.data;
              if (snap.hasError || steps == null || steps.isEmpty) {
                return const Center(
                    child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Could not turn this message into signs.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70)),
                ));
              }
              return ListView.separated(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                itemCount: steps.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (_, i) => SignStepCard(step: steps[i]),
              );
            },
          ),
        ),
      ]),
    );
  }
}
