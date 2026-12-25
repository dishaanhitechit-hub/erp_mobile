import 'package:erp_mobile/widgets/flow_icons.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every icon is drawn inside its square', () {
    for (final k in FlowKind.values) {
      final b = k.path.getBounds();
      expect(b.isEmpty, isFalse, reason: k.name);
      expect(b.left >= 1 && b.top >= 1 && b.right <= 23 && b.bottom <= 23, isTrue, reason: '${k.name} $b');
    }
  });

  test('actions map to the icons of the web', () {
    expect(FlowKind.ofAction('SUBMIT'), FlowKind.submitted);
    expect(FlowKind.ofAction('REBACK'), FlowKind.sentBack);
    expect(FlowKind.ofAction('FINAL_APPROVE'), FlowKind.finalApproved);
    expect(FlowKind.ofAction('SOMETHING_NEW'), FlowKind.edited);
  });
}
