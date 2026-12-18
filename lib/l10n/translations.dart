import 'translations_a.dart';
import 'translations_b.dart';
import 'translations_c.dart';
import 'translations_d.dart';

/// English -> Urdu for every fixed UI string in the app.
final Map<String, String> _all = {...uiA, ...uiB, ...uiC, ...uiD};

/// Patterns for strings that contain numbers or names.
final List<(RegExp, String Function(Match))> _patterns = [
  (RegExp(r'^(\d+) of (\d+) completed$'), (m) => '${m[2]} میں سے ${m[1]} مکمل'),
  (RegExp(r'^(\d+) of (\d+)$'), (m) => '${m[1]} / ${m[2]}'),
  (RegExp(r'^(\d+) (ASL|PSL) words · tap a word to see its sign$'),
      (m) => '${m[1]} ${m[2]} الفاظ · اشارہ دیکھنے کے لیے لفظ پر ٹیپ کریں'),
  (RegExp(r'^(\d+) day streak$'), (m) => '${m[1]} دن کا تسلسل'),
  (RegExp(r'^(\d+)% accuracy$'), (m) => '${m[1]}% درستگی'),
  (RegExp(r'^(\d+)m ago$'), (m) => '${m[1]} منٹ پہلے'),
  (RegExp(r'^(\d+)h ago$'), (m) => '${m[1]} گھنٹے پہلے'),
  (RegExp(r'^(\d+)d ago$'), (m) => '${m[1]} دن پہلے'),
  (RegExp(r'^(\d+) phrases$'), (m) => '${m[1]} جملے'),
  (RegExp(r'^(\d+) signs?$'), (m) => '${m[1]} اشارے'),
  (RegExp(r'^(.+) is typing$'), (m) => '${m[1]} لکھ رہا ہے'),
  (RegExp(r'^Say hello to (.+)$'), (m) => '${m[1]} کو سلام کہیں'),
  (RegExp(r'^Sign to (.+)$'), (m) => '${m[1]} کو اشارہ بھیجیں'),
  (RegExp(r'^Remove (.+)\?$'), (m) => '${m[1]} کو ہٹائیں؟'),
  (RegExp(r'^(.+) wants to connect with you$'), (m) => '${m[1]} آپ سے جڑنا چاہتا ہے'),
  (RegExp(r'^Replying to (.+)$'), (m) => '${m[1]} کو جواب'),
  (RegExp(r'^To (.+) · edit anything before sending$'), (m) => '${m[1]} کے لیے · بھیجنے سے پہلے کچھ بھی بدلیں'),
  (RegExp(r'^No conversations match "(.*)"$'), (m) => '"${m[1]}" سے کوئی گفتگو نہیں ملی'),
  (RegExp(r'^No match for "(.*)"$'), (m) => '"${m[1]}" کے لیے کچھ نہیں ملا'),
  (RegExp(r'^No results for "(.*)"$'), (m) => '"${m[1]}" کے لیے کوئی نتیجہ نہیں'),
  (RegExp(r'^No Ishara user matches "(.*)"\. Try their exact username or the start of their name\.$'),
      (m) => '"${m[1]}" سے کوئی اشارہ صارف نہیں ملا۔ ان کا درست یوزر نیم یا نام کا شروع آزمائیں۔'),
  (RegExp(r'^Last updated: (.+)$'), (m) => 'آخری اپ ڈیٹ: ${m[1]}'),
  (RegExp(r'^Thank you for the (\d+)★!$'), (m) => '${m[1]}★ کے لیے شکریہ!'),
  (RegExp(r'^(\d+)% (?:confidence|CONFIDENCE)$'), (m) => '${m[1]}% اعتماد'),
  (RegExp(r'^Confidence: (\d+)%$'), (m) => 'اعتماد: ${m[1]}%'),
  (RegExp(r'^(\d+) chars$'), (m) => '${m[1]} حروف'),
  (RegExp(r'^(\d+) signs a day$'), (m) => 'روزانہ ${m[1]} اشارے'),
  (RegExp(r'^(\d+) of (\d+) signs learned$'), (m) => '${m[2]} میں سے ${m[1]} اشارے سیکھے'),
  (RegExp(r'^Correct! That is "(.*)"$'), (m) => 'درست! یہ "${m[1]}" ہے'),
  (RegExp(r'^Wrong sign — you showed "(.*)"\. Try again$'), (m) => 'غلط اشارہ — آپ نے "${m[1]}" دکھایا۔ دوبارہ کوشش کریں'),
  (RegExp(r'^(.+) Model$'), (m) => '${m[1]} ماڈل'),
  (RegExp(r'^Error: (.+)$'), (m) => 'خرابی: ${m[1]}'),
  (RegExp(r'^Added "(.*)"$'), (m) => 'شامل ہوا "${m[1]}"'),
  (RegExp(r'^Detected "(.*)"$'), (m) => 'پہچانا گیا "${m[1]}"'),
  (RegExp(r'^Changed to "(.*)"$'), (m) => 'بدل کر "${m[1]}" کر دیا'),
  (RegExp(r'^Reading sign… maybe "(.*)"$'), (m) => 'اشارہ پڑھ رہا ہے… شاید "${m[1]}"'),
];

/// Urdu for [s] if known, otherwise [s] unchanged.
String translateUi(String s) {
  if (s.isEmpty) return s;
  final hit = _all[s];
  if (hit != null) return hit;
  final t = s.trim();
  if (t != s) {
    final h2 = _all[t];
    if (h2 != null) {
      final lead = s.substring(0, s.indexOf(t));
      final trail = s.substring(lead.length + t.length);
      return '$lead$h2$trail';
    }
  }
  for (final (re, f) in _patterns) {
    final m = re.firstMatch(t);
    if (m != null) return f(m);
  }
  return s;
}
