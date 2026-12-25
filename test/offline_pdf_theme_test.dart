import 'package:erp_mobile/config/module_registry.dart';
import 'package:erp_mobile/screens/common/print_view_screen.dart';
import 'package:erp_mobile/services/offline_store.dart';
import 'package:erp_mobile/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const indent = ErpModule(key: 'indent', title: 'Indent', icon: Icons.list_alt_rounded, endpoint: '/x', detail: '/y');
  const unit = ErpModule(key: 'unit', title: 'Unit', icon: Icons.straighten_rounded, endpoint: '/x');

  test('web print URL uses the module route and record uuid', () {
    expect(webPrintUrl(indent, {'id': 3, 'uuid': 'ab-12'}), 'https://132.154.156.82/print/indent/ab-12');
    expect(webPrintUrl(indent, {'id': 3, 'indentUuid': 'zz'}), endsWith('/print/indent/zz'));
    expect(webPrintUrl(indent, {'id': 3}), isNull); // no uuid → phone-made PDF
    expect(webPrintUrl(unit, {'uuid': 'q'}), isNull); // no web print page
  });

  test('phone-made PDF builds for any record, including ₹ and item tables', () async {
    final bytes = await buildRecordPdf(indent, {
      'indentNo': 'IND-7',
      'totalAmount': 12500.5,
      'remarks': 'Urgent — cement “OPC”',
      'project': {'projectName': 'Bridge'},
      'items': [
        {'itemName': 'Cement', 'qty': 10, 'unit': 'Bag'},
        {'itemName': 'Steel', 'qty': 2, 'unit': 'MT'},
      ],
    }, 'Indent IND-7');
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(1000));
  });

  test('outbox queues offline writes, sends them in order, keeps rejected ones for the user', () async {
    SharedPreferences.setMockInitialValues({});
    final box = Outbox.instance;
    await box.clear();
    await box.add('POST', '/comm/conversations/1/messages', {'content': 'a'}, label: 'Message', tag: 'chat:1');
    await box.add('POST', '/comm/pings', {'receiverId': 2}, label: 'Ping', tag: 'ping');
    await box.add('POST', '/comm/conversations/1/messages', {'content': 'b'}, label: 'Message', tag: 'chat:1');
    expect(box.withTag('chat:1').map((i) => i.body['content']), ['a', 'b']);

    // still offline → nothing sent, nothing lost
    box.sender = (_) async => throw const OfflineException();
    await box.flush();
    expect(box.items.length, 3);

    final sent = <String>[];
    box.sender = (i) async {
      if (i.tag == 'ping') throw const RejectedException('rejected');
      sent.add('${i.body['content']}');
    };
    await box.flush();
    expect(sent, ['a', 'b']);
    // the refused ping is kept (with its reason) until the user retries or deletes it
    expect(box.items.map((i) => i.tag), ['ping']);
    expect(box.failedItems.single.failedReason, 'rejected');
  });

  test('themes switch the colours the screens read', () {
    AppColors.palette = AppThemes.dark;
    expect(AppColors.bg, AppThemes.dark.bg);
    expect(AppTheme.theme.brightness, Brightness.dark);
    AppColors.palette = AppThemes.light;
    expect(AppTheme.theme.brightness, Brightness.light);
    // every theme name of older versions still exists
    for (final id in ['classic', 'ocean', 'forest', 'midnight']) {
      expect(AppThemes.byId(id).id, id);
    }
  });

  test('every preset is readable (WCAG AA, 4.5 to 1)', () {
    double ratio(Color a, Color b) {
      final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
      return x > y ? x / y : y / x;
    }
    final low = <String>[];
    for (final p in AppThemes.all) {
      AppColors.palette = p;
      void check(String what, Color text, Color on) {
        if (ratio(text, on) < 4.5) low.add('${p.id} $what ${ratio(text, on).toStringAsFixed(2)}');
      }
      for (final (n, on) in [('card', p.bgCard), ('band', p.bg), ('field', p.inputFill)]) {
        check('text on $n', p.textPrimary, on);
        check('second on $n', p.textSecondary, on);
        check('muted on $n', p.textMuted, on);
      }
      check('accent', p.accent, p.bgCard);
      check('good', p.accent2, p.bgCard);
      check('problem', p.accent3, p.bgCard);
      check('attention', p.accent4, p.bgCard);
      check('button', AppColors.onAccent, p.accent);
      check('header', Colors.white, p.header);
    }
    AppColors.palette = AppThemes.light;
    expect(low, isEmpty);
  });

  test('a theme saved by an older version is kept, and the mode follows', () async {
    final t = ThemeController.instance;
    SharedPreferences.setMockInitialValues({'theme': 'forest'});
    await t.load();
    expect((t.value.id, t.choice), ('forest', ThemeChoice.light));
    await t.set(AppThemes.black);
    expect((t.value.id, t.choice, t.lightPreset.id), ('black', ThemeChoice.dark, 'forest'));
    await t.setChoice(ThemeChoice.light);
    expect(t.value.id, 'forest');
    await t.load(); // reads back what was saved
    expect((t.value.id, t.darkPreset.id), ('forest', 'black'));
    SharedPreferences.setMockInitialValues({});
    await t.load();
    expect(t.value.id, 'light');
  });
}
