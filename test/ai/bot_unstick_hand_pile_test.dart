import 'package:flutter_test/flutter_test.dart';
import 'package:hand_foot_game_flutter/ai/bot_config.dart';
import 'package:hand_foot_game_flutter/ai/bot_discard_analyzer.dart';
import 'package:hand_foot_game_flutter/ai/bot_game_context.dart';
import 'package:hand_foot_game_flutter/ai/bot_meld_analyzer.dart';
import 'package:hand_foot_game_flutter/ai/bot_personality.dart';
import 'package:hand_foot_game_flutter/ai/enhanced_bot_ai.dart';
import 'package:hand_foot_game_flutter/ai/planner/legal_actions.dart';
import 'package:hand_foot_game_flutter/ai/planner/pile_exit.dart';
import 'package:hand_foot_game_flutter/game/game_controller.dart';
import 'package:hand_foot_game_flutter/models/card.dart';
import 'package:hand_foot_game_flutter/models/game_state.dart';
import 'package:hand_foot_game_flutter/models/meld.dart';
import 'package:hand_foot_game_flutter/models/player.dart';

import 'meld_phase_driver.dart';

/// Hands that used to leave a played-down bot on its hand pile for the rest of
/// the round.
void main() {
  group('Unstick hand pile', () {
    late EnhancedBotAI botAI;
    late GameController controller;
    late Player human;
    late Player bot;

    void deal(List<PlayingCard> cards) {
      (bot.hasPickedUpFoot ? bot.foot : bot.hand)
        ..clear()
        ..addAll(cards);
    }

    void startPhase(TurnPhase phase, {required List<PlayingCard> pile}) {
      controller.gameState
        ..turnPhase = phase
        ..hasDrawnFromDeck = phase != TurnPhase.draw
        ..discardPile.clear()
        ..discardPile.addAll(pile)
        ..discardPileFrozen = pile.last.isWild;
    }

    PlayingCard discardChoice() {
      final decision = botAI.makeDecision(bot, controller);
      expect(decision.action, 'discard');
      return decision.data as PlayingCard;
    }

    setUp(() {
      botAI = EnhancedBotAI(seed: 7);
      human = Player(id: 'human', name: 'You', type: PlayerType.human);
      bot = Player(id: 'bot', name: 'Adaptive', type: PlayerType.bot);
      controller = GameController(players: [human, bot], seed: 7);
      controller.initializeGame();
      botAI.assignPersonality(bot.id, BotPersonality.adaptive);
      controller.gameState.currentPlayerIndex = 1;
      bot.hasPlayedDown = true;
    });

    test('every bot AI change ships under its own version', () {
      expect(BotConfig.botAiVersion, '2026.12-unstick-hand-pile');
    });

    test('spends its last wilds when they complete an exit', () {
      bot.melds.addAll([
        _meld(CardRank.ace, naturals: 4),
        _meld(CardRank.queen, naturals: 3, wilds: 1),
      ]);
      deal([
        ..._cards(CardRank.king, 2),
        ..._cards(CardRank.nine, 2),
        ..._cards(CardRank.two, 2),
        ..._cards(CardRank.queen, 1),
        ..._cards(CardRank.five, 1),
      ]);
      startPhase(TurnPhase.meld, pile: _cards(CardRank.three, 1));

      playMeldPhase(botAI, controller, bot);

      expect(bot.hand.map((card) => card.rank), [CardRank.five]);
    });

    test('an exit does not dirty the only clean book', () {
      bot.melds.add(_meld(CardRank.ace, naturals: 7));
      deal([..._cards(CardRank.two, 1), ..._cards(CardRank.five, 1)]);
      startPhase(TurnPhase.meld, pile: _cards(CardRank.three, 1));

      playMeldPhase(botAI, controller, bot);

      expect(bot.melds.single.isClean, isTrue);
      expect(bot.hand, hasLength(2));
    });

    test('keeps its last wilds when they do not complete an exit', () {
      bot.melds.addAll([
        _meld(CardRank.ace, naturals: 4),
        _meld(CardRank.queen, naturals: 3, wilds: 1),
      ]);
      deal([
        ..._cards(CardRank.two, 2),
        for (final rank in _loose) ..._cards(rank, 1),
      ]);
      startPhase(TurnPhase.meld, pile: _cards(CardRank.three, 1));

      playMeldPhase(botAI, controller, bot);

      expect(bot.hand.where((card) => card.isWild), hasLength(2));
    });

    test('spends a held wild to finish a book', () {
      bot.melds.addAll([
        _meld(CardRank.ace, naturals: 7),
        _meld(CardRank.queen, naturals: 5, wilds: 1),
      ]);
      deal([
        ..._cards(CardRank.two, 1),
        for (final rank in _loose) ..._cards(rank, 1),
      ]);
      startPhase(TurnPhase.meld, pile: _cards(CardRank.three, 1));

      playMeldPhase(botAI, controller, bot);

      expect(bot.bookCount, 2);
    });

    test('a large hand opens new ranks past the usual cap', () {
      bot.melds.addAll([
        _meld(CardRank.ace, naturals: 3),
        _meld(CardRank.king, naturals: 2, wilds: 1),
        _meld(CardRank.queen, naturals: 2, wilds: 1),
        _meld(CardRank.jack, naturals: 2, wilds: 1),
      ]);
      deal([
        ..._cards(CardRank.ten, 3),
        ..._cards(CardRank.nine, 3),
        for (final rank in _loose) ..._cards(rank, 1),
      ]);
      startPhase(TurnPhase.meld, pile: _cards(CardRank.three, 1));

      playMeldPhase(botAI, controller, bot);

      expect(bot.melds, hasLength(6));
      expect(bot.hand, hasLength(_loose.length));
    });

    test('discards a loose king before breaking a pair of fours', () {
      deal([
        ..._cards(CardRank.four, 2),
        ..._cards(CardRank.king, 1),
        ..._cards(CardRank.six, 2),
      ]);
      startPhase(TurnPhase.discard, pile: _cards(CardRank.three, 1));

      expect(discardChoice().rank, CardRank.king);
    });

    test('discards the single whose rank is mostly used up', () {
      human.melds.add(_meld(CardRank.nine, naturals: 6));
      bot.melds.add(_meld(CardRank.ace, naturals: 3));
      deal([
        ..._cards(CardRank.nine, 1),
        ..._cards(CardRank.eight, 1),
        ..._cards(CardRank.king, 2),
      ]);
      startPhase(TurnPhase.discard, pile: _cards(CardRank.three, 1));

      expect(discardChoice().rank, CardRank.nine);
    });

    test('does not throw a wild to freeze the pile from the hand pile', () {
      human
        ..hasPlayedDown = true
        ..melds.add(_meld(CardRank.king, naturals: 3));
      deal([
        ..._cards(CardRank.eight, 1),
        ..._cards(CardRank.ten, 1),
        ..._cards(CardRank.ace, 1),
        ..._cards(CardRank.two, 1),
      ]);
      startPhase(
        TurnPhase.discard,
        pile: [..._cards(CardRank.seven, 13), ..._cards(CardRank.king, 1)],
      );

      expect(discardChoice().isWild, isFalse);
    });

    test('leaves the discard pile alone with only a few cards left', () {
      bot.melds.add(_meld(CardRank.ace, naturals: 3));
      final pile = [..._cards(CardRank.seven, 5), ..._cards(CardRank.king, 1)];
      deal([..._cards(CardRank.king, 2), ..._cards(CardRank.five, 1)]);
      startPhase(TurnPhase.draw, pile: pile);
      expect(botAI.makeDecision(bot, controller).action, 'drawFromDeck');

      deal([
        ..._cards(CardRank.king, 2),
        for (final rank in _loose) ..._cards(rank, 1),
      ]);
      expect(botAI.makeDecision(bot, controller).action, 'drawFromDiscard');
    });

    test(
      'on foot, a wild goes to an unfinished pile before a finished book',
      () {
        bot
          ..hasPickedUpFoot = true
          ..melds.addAll([
            _meld(CardRank.ace, naturals: 7),
            _meld(CardRank.queen, naturals: 6, wilds: 1),
            _meld(CardRank.jack, naturals: 4, wilds: 1),
          ]);
        deal([
          ..._cards(CardRank.two, 1),
          for (final rank in _loose) ..._cards(rank, 1),
        ]);
        startPhase(TurnPhase.meld, pile: _cards(CardRank.three, 1));

        playMeldPhase(botAI, controller, bot);

        expect(
          bot.melds.singleWhere((m) => m.rank == CardRank.queen).cards,
          hasLength(7),
        );
        expect(
          bot.melds.singleWhere((m) => m.rank == CardRank.jack).cards,
          hasLength(6),
        );
        expect(bot.foot.where((card) => card.isWild), isEmpty);
      },
    );

    test(
      'on foot, a wild goes to a finished book when no pile may take it',
      () {
        bot
          ..hasPickedUpFoot = true
          ..melds.addAll([
            _meld(CardRank.ace, naturals: 7),
            _meld(CardRank.queen, naturals: 6, wilds: 1),
            _meld(CardRank.jack, naturals: 4),
          ]);
        deal([
          ..._cards(CardRank.two, 1),
          for (final rank in _loose) ..._cards(rank, 1),
        ]);
        startPhase(TurnPhase.meld, pile: _cards(CardRank.three, 1));

        playMeldPhase(botAI, controller, bot);

        expect(bot.foot.map((card) => card.rank), _loose);
      },
    );

    test('discards a three before a loose single', () {
      human
        ..hasPlayedDown = true
        ..melds.add(_meld(CardRank.four, naturals: 7));
      while (human.hand.length > 9) {
        human.hand.removeLast();
      }
      deal([
        const PlayingCard(suit: Suit.spades, rank: CardRank.three),
        ..._cards(CardRank.four, 1),
        ..._cards(CardRank.nine, 2),
      ]);
      startPhase(TurnPhase.discard, pile: _cards(CardRank.seven, 1));

      expect(discardChoice().rank, CardRank.three);
    });

    test('several small melds do not count as a book for the wild reserve', () {
      bot.melds.addAll([
        _meld(CardRank.nine, naturals: 7),
        _meld(CardRank.ten, naturals: 3, wilds: 2),
      ]);
      deal([
        ..._cards(CardRank.queen, 4),
        ..._cards(CardRank.king, 4),
        ..._cards(CardRank.ace, 2),
        ..._cards(CardRank.two, 1),
        for (final rank in _loose.take(2)) ..._cards(rank, 1),
      ]);
      startPhase(TurnPhase.meld, pile: _cards(CardRank.three, 1));

      final actions =
          LegalActionGenerator(
            meldAnalyzer: BotMeldAnalyzer(),
            discardAnalyzer: BotDiscardAnalyzer(),
          ).generate(
            bot,
            BotGameContext(controller.gameState, controller),
            liveKeyRanks: const {},
            liveTop: null,
            forceSpendKeys: true,
            emptyHandPile: true,
          );

      expect(
        actions.map((action) => action.kind),
        isNot(contains(LegalActionKind.maximalBurst)),
      );
    });

    test('an exit that needs both clean books is not started', () {
      bot.melds.addAll([
        _meld(CardRank.ace, naturals: 7),
        _meld(CardRank.queen, naturals: 7),
      ]);
      deal(_cards(CardRank.two, 9));

      expect(PileExit.nextPlay(bot), isNull);
    });

    test('an exit does not count on a clean book it would complete', () {
      bot.melds.add(_meld(CardRank.ace, naturals: 6));
      deal([
        ..._cards(CardRank.ace, 1),
        ..._cards(CardRank.two, 2),
        ..._cards(CardRank.five, 1),
      ]);

      expect(PileExit.nextPlay(bot), isNull);
    });

    for (final order in [
      [CardRank.ace, CardRank.queen],
      [CardRank.queen, CardRank.ace],
    ]) {
      test(
        'an exit keeps the smaller clean book, ${order.first.name} first',
        () {
          bot.melds.addAll([
            for (final rank in order)
              _meld(rank, naturals: rank == CardRank.ace ? 7 : 9),
          ]);
          deal([..._cards(CardRank.two, 9), ..._cards(CardRank.five, 1)]);
          startPhase(TurnPhase.meld, pile: _cards(CardRank.three, 1));

          while (true) {
            final play = PileExit.nextPlay(bot);
            if (play == null) {
              break;
            }
            final data = play.decision.data as Map<String, dynamic>;
            final card = data['card'] as PlayingCard;
            expect(bot.melds[data['meldIndex'] as int].addCard(card), isTrue);
            bot.hand.remove(card);
          }

          expect(bot.hand.map((card) => card.rank), [CardRank.five]);
          expect(
            bot.melds.singleWhere((meld) => meld.isClean).rank,
            CardRank.ace,
          );
        },
      );
    }
  });
}

const _loose = [
  CardRank.four,
  CardRank.five,
  CardRank.six,
  CardRank.seven,
  CardRank.eight,
];

List<PlayingCard> _cards(CardRank rank, int count) => [
  for (var i = 0; i < count; i++)
    PlayingCard(suit: Suit.values[i % Suit.values.length], rank: rank),
];

Meld _meld(CardRank rank, {required int naturals, int wilds = 0}) =>
    Meld.createMeld([
      ..._cards(rank, naturals),
      ..._cards(CardRank.two, wilds),
    ])!;
