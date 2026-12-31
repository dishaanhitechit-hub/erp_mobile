import 'package:erp_mobile/config/access_control.dart';
import 'package:erp_mobile/services/pins.dart';
import 'package:erp_mobile/services/quick_access.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final day = DateTime(2027, 1, 20);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ModuleUse.instance.clear();
    Pins.modules.value = const [];
    ApprovalAccess.set(false);
    AccessControl.role = Roles.user;
    AccessControl.serverPermissions = {for (final k in ['indent', 'dlr', 'daily_progress_report', 'job_achievement', 'payment', 'contra', 'sale_order', 'goods_received_note']) '$k.VIEW': true};
  });
  tearDown(() { AccessControl.role = ''; AccessControl.serverPermissions = {}; Pins.modules.value = const []; });
  List<String> keys() => [for (final m in quickAccess(day)) m.key];

  test('a new user gets the entry modules first, and only what they may open', () {
    expect(keys().take(4), ['dlr', 'daily_progress_report', 'job_achievement', 'indent']);
    expect(keys(), isNot(contains('order')));
    expect(keys().length, quickPlaces);
    AccessControl.serverPermissions = {};
    expect(keys(), ['item_code', 'ledger_code']);
  });

  test('pins, then approvals, then habits, then the usual ones', () async {
    for (var i = 0; i < 3; i++) { await ModuleUse.instance.opened('contra', at: day); }
    await ModuleUse.instance.opened('payment', at: day); // once is not a habit yet
    Pins.modules.value = const ['indent'];
    ApprovalAccess.set(true);
    expect(keys().take(7), ['indent', 'my_approvals', 'contra', 'dlr', 'daily_progress_report', 'job_achievement', 'payment']);
  });

  test('old habits fade, new ones take over', () async {
    for (var i = 0; i < 4; i++) { await ModuleUse.instance.opened('contra', at: day.subtract(const Duration(days: 42))); }
    for (var i = 0; i < 2; i++) { await ModuleUse.instance.opened('payment', at: day); }
    expect(keys().first, 'payment');
    expect(ModuleUse.instance.ranked(day).last.$2, closeTo(0.5, 0.01));
  });

  test('use is remembered, and the old recent list is taken over', () async {
    await ModuleUse.instance.opened('contra', at: day);
    ModuleUse.instance.value = const {};
    await ModuleUse.instance.load();
    expect(ModuleUse.instance.value['contra']!.$1, 1);
    SharedPreferences.setMockInitialValues({'recent_modules': ['payment', 'contra']});
    await ModuleUse.instance.load();
    expect([for (final u in ModuleUse.instance.ranked()) u.$1], ['payment', 'contra']);
  });

  test('every pin is shown, even more than eight', () {
    Pins.modules.value = const ['item_code', 'ledger_code', 'unit', 'asset_code', 'bank_cash', 'terms_condition', 'cost_center_code', 'indent', 'dlr'];
    expect(keys(), Pins.modules.value);
  });
}
