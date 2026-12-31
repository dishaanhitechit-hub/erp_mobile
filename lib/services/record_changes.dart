import 'package:flutter/foundation.dart';

/// Says that a record of a module was entered, changed or approved on this
/// phone, so its list and its page load again.
class RecordChanges {
  RecordChanges._();
  static final _all = <String, ValueNotifier<int>>{};
  static ValueNotifier<int> of(String module) => _all.putIfAbsent(module, () => ValueNotifier(0));
  static void tell(String module) => of(module).value++;
}

/// Not submitted yet, or sent back for correction ("Rebacked" in the DLR).
bool isOpenRecord(Map<String, dynamic> r) =>
    r['locked'] != true && const {'draft', 'reback', 'rebacked'}.contains(recordStatus(r).toLowerCase());

String recordStatus(Map<String, dynamic> r) => '${r['workflowStatus'] ?? r['indentStatus'] ?? ''}';
