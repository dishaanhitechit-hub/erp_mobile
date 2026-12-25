import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/record_utils.dart';
import 'edox.dart';

/// Load-as-you-scroll for screens with their own rows (tasks, follow-ups,
/// daily reports, alerts). The shared module list has its own copy of this
/// because it also searches and filters.
mixin PagedRows<W extends StatefulWidget> on State<W> {
  static const pageSize = 50;

  /// The server never sends more than this in one answer.
  static const _most = 200;

  List<Map<String, dynamic>> rows = [];
  bool hasNext = false, loadingMore = false;
  String? moreError;
  int _page = 0, _gen = 0;

  Future<PageData> fetchPage(int page, int limit);

  /// First page — or, when more was already loaded, that much again, so an
  /// action on a row does not throw the reader back to the top.
  /// Returns null when a newer load has replaced this one. Throws on failure.
  Future<PageData?> reloadRows({bool fromStart = false}) async {
    final gen = ++_gen;
    final pages = fromStart ? 1 : (rows.length / pageSize).ceil().clamp(1, _most ~/ pageSize);
    PageData p;
    var got = pages;
    try {
      p = await fetchPage(1, pages * pageSize);
    } on ApiException {
      if (pages == 1) rethrow;
      p = await fetchPage(1, pageSize); // offline: the first page is what was saved
      got = 1;
    }
    if (!mounted || gen != _gen) return null;
    rows = RecordUtils.extractList(p.data);
    _page = got;
    hasNext = p.hasNext;
    loadingMore = false;
    moreError = null;
    return p;
  }

  Future<void> loadMoreRows() async {
    if (loadingMore || !hasNext || moreError != null) return;
    final gen = _gen;
    loadingMore = true; // the footer shows it already
    try {
      final p = await fetchPage(_page + 1, pageSize);
      if (!mounted || gen != _gen) return;
      final seen = {for (final r in rows) r['id']};
      setState(() {
        // a row added on the server meanwhile shifts the pages: never show one twice
        rows = [...rows, for (final r in RecordUtils.extractList(p.data)) if (r['id'] == null || !seen.contains(r['id'])) r];
        _page++;
        hasNext = p.hasNext;
        loadingMore = false;
      });
    } catch (e) {
      if (mounted && gen == _gen) setState(() { loadingMore = false; moreError = '$e'; });
    }
  }

  void retryMore() {
    setState(() => moreError = null);
    loadMoreRows();
  }

  Widget moreFooter() => MoreFooter(busy: hasNext, failed: moreError != null, onRetry: retryMore);
}

/// Calls [onMore] shortly before the end of a scrolling child is reached.
class LoadMore extends StatelessWidget {
  final VoidCallback onMore;
  final Widget child;
  const LoadMore({super.key, required this.onMore, required this.child});

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 2200) onMore();
          return false;
        },
        child: child,
      );
}

/// Last row of a paged list: a spinner while more is coming, or a retry.
class MoreFooter extends StatelessWidget {
  final bool busy, failed;
  final VoidCallback onRetry;
  const MoreFooter({super.key, required this.busy, required this.failed, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    if (failed) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Center(child: TextButton(onPressed: onRetry, child: const Text('Couldn\'t load more. Try again'))),
      );
    }
    if (!busy) return const SizedBox.shrink();
    return const Padding(
      padding: EdgeInsets.all(20),
      child: EdoxLoader(size: 30),
    );
  }
}
