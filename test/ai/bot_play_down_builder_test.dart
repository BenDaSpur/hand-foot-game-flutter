import 'package:flutter_test/flutter_test.dart';
import 'package:hand_foot_game_flutter/ai/bot_meld_analyzer.dart';
import 'package:hand_foot_game_flutter/models/card.dart';
import 'package:hand_foot_game_flutter/models/meld.dart';
import 'package:hand_foot_game_flutter/models/player.dart';

const _joker = PlayingCard(rank: CardRank.joker);
const _two = PlayingCard(suit: Suit.hearts, rank: CardRank.two);

List<PlayingCard> _of(CardRank rank, int count) => [
  for (var i = 0; i < count; i++)
    PlayingCard(suit: Suit.values[i % Suit.values.length], rank: rank),
];

void main() {
  final analyzer = BotMeldAnalyzer();

  Player botWith(List<PlayingCard> hand) =>
      Player(id: 'bot', name: 'Bot', type: PlayerType.bot)..dealHand(hand);

  List<List<PlayingCard>> playDown(
    List<PlayingCard> hand,
    int requirement, {
    CardRank? holdPairOf,
  }) {
    final bot = botWith(hand);
    final melds = analyzer.findBestPlayDownCombination(
      bot,
      requirement,
      holdPairOf: holdPairOf,
    );
    expect(melds.every((meld) => Meld.createMeld(meld) != null), isTrue);
    expect(analyzer.combinationFitsHand(bot.currentHand, melds), isTrue);
    if (melds.isNotEmpty) {
      expect(
        analyzer.calculateTotalMeldValue(melds),
        greaterThanOrEqualTo(requirement),
      );
    }
    return melds;
  }

  int wildsIn(List<List<PlayingCard>> melds) =>
      melds.expand((meld) => meld).where((card) => card.isWild).length;

  test('gives each pair its own wild', () {
    final melds = playDown([
      ..._of(CardRank.king, 2),
      ..._of(CardRank.queen, 2),
      ..._of(CardRank.jack, 2),
      _two,
      _joker,
      _two,
    ], 120);

    expect(melds, hasLength(3));
    expect(wildsIn(melds), 3);
  });

  test('adds wilds to three naturals when points are short', () {
    final melds = playDown([
      ..._of(CardRank.ace, 3),
      ..._of(CardRank.four, 1),
      _two,
    ], 80);

    expect(melds, hasLength(1));
    expect(melds.single, hasLength(4));
  });

  test('spends no wilds when naturals meet the requirement', () {
    final melds = playDown([
      ..._of(CardRank.ace, 3),
      ..._of(CardRank.king, 2),
      _joker,
      _two,
    ], 60);

    expect(wildsIn(melds), 0);
  });

  test('keeps jokers when a two is enough', () {
    final melds = playDown([..._of(CardRank.ace, 2), _joker, _two], 60);

    expect(melds.single.where((card) => card.isWild).single.isJoker, isFalse);
  });

  test('returns nothing when no legal play-down exists', () {
    expect(playDown([..._of(CardRank.ace, 2), _two], 90), isEmpty);
    expect(playDown([_joker, _joker, _joker, _two], 60), isEmpty);
    expect(playDown([..._of(CardRank.king, 1), _joker, _joker], 60), isEmpty);
  });

  test('can hold a pair of the rank on top of the discard pile', () {
    final hand = [
      ..._of(CardRank.ace, 3),
      ..._of(CardRank.king, 3),
      ..._of(CardRank.queen, 3),
    ];

    final melds = playDown(hand, 60, holdPairOf: CardRank.ace);

    expect(melds.expand((meld) => meld).map((c) => c.rank).toSet(), {
      CardRank.king,
      CardRank.queen,
    });
  });
}
