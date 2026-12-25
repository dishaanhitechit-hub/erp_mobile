import 'package:erp_mobile/screens/auth/login_screen.dart';
import 'package:erp_mobile/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> open(WidgetTester t, Map<String, Object> saved) async {
    SharedPreferences.setMockInitialValues(saved);
    t.view.devicePixelRatio = 2;
    t.view.physicalSize = const Size(640, 1200); // a small phone
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: AppTheme.theme, scrollBehavior: const AppScroll(), home: const LoginScreen()));
    await t.pumpAndSettle();
  }

  String text(WidgetTester t, int i) => t.widget<TextField>(find.byType(TextField).at(i)).controller!.text;

  testWidgets('what is typed stays while the keyboard opens, closes and the field changes', (t) async {
    await open(t, {});
    await t.tap(find.byType(TextField).first);
    await t.pump();
    t.view.viewInsets = const FakeViewPadding(bottom: 560); // keyboard comes up
    await t.pump(const Duration(milliseconds: 60));
    t.testTextInput.enterText('9000000001'); // typed while the page still moves
    await t.pumpAndSettle();
    expect(text(t, 0), '9000000001');
    await t.testTextInput.receiveAction(TextInputAction.next);
    await t.pumpAndSettle();
    t.testTextInput.enterText('secret 1');
    await t.pumpAndSettle();
    expect((text(t, 0), text(t, 1)), ('9000000001', 'secret 1'));
    t.view.viewInsets = FakeViewPadding.zero;
    await t.pumpAndSettle();
    await t.tap(find.byType(TextField).first);
    await t.pumpAndSettle();
    expect((text(t, 0), text(t, 1)), ('9000000001', 'secret 1'));
    expect(t.takeException(), isNull);
  });

  testWidgets('a returning user is greeted and can type someone else\'s name', (t) async {
    await open(t, {'last_login': 'rahul', 'last_login_name': 'Rahul'});
    expect(find.textContaining(', Rahul'), findsOneWidget);
    expect(text(t, 0), 'rahul');
    await t.enterText(find.byType(TextField).first, 'priya');
    await t.pumpAndSettle();
    expect(text(t, 0), 'priya');
    expect(find.textContaining(', Rahul'), findsNothing);
  });

  testWidgets('no list stretches at its end', (t) async {
    await t.pumpWidget(MaterialApp(scrollBehavior: const AppScroll(), home: ListView(children: const [SizedBox(height: 3000)])));
    expect(find.byType(StretchingOverscrollIndicator), findsNothing);
    await t.drag(find.byType(ListView), const Offset(0, 400));
    await t.pump();
    expect(t.state<ScrollableState>(find.byType(Scrollable)).position.pixels, 0);
  });
}
