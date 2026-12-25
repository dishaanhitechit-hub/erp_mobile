import 'package:flutter/material.dart';
import '../../config/access_control.dart';
import '../../config/module_registry.dart';
import '../../config/web_paths.dart';
import '../../services/comm_notifier.dart';
import '../comm/chat_screen.dart';
import '../mis/my_tasks_screen.dart';
import '../native/ops_screens.dart' show moduleForDoc;
import 'detail_screen.dart';
import 'module_router.dart';

/// Tabs of the Communication screen.
class CommTab {
  CommTab._();
  static const chats = 0, calls = 1, pings = 2, alerts = 3, notices = 4;
}

/// Where a notification leads. One rule for a tap in the phone's tray and a
/// tap in the Alerts tab.
sealed class NotifTarget {
  const NotifTarget();

  /// [type] and [data] as the ERP stores them with every notification.
  static NotifTarget of(String type, Map data) {
    int? n(String k) => data[k] is num ? (data[k] as num).toInt() : int.tryParse('${data[k] ?? ''}');
    if (type == 'chat' && n('conversationId') != null) {
      final id = n('conversationId')!;
      return PageTarget((_) => ChatScreen(conversationId: id, title: '${data['title'] ?? 'Chat'}'));
    }
    if (AccessControl.tasksOnMobile && n('taskId') != null) return PageTarget((_) => TaskDetailScreen(id: n('taskId')!));
    if (type == 'ping') {
      final m = moduleForDoc('${data['contextModule'] ?? ''}', '');
      return n('contextRecordId') != null && m != null && m.canView ? _record(m, n('contextRecordId')!, data['contextRecordRef']) : const TabTarget(CommTab.pings);
    }
    if (type == 'dpr') return _module(moduleByKey('daily_progress_report'));
    if (type == 'announcement') return const TabTarget(CommTab.notices);
    if (type == 'chat_invite') return const TabTarget(CommTab.chats);
    if (type == 'incoming_call') return const TabTarget(CommTab.calls);
    final m = moduleForLink(data['link'] as String?);
    if (type == 'hr_notice' && n('id') != null && m != null && m.views.isNotEmpty) return _record(m.views.first, n('id')!, null);
    return _module(m);
  }

  static NotifTarget _module(ErpModule? m) => m == null || !m.available || !m.canView ? const NoTarget() : ModuleTarget(m);
  static NotifTarget _record(ErpModule m, int id, Object? no) =>
      PageTarget((_) => DetailScreen(module: m, record: {m.idKey: id, if (no != null && m.titleKey != null) m.titleKey!: no}));

  Future<void> open(BuildContext context) async {
    switch (this) {
      case PageTarget(:final builder):
        await Navigator.push(context, MaterialPageRoute(builder: builder));
      case ModuleTarget(:final module):
        await openModule(context, module);
      case TabTarget(:final tab):
        CommNotifier.instance.showTab(tab);
      case NoTarget():
        break;
    }
  }
}

class PageTarget extends NotifTarget {
  final WidgetBuilder builder;
  const PageTarget(this.builder);
}

class ModuleTarget extends NotifTarget {
  final ErpModule module;
  const ModuleTarget(this.module);
}

class TabTarget extends NotifTarget {
  final int tab;
  const TabTarget(this.tab);
}

/// Nothing to open, or not allowed for this user: the alert itself is all there is.
class NoTarget extends NotifTarget {
  const NoTarget();
}
