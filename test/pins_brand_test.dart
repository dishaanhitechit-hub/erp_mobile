import 'package:erp_mobile/config/access_control.dart';
import 'package:erp_mobile/config/module_registry.dart';
import 'package:erp_mobile/services/pins.dart';
import 'package:erp_mobile/theme/app_theme.dart';
import 'package:erp_mobile/widgets/edox.dart';
import 'package:erp_mobile/widgets/pp_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Pins.loadAll();
  });

  test('pins are kept on the phone, in order, up to a limit', () async {
    await Pins.modules.toggle('indent');
    await Pins.modules.toggle('order');
    Pins.modules.value = const [];
    await Pins.loadAll();
    expect(Pins.modules.value, ['indent', 'order']);
    await Pins.modules.toggle('indent');
    expect(Pins.modules.value, ['order']);
    for (var i = 0; i < Pins.most; i++) { await Pins.modules.toggle('m$i'); }
    expect(Pins.modules.value.length, Pins.most);
    expect(await Pins.modules.toggle('one more'), isFalse);
    expect(await Pins.modules.toggle('order'), isTrue); // unpinning always works
  });

  test('a pinned record is kept, found by its module and project, and limited', () async {
    final pins = RecordPins.instance;
    RecordPin p(int i, [String? project]) => RecordPin(module: 'order', id: '$i', title: 'OM-$i', sub: 'Asha Traders', project: project);
    await pins.toggle(p(1, 'DHT-101'));
    await pins.toggle(p(2, 'DHT-102'));
    pins.value = const [];
    await pins.load();
    expect(pins.has('order', 1), isTrue);
    expect(pins.has('indent', 1), isFalse);
    expect(pins.ofModule('order', 'DHT-101').map((x) => x.title), ['OM-1']);
    await pins.toggle(p(1, 'DHT-101'));
    expect(pins.has('order', 1), isFalse);
    for (var i = 10; i < 10 + RecordPins.most; i++) { await pins.toggle(p(i)); }
    expect(pins.value.length, RecordPins.most);
    expect(await pins.toggle(p(99)), isFalse);
  });

  test('pinned chats come first, the others keep their order', () async {
    await Pins.chats.toggle('3');
    await Pins.chats.toggle('1');
    expect(Pins.chats.first([1, 2, 3, 4], (x) => '$x'), [3, 1, 2, 4]);
  });

  testWidgets('press and hold a module to pin it; Undo takes it back', (t) async {
    AccessControl.role = 'user';
    AccessControl.serverPermissions = {'indent.VIEW': true};
    await t.pumpWidget(MaterialApp(home: Scaffold(body: ModuleGrid(modules: [moduleByKey('indent')!]))));
    await t.longPress(find.text('Indent'));
    await t.pumpAndSettle();
    await t.tap(find.text('Pin to Home'));
    await t.pumpAndSettle();
    expect(Pins.modules.has('indent'), isTrue);
    expect(find.byIcon(Icons.push_pin), findsOneWidget);
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(Pins.modules.has('indent'), isFalse);
  });

  testWidgets('a project tile shows the whole code, however long', (t) async {
    for (final code in ['PC0001', 'SSML', 'RML3', 'SRM3', 'SIRO', 'DHT-101', 'KOL/WB/2026/07']) {
      await t.pumpWidget(MaterialApp(home: Center(child: ProjectTile(code: code, index: 1))));
      expect(find.text(code), findsOneWidget);
      expect(t.getSize(find.byType(ProjectTile)), const Size(ProjectTile.side, ProjectTile.side));
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('the loader waits before it shows, runs, and stops cleanly', (t) async {
    await t.pumpWidget(const MaterialApp(home: EdoxLoader()));
    expect(t.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity, 0);
    await t.pump(const Duration(milliseconds: 200));
    expect(t.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity, 1);
    expect(t.binding.transientCallbackCount, greaterThan(0));
    await t.pumpWidget(const SizedBox());
    expect(t.binding.transientCallbackCount, 0);
  });

  testWidgets('splash logo and marks draw in light and dark', (t) async {
    for (final p in [AppThemes.light, AppThemes.black]) {
      AppColors.palette = p;
      await t.pumpWidget(MaterialApp(home: Column(children: [
        EdoxLogo(key: UniqueKey(), ink: Colors.black, intro: true), const EdoxMark(), const ProjectTile(code: 'DHT-101', index: 0),
      ])));
      await t.pump(const Duration(milliseconds: 500));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }
    AppColors.palette = AppThemes.light;
  });
}
