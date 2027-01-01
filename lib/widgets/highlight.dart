import 'package:flutter/material.dart';

/// Words being searched, for every [HText] below. Wrapping a list (and the
/// record opened from it) is enough — rows need no extra parameters.
class SearchScope extends InheritedWidget {
  final List<String> words; // lower case
  const SearchScope({super.key, required this.words, required super.child});

  /// "tmt  Steel" → ["tmt", "steel"]
  static List<String> split(String q) => [for (final w in q.toLowerCase().split(RegExp(r'\s+'))) if (w.isNotEmpty) w];

  /// Every word of the search is in [text], in any order: "cement 53" finds "53 Grade Cement".
  static bool hits(String text, String q) {
    final t = text.toLowerCase();
    return split(q).every(t.contains);
  }

  static List<String> of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SearchScope>()?.words ?? const [];

  @override
  bool updateShouldNotify(SearchScope old) => old.words.join(' ') != words.join(' ');
}

/// Same yellow the web marks matches with. Black on yellow reads on every theme.
const _mark = TextStyle(backgroundColor: Color(0xFFFFE14D), color: Color(0xFF141414), fontWeight: FontWeight.w600);

/// [text] cut into plain and marked pieces: (piece, is a match).
List<(String, bool)> markMatches(String text, List<String> words) {
  final lower = text.toLowerCase();
  // some letters change length in lower case; then positions would not fit
  if (text.isEmpty || words.isEmpty || lower.length != text.length) return [(text, false)];
  final on = List.filled(text.length, false);
  for (final w in words) {
    if (w.isEmpty) continue;
    for (var i = lower.indexOf(w); i >= 0; i = lower.indexOf(w, i + w.length)) {
      on.fillRange(i, i + w.length, true);
    }
  }
  final out = <(String, bool)>[];
  var start = 0;
  for (var i = 1; i <= text.length; i++) {
    if (i == text.length || on[i] != on[start]) {
      out.add((text.substring(start, i), on[start]));
      start = i;
    }
  }
  return out;
}

/// Text that marks the searched words. Without a search it is a plain [Text].
class HText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextAlign? textAlign;
  const HText(this.text, {super.key, this.style, this.maxLines, this.textAlign});

  @override
  Widget build(BuildContext context) {
    final words = SearchScope.of(context);
    var parts = words.isEmpty ? const <(String, bool)>[] : markMatches(text, words);
    if (!parts.any((p) => p.$2)) {
      return Text(text, style: style, maxLines: maxLines, textAlign: textAlign, overflow: maxLines == null ? null : TextOverflow.ellipsis);
    }
    // One line only: bring a match that sits far to the right into view.
    if (maxLines == 1 && !parts.first.$2 && parts.first.$1.length > 26) {
      final lead = parts.first.$1;
      parts = [('…${lead.substring(lead.length - 14)}', false), ...parts.skip(1)];
    }
    return Text.rich(
      TextSpan(children: [for (final (s, hit) in parts) TextSpan(text: s, style: hit ? _mark : null)]),
      style: style, maxLines: maxLines, textAlign: textAlign, overflow: maxLines == null ? null : TextOverflow.ellipsis,
    );
  }
}
