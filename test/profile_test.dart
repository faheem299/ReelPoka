import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reel_counter/account.dart';
import 'package:reel_counter/main.dart' show askDailyLimit;
import 'package:reel_counter/profile_page.dart';

Widget profileApp({required VoidCallback onLogout}) => MaterialApp(
      home: ProfilePage(
        onAbout: () {},
        onLogout: () async => onLogout(),
      ),
    );

void main() {
  setUp(() {
    Account.instance.me.value = const Me(id: 1, username: 'maya', photo: null);
  });

  testWidgets('shows who you are', (tester) async {
    await tester.pumpWidget(profileApp(onLogout: () {}));
    expect(find.text('maya'), findsOneWidget);
    expect(find.text('M'), findsOneWidget); // no photo yet: first letter
    expect(find.text('Add photo'), findsOneWidget);
  });

  testWidgets('log out asks first, and cancel keeps you in', (tester) async {
    var loggedOut = 0;
    await tester.pumpWidget(profileApp(onLogout: () => loggedOut++));

    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    expect(find.text('Log out?'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(loggedOut, 0);

    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await tester.pumpAndSettle();
    expect(loggedOut, 1);
  });

  testWidgets('photo options offer gallery and camera, and remove only with a photo',
      (tester) async {
    await tester.pumpWidget(profileApp(onLogout: () {}));
    await tester.tap(find.text('Add photo'));
    await tester.pumpAndSettle();
    expect(find.text('Choose from gallery'), findsOneWidget);
    expect(find.text('Take a photo'), findsOneWidget);
    expect(find.text('Remove photo'), findsNothing);

    Navigator.of(tester.element(find.text('Take a photo'))).pop();
    await tester.pumpAndSettle();
    Account.instance.me.value = const Me(id: 1, username: 'maya', photo: 5);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change photo'));
    await tester.pumpAndSettle();
    expect(find.text('Remove photo'), findsOneWidget);
  });

  group('typing a daily limit', () {
    Future<Future<int?>> show(WidgetTester tester) async {
      late Future<int?> result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => result = askDailyLimit(context, 50),
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('returns the number typed', (tester) async {
      final result = await show(tester);
      expect(find.text('50'), findsOneWidget); // starts at the current limit
      await tester.enterText(find.byType(TextField), '120');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(await result, 120);
    });

    testWidgets('refuses 0 and keeps the dialog open', (tester) async {
      final result = await show(tester);
      await tester.enterText(find.byType(TextField), '0');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a number from 1 to 1000'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await result, isNull);
    });
  });
}
