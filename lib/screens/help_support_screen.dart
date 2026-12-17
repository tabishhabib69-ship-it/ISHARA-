import '../l10n/app_lang.dart';
import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import '../theme/app_colors.dart';
import '../widgets/settings_widgets.dart';
import 'email_support_screen.dart';
import 'report_problem_screen.dart';
import 'send_feedback_screen.dart';

class _Faq {
  final String q;
  final String a;
  const _Faq(this.q, this.a);
}

const List<_Faq> _faqs = [
  _Faq(
    'How does sign detection work?',
    'Ishara uses on-device computer vision to detect the shape and position of your hand in real time. It maps 21 hand landmarks to a trained model that matches them to known signs — all without sending video anywhere.',
  ),
  _Faq(
    'Why is my translation inaccurate?',
    'Accuracy drops when your hand is partly out of frame, moving too fast, or poorly lit. Hold the sign steady at chest height with your palm facing the camera, and make sure your whole hand is visible. Using the back camera gives the best results.',
  ),
  _Faq(
    'Which signs are supported?',
    'Ishara currently recognises the full ASL (American Sign Language) alphabet and numbers 0–9, plus the PSL (Pakistani Sign Language) alphabet. Common phrases and emergency signs are available in the Learn tab, with more added over time.',
  ),
  _Faq(
    'How do I switch between English and Urdu?',
    'Tap the language toggle on the Learn screen, or use the EN ↔ اردو switch inside the Translate card. Ishara remembers your last choice for next time.',
  ),
  _Faq(
    'Does Ishara work offline?',
    'Yes. All sign recognition runs entirely on your device, so the camera and Learn features work without an internet connection. You only need a connection to sync saved phrases and history across devices.',
  ),
  _Faq(
    'How do I save or star a phrase?',
    'After a translation appears, tap the star or save icon to add it to your saved phrases. You can review everything you\'ve saved from the History tab.',
  ),
  _Faq(
    'Can I use Ishara in low light?',
    'It works in moderate lighting, but very dim rooms reduce accuracy. Turn on a light or move toward a window, and keep your hand clearly separated from the background for the best detection.',
  ),
  _Faq(
    'How accurate is the recognition?',
    'On clear, well-lit signs the model recognises the ASL alphabet at around 99% and PSL at around 98% in our testing. Real-world accuracy depends on lighting, framing, and how steadily the sign is held.',
  ),
  _Faq(
    'Is my camera footage stored or kept private?',
    'Your privacy is protected. Camera frames are processed locally on your device and are never uploaded or stored on our servers. Only the translated text you choose to save is kept.',
  ),
  _Faq(
    'How do I improve detection accuracy?',
    'Use the back camera, hold your hand at chest height with the palm toward the lens, keep the whole hand in frame, and sign at a steady pace in good lighting. A plain background also helps the model focus on your hand.',
  ),
  _Faq(
    'Which devices are supported?',
    'Ishara runs on modern Android and iOS phones with a working camera. Newer devices process frames faster, giving smoother real-time recognition.',
  ),
  _Faq(
    'How do I clear my translation history?',
    'Go to Profile → Privacy & Security → Clear History. This permanently removes all your saved translations and can\'t be undone.',
  ),
];

class HelpSupportScreen extends StatefulWidget {
  const HelpSupportScreen({super.key});

  @override
  State<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends State<HelpSupportScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  int? _expanded;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<int> get _visible {
    if (_query.isEmpty) {
      return List.generate(_faqs.length, (i) => i);
    }
    final q = _query.toLowerCase();
    return [
      for (int i = 0; i < _faqs.length; i++)
        if (_faqs[i].q.toLowerCase().contains(q) ||
            _faqs[i].a.toLowerCase().contains(q))
          i
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final visible = _visible;

    return SettingsScaffold(
      title: 'Help & Support',
      children: [
        const SizedBox(height: 4),
        _searchBar(isDark),
        const SizedBox(height: 22),
        _groupLabel('FAQ', isDark),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: kSettingsCard(isDark),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: visible.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      'No results for "$_query"',
                      style: TextStyle(
                          fontFamily: 'Poppins', color: kSettingsSub(isDark)),
                    ),
                  ),
                )
              : Column(
                  children: [
                    for (int k = 0; k < visible.length; k++) ...[
                      _faqTile(visible[k], isDark),
                      if (k != visible.length - 1)
                        Divider(
                          height: 1,
                          indent: 18,
                          endIndent: 18,
                          color: Colors.grey.withValues(alpha: 0.15),
                        ),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 26),
        _groupLabel('Contact', isDark),
        const SizedBox(height: 10),
        SettingsSection(
          margin: EdgeInsets.zero,
          children: [
            SettingsTile(
              icon: Icons.mail_outline_rounded,
              title: 'Email Support',
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const EmailSupportScreen())),
            ),
            SettingsTile(
              icon: Icons.report_problem_outlined,
              title: 'Report a Problem',
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const ReportProblemScreen())),
            ),
            SettingsTile(
              icon: Icons.chat_bubble_outline_rounded,
              title: 'Send Feedback',
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const SendFeedbackScreen())),
            ),
          ],
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _searchBar(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: kSettingsCard(isDark),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: TextField(
        controller: _searchCtrl,
        onChanged: (v) => setState(() => _query = v.trim()),
        style: TextStyle(
            fontFamily: 'Poppins', fontSize: 14, color: kSettingsTitle(isDark)),
        decoration: InputDecoration(
          hintText: tl('Search help topics'),
          hintStyle: TextStyle(
              fontFamily: 'Poppins', color: kSettingsSub(isDark), fontSize: 14),
          prefixIcon: Icon(Icons.search_rounded, color: kSettingsSub(isDark)),
          suffixIcon: _query.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.close_rounded,
                      size: 18, color: kSettingsSub(isDark)),
                  onPressed: () {
                    _searchCtrl.clear();
                    setState(() => _query = '');
                  },
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 16),
        ),
      ),
    );
  }

  Widget _groupLabel(String text, bool isDark) => Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Text(
          text.toUpperCase(),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: kSettingsSub(isDark),
            fontFamily: 'Poppins',
          ),
        ),
      );

  Widget _faqTile(int index, bool isDark) {
    final faq = _faqs[index];
    final isOpen = _expanded == index;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        key: ValueKey(index),
        initiallyExpanded: isOpen,
        onExpansionChanged: (open) =>
            setState(() => _expanded = open ? index : null),
        tilePadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
        childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        iconColor: AppColors.primary,
        collapsedIconColor: kSettingsSub(isDark),
        title: Text(
          faq.q,
          style: TextStyle(
            fontFamily: 'Poppins',
            fontWeight: FontWeight.w600,
            fontSize: 14,
            color: kSettingsTitle(isDark),
          ),
        ),
        children: [
          Text(
            faq.a,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 13,
              height: 1.6,
              color: kSettingsSub(isDark),
            ),
          ),
        ],
      ),
    );
  }
}
