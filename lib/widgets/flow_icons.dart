import 'package:flutter/material.dart';

/// What happened to a document, with the icon and colour the web uses for it
/// (workflowAction.config.js). The outlines are the same Lucide ones (ISC
/// licence), kept as path data and turned into drawings once.
enum FlowKind {
  created(Color(0xFF64748B), ['M6 22a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h8a2.4 2.4 0 0 1 1.704.706l3.588 3.588A2.4 2.4 0 0 1 20 8v12a2 2 0 0 1-2 2z', 'M14 2v5a1 1 0 0 0 1 1h5', 'M10 9H8', 'M16 13H8', 'M16 17H8']),
  submitted(Color(0xFF2563EB), ['M12 3v12', 'm17 8-5-5-5 5', 'M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4']),
  approved(Color(0xFF16A34A), ['M22 12a10 10 0 1 1-20 0a10 10 0 1 1 20 0', 'm9 12 2 2 4-4']),
  finalApproved(Color(0xFF059669), ['M5 12.6 9.8 17.4 19.2 7.4']),
  sentBack(Color(0xFFD97706), ['M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8', 'M3 3v5h5']),
  rejected(Color(0xFFDC2626), ['M22 12a10 10 0 1 1-20 0a10 10 0 1 1 20 0', 'm15 9-6 6', 'm9 9 6 6']),
  edited(Color(0xFF64748B), ['M12 3H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-7', 'M18.375 2.625a1 1 0 0 1 3 3l-9.013 9.014a2 2 0 0 1-.853.505l-2.873.84a.5.5 0 0 1-.62-.62l.84-2.873a2 2 0 0 1 .506-.852z']),
  requested(Color(0xFFD97706), ['M22 17a2 2 0 0 1-2 2H6.828a2 2 0 0 0-1.414.586l-2.202 2.202A.71.71 0 0 1 2 21.286V5a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2z', 'M12 15h.01', 'M12 7v4']),
  accepted(Color(0xFF16A34A), ['M15 5.88 14 10h5.83a2 2 0 0 1 1.92 2.56l-2.33 8A2 2 0 0 1 17.5 22H4a2 2 0 0 1-2-2v-8a2 2 0 0 1 2-2h2.76a2 2 0 0 0 1.79-1.11L12 2a3.13 3.13 0 0 1 3 3.88Z', 'M7 10v12']),
  declined(Color(0xFFDC2626), ['M9 18.12 10 14H4.17a2 2 0 0 1-1.92-2.56l2.33-8A2 2 0 0 1 6.5 2H20a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2h-2.76a2 2 0 0 0-1.79 1.11L12 22a3.13 3.13 0 0 1-3-3.88Z', 'M17 14V2']),
  cancelled(Color(0xFF64748B), ['M22 12a10 10 0 1 1-20 0a10 10 0 1 1 20 0', 'M4.929 4.929 19.07 19.071']),
  waiting(Color(0xFFD97706), ['M22 12a10 10 0 1 1-20 0a10 10 0 1 1 20 0', 'M12 6v6h4']),
  comment(Color(0xFF64748B), ['M22 17a2 2 0 0 1-2 2H6.828a2 2 0 0 0-1.414.586l-2.202 2.202A.71.71 0 0 1 2 21.286V5a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2z']),
  started(Color(0xFF2563EB), ['M5 5a2 2 0 0 1 3.008-1.728l11.997 6.998a2 2 0 0 1 .003 3.458l-12 7A2 2 0 0 1 5 19z']),
  assigned(Color(0xFF7C3AED), ['M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2', 'M13 7a4 4 0 1 1-8 0a4 4 0 1 1 8 0', 'M19 8v6', 'M22 11h-6']),
  handedOn(Color(0xFF7C3AED), ['M5 12h14', 'm12 5 7 7-7 7']),
  changed(Color(0xFF2563EB), ['M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8', 'M21 3v5h-5', 'M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16', 'M8 16H3v5']);

  final Color color;
  final List<String> _d;
  const FlowKind(this.color, this._d);

  static final _paths = <FlowKind, Path>{};

  /// In a 24 x 24 square.
  Path get path => _paths[this] ??= [for (final d in _d) svgPath(d)].fold(Path(), (a, b) => a..addPath(b, Offset.zero));

  /// Action codes of the approval history.
  static FlowKind ofAction(String a) => switch (a) {
        'CREATE' || 'DRAFT' => created,
        'SUBMIT' || 'RESUBMIT' => submitted,
        'APPROVE' => approved,
        'FINAL_APPROVE' => finalApproved,
        'REBACK' => sentBack,
        'REJECT' => rejected,
        'CANCEL' => cancelled,
        'REBACK_REQUEST' => requested,
        'REBACK_REQUEST_ACCEPTED' => accepted,
        'REBACK_REQUEST_DECLINED' => declined,
        'REBACK_REQUEST_CANCELLED' => cancelled,
        _ => edited,
      };
}

/// The path data of an SVG "d" attribute: lines, curves and arcs.
Path svgPath(String d) {
  final p = Path();
  final t = RegExp(r'[A-Za-z]|-?(?:\d+\.\d+|\.\d+|\d+)').allMatches(d).map((m) => m[0]!).toList();
  var i = 0, x = 0.0, y = 0.0, sx = 0.0, sy = 0.0, cmd = '';
  double n() => double.parse(t[i++]);
  while (i < t.length) {
    if (RegExp('[A-Za-z]').hasMatch(t[i])) cmd = t[i++];
    final rel = cmd == cmd.toLowerCase(), ox = rel ? x : 0.0, oy = rel ? y : 0.0;
    switch (cmd.toUpperCase()) {
      case 'M':
        x = ox + n(); y = oy + n(); sx = x; sy = y;
        p.moveTo(x, y);
        cmd = rel ? 'l' : 'L'; // further pairs are lines
      case 'L': x = ox + n(); y = oy + n(); p.lineTo(x, y);
      case 'H': x = ox + n(); p.lineTo(x, y);
      case 'V': y = oy + n(); p.lineTo(x, y);
      case 'C':
        final a = ox + n(), b = oy + n(), c = ox + n(), e = oy + n();
        x = ox + n(); y = oy + n();
        p.cubicTo(a, b, c, e, x, y);
      case 'A':
        final rx = n(), ry = n(), turn = n();
        // the two flags may be written without a space before the next number
        final large = n() == 1, sweep = n() == 1;
        x = ox + n(); y = oy + n();
        p.arcToPoint(Offset(x, y), radius: Radius.elliptical(rx, ry), rotation: turn, largeArc: large, clockwise: sweep);
      case 'Z': p.close(); x = sx; y = sy;
      default: throw FormatException('path command $cmd');
    }
  }
  return p;
}
