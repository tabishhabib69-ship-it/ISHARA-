import 'translations_a.dart';
import 'translations_b.dart';
import 'translations_c.dart';

/// English -> Urdu for every fixed UI string in the app.
final Map<String, String> _all = {...uiA, ...uiB, ...uiC};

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
