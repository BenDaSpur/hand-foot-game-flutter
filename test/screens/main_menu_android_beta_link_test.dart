@Tags(['widget'])
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hand_foot_game_flutter/config/project_links.dart';
import 'package:hand_foot_game_flutter/screens/main_menu_screen.dart';
import 'package:hand_foot_game_flutter/services/learn_to_play_preferences.dart';
import 'package:hand_foot_game_flutter/theme/balatro_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      LearnToPlayPreferences.offerDismissedKey: true,
    });
  });

  testWidgets('main menu hides Android beta link when disabled', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: BalatroTheme.darkTheme,
        home: const MainMenuScreen(showAndroidBeta: false),
      ),
    );
    await tester.pump();

    expect(find.text('Join Android beta'), findsNothing);
  });

  testWidgets('Join Android beta opens group-first dialog', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: BalatroTheme.darkTheme,
        home: MainMenuScreen(
          showAndroidBeta: true,
          urlLauncher: (_) async => true,
        ),
      ),
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Join Android beta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Join Android beta'));
    await tester.pumpAndSettle();

    expect(find.text('1. Join group'), findsOneWidget);
    expect(find.text("I've joined — get the app"), findsOneWidget);
    expect(
      find.textContaining('joining our Google Group first'),
      findsOneWidget,
    );
  });

  testWidgets('Join group opens Google Group URL', (WidgetTester tester) async {
    Uri? launchedUri;
    var launchCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: BalatroTheme.darkTheme,
        home: MainMenuScreen(
          showAndroidBeta: true,
          urlLauncher: (uri) async {
            launchCalls++;
            launchedUri = uri;
            return true;
          },
        ),
      ),
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Join Android beta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Join Android beta'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('1. Join group'));
    await tester.pumpAndSettle();

    expect(launchCalls, 1);
    expect(launchedUri, Uri.parse(ProjectLinks.androidClosedTestingGroup));
  });

  testWidgets("I've joined opens Play opt-in URL", (WidgetTester tester) async {
    Uri? launchedUri;
    var launchCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: BalatroTheme.darkTheme,
        home: MainMenuScreen(
          showAndroidBeta: true,
          urlLauncher: (uri) async {
            launchCalls++;
            launchedUri = uri;
            return true;
          },
        ),
      ),
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Join Android beta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Join Android beta'));
    await tester.pumpAndSettle();

    await tester.tap(find.text("I've joined — get the app"));
    await tester.pumpAndSettle();

    expect(launchCalls, 1);
    expect(launchedUri, Uri.parse(ProjectLinks.androidClosedTestingOptIn));
  });

  testWidgets('Join group tap does not crash when launch fails', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: BalatroTheme.darkTheme,
        home: MainMenuScreen(
          showAndroidBeta: true,
          urlLauncher: (_) async => false,
        ),
      ),
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Join Android beta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Join Android beta'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('1. Join group'));
    await tester.pump();

    expect(
      find.text('Could not open the Google Group. Try again later.'),
      findsOneWidget,
    );
  });
}
