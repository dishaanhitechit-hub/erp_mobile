import 'package:erp_mobile/services/api_service.dart';
import 'package:erp_mobile/widgets/paged_rows.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 120 rows on a pretend server; [first] shifts when a row is added on top.
int first = 1;
bool fail = false;
final asked = <(int, int)>[];

class _List extends StatefulWidget {
  const _List({super.key});
  @override
  State<_List> createState() => _ListState();
}

class _ListState extends State<_List> with PagedRows<_List> {
  @override
  Future<PageData> fetchPage(int page, int limit) async {
    asked.add((page, limit));
    if (fail) throw ApiException('no', 500);
    final all = [for (var i = first; i <= 120; i++) {'id': i}];
    final from = (page - 1) * limit;
    return PageData(all.skip(from).take(limit).toList(), total: all.length, hasNext: from + limit < all.length);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (await reloadRows() != null && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => LoadMore(
        onMore: loadMoreRows,
        child: ListView.builder(
          itemCount: rows.length + 1,
          itemBuilder: (_, i) => i == rows.length ? moreFooter() : SizedBox(height: 60, child: Text('row ${rows[i]['id']}')),
        ),
      );
}

void main() {
  setUp(() { first = 1; fail = false; asked.clear(); });
  final key = GlobalKey<_ListState>();
  List<int> ids() => [for (final r in key.currentState!.rows) r['id'] as int];

  testWidgets('loads the next page while scrolling, never twice, and stops at the end', (t) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: _List(key: key))));
    await t.pumpAndSettle();
    expect(ids().length, 50);
    first = 0; // someone added a row: page 2 now starts one row earlier
    for (var i = 0; i < 30; i++) {
      await t.drag(find.byType(ListView), const Offset(0, -500));
      await t.pumpAndSettle();
    }
    expect(ids(), [for (var i = 1; i <= 120; i++) i]);
    expect(asked, [(1, 50), (2, 50), (3, 50)]);
  });

  testWidgets('a reload keeps what was loaded; a failed page can be tried again', (t) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: _List(key: key))));
    await t.pumpAndSettle();
    fail = true;
    await t.drag(find.byType(ListView), const Offset(0, -3000));
    await t.pumpAndSettle();
    expect(find.textContaining('Try again'), findsOneWidget);
    fail = false;
    await t.tap(find.textContaining('Try again'));
    await t.pumpAndSettle();
    expect(ids().length, 100);
    await key.currentState!.load();
    await t.pumpAndSettle();
    expect(asked.last, (1, 100));
    expect(ids().length, 100);
  });
}
