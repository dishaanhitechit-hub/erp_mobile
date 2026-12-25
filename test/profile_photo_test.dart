import 'package:erp_mobile/screens/profile/photo_view_screen.dart';
import 'package:erp_mobile/screens/profile/profile_screen.dart';
import 'package:erp_mobile/widgets/pp_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('the photo in Profile opens large, and a tap closes it', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: ProfileScreen())));
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.byType(UserAvatar).first);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(PhotoViewScreen), findsOneWidget);
    await t.tap(find.byType(PhotoViewScreen));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(PhotoViewScreen), findsNothing);
  });
}
