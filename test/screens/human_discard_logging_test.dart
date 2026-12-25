import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hand_foot_game_flutter/models/card.dart';
import 'package:hand_foot_game_flutter/models/game_state.dart';
import 'package:hand_foot_game_flutter/providers/game_providers.dart';
import 'package:hand_foot_game_flutter/screens/game_screen.dart';
import 'package:hand_foot_game_flutter/services/analytics_batcher.dart';
import 'package:hand_foot_game_flutter/services/game_analytics_logger.dart';
import 'package:hand_foot_game_flutter/widgets/game_action_buttons.dart';
import 'package:hand_foot_game_flutter/widgets/game_hand_display.dart';
import 'package:hand_foot_game_flutter/widgets/playing_card_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The hand shifts when a card leaves it, so reading the selection after the
/// discard logs the neighbouring card, or fails on the last one.
void main() {
  const hand = [
    PlayingCard(suit: Suit.hearts, rank: CardRank.four),
    PlayingCard(suit: Suit.spades, rank: CardRank.nine),
    PlayingCard(suit: Suit.clubs, rank: CardRank.king),
  ];

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> expectLoggedDiscard(
    WidgetTester tester, {
    required List<PlayingCard> hand,
    required int index,
    String button = 'Discard',
  }) async {
    // Generating an ID reads device files, which never finishes in a widget test.
    SharedPreferences.setMockInitialValues({'device_id': 'test-device-id'});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Only a fresh game starts an analytics session.
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: GameScreen(testSeed: 751533)),
      ),
    );
    await settle(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(GameScreen)),
    );
    final gameState = container
        .read(gameControllerProvider)!
        .controller
        .gameState;
    gameState.players.first
      ..hasPlayedDown = true
      ..hand.clear()
      ..hand.addAll(hand);
    gameState
      ..currentPlayerIndex = 0
      ..turnPhase = TurnPhase.meld
      ..hasDrawnFromDeck = true;
    tester.element(find.byType(GameScreen)).markNeedsBuild();
    await settle(tester);

    final cards = find.descendant(
      of: find.byType(GameHandDisplay),
      matching: find.byType(PlayingCardWidget),
    );
    final target = find.byWidgetPredicate(
      (widget) => widget is PlayingCardWidget && widget.card == hand[index],
    );
    await tester.tap(
      find.descendant(of: find.byType(GameHandDisplay), matching: target).first,
    );
    expect(cards, findsNWidgets(hand.length));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(
      find.descendant(
        of: find.byType(GameActionButtons),
        matching: find.text(button),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);
    expect(gameState.discardPile.last, hand[index]);
    final logged = AnalyticsBatcher.pendingForTest(
      GameAnalyticsLogger.gameEventsCollection,
    ).where((event) => event['eventType'] == 'discardCard').last;
    expect(logged['discardedRank'], hand[index].rank.name);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  }

  testWidgets('logs the discarded card, not its neighbour', (tester) async {
    await expectLoggedDiscard(tester, hand: hand, index: 0);
  });

  testWidgets('logs the discard when it was last in the hand', (tester) async {
    await expectLoggedDiscard(tester, hand: hand, index: 2);
  });

  testWidgets('logs the discard that empties the hand pile', (tester) async {
    await expectLoggedDiscard(
      tester,
      hand: [hand.first],
      index: 0,
      button: 'Go to Foot',
    );
  });
}
