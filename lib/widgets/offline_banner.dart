import 'package:flutter/material.dart';
import '../services/offline_store.dart';
import '../theme/app_theme.dart';

/// Thin strip at the very top of every screen while offline (or while
/// queued messages are being sent). Takes the status-bar space itself.
class OfflineBanner extends StatelessWidget {
  final Widget child;
  const OfflineBanner({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([NetworkStatus.instance, Outbox.instance]),
      builder: (context, _) {
        final online = NetworkStatus.instance.online;
        final pending = Outbox.instance.waiting.length;
        final failed = Outbox.instance.failedItems.length;
        final show = !online || Outbox.instance.flushing || failed > 0;
        final top = MediaQuery.of(context).padding.top;
        if (!show) return child;
        final text = !online
            ? 'Offline • showing saved data${pending > 0 ? ' • $pending waiting to send' : ''}'
            : Outbox.instance.flushing
                ? 'Back online • sending $pending queued item${pending == 1 ? '' : 's'}…'
                : '$failed item${failed == 1 ? '' : 's'} not sent • see Profile → Offline use';
        final color = !online
            ? const Color(0xFF3A3A3A)
            : Outbox.instance.flushing
                ? AppColors.accent2
                : AppColors.accent3;
        return Column(children: [
          Material(
            color: color,
            child: Padding(
              padding: EdgeInsets.fromLTRB(12, top + 4, 12, 5),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(
                    !online
                        ? Icons.cloud_off_rounded
                        : Outbox.instance.flushing
                            ? Icons.cloud_upload_rounded
                            : Icons.error_outline_rounded,
                    size: 14,
                    color: Colors.white),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(text,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
          ),
          Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: child)),
        ]);
      },
    );
  }
}
