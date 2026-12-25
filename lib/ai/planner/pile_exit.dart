import '../../config/game_config.dart';
import '../../models/card.dart';
import '../../models/meld.dart';
import '../../models/player.dart';
import '../bot_decision.dart';
import '../bot_end_game_manager.dart';
import 'legal_actions.dart';

/// Finds plays that clear the current pile this turn.
///
/// Melding one card at a time by score hides these: a wild that looks wasteful
/// on its own may be the card that gets the bot to its foot.
class PileExit {
  const PileExit._();

  /// The next play of a set that leaves at most one card, or null when no such
  /// set exists. Asking again after each play finishes the set.
  static LegalCandidate? nextPlay(Player bot) {
    final hand = _GroupedHand(bot);
    final wilds = hand.wilds;
    final groups = <List<PlayingCard>>[];
    final additions = <PlayingCard>[];
    var stranded = hand.threes;
    var pairsNeedingWild = 0;

    for (final group in hand.naturals.values) {
      final extendsMeld = bot.findMeldByRank(group.first.rank) != -1;
      if (group.length >= GameConfig.minTotalCardsForMeld) {
        groups.add(group);
      } else if (extendsMeld) {
        additions.addAll(group);
      } else if (group.length == GameConfig.minNaturalCardsForMeld &&
          pairsNeedingWild < wilds.length) {
        groups.add([...group, wilds[pairsNeedingWild]]);
        pairsNeedingWild++;
      } else {
        stranded += group.length;
      }
    }

    final spareWilds = wilds.length - pairsNeedingWild;
    final unplacedWilds = spareWilds - _wildRoom(bot, groups, additions);
    if (stranded + (unplacedWilds > 0 ? unplacedWilds : 0) > 1) {
      return null;
    }

    if (groups.length > 1) {
      return LegalCandidate(
        decision: BotDecision(action: 'createMultipleMelds', data: groups),
        kind: LegalActionKind.maximalBurst,
      );
    }
    if (groups.length == 1) {
      return LegalCandidate(
        decision: BotDecision(action: 'createMeld', data: groups.single),
        kind: LegalActionKind.createMeld,
      );
    }
    if (additions.isNotEmpty) {
      return _addition(
        bot.findMeldByRank(additions.first.rank),
        additions.first,
      );
    }
    if (wilds.isNotEmpty) {
      final target = _wildTarget(bot, wilds.first);
      if (target != -1) {
        return _addition(target, wilds.first);
      }
    }
    return null;
  }

  static LegalCandidate _addition(int meldIndex, PlayingCard card) {
    return LegalCandidate(
      decision: BotDecision(
        action: 'addToMeld',
        data: <String, dynamic>{'meldIndex': meldIndex, 'card': card},
      ),
      kind: LegalActionKind.addToMeld,
    );
  }

  /// Wilds the table can still take once [groups] and [additions] are down.
  static int _wildRoom(
    Player bot,
    List<List<PlayingCard>> groups,
    List<PlayingCard> additions,
  ) {
    var room = 0;
    for (final meld in bot.melds) {
      if (!_isOnlyCleanBook(bot, meld)) {
        room += _naturals(meld.cards) - _wilds(meld.cards);
      }
    }
    for (final card in additions) {
      final meld = bot.melds[bot.findMeldByRank(card.rank)];
      room += _isOnlyCleanBook(bot, meld) ? 0 : 1;
    }
    for (final group in groups) {
      final index = bot.findMeldByRank(_rankOf(group));
      if (index == -1 || !_isOnlyCleanBook(bot, bot.melds[index])) {
        room += _naturals(group) - _wilds(group);
      }
    }
    return room;
  }

  /// Dirty piles first, nearest a book first, then the shortest natural pile.
  static int _wildTarget(Player bot, PlayingCard wild) {
    var best = -1;
    var bestScore = 0;
    for (var i = 0; i < bot.melds.length; i++) {
      final meld = bot.melds[i];
      if (!meld.canAddCard(wild) ||
          BotEndGameManager.wouldDestroyOnlyCleanBook(bot, meld, wild)) {
        continue;
      }
      final size = meld.cards.length;
      final dirty = _wilds(meld.cards) > 0;
      final score = !dirty
          ? (meld.isBook ? 1 : 20 - size)
          : (meld.isBook ? 40 : 100 + size);
      if (score > bestScore) {
        best = i;
        bestScore = score;
      }
    }
    return best;
  }

  static bool _isOnlyCleanBook(Player bot, Meld meld) =>
      meld.isClean &&
      !bot.melds.any((other) => !identical(other, meld) && other.isClean);

  static int _wilds(List<PlayingCard> cards) =>
      cards.where((card) => card.isWild).length;

  static int _naturals(List<PlayingCard> cards) =>
      cards.where((card) => !card.isWild).length;

  static CardRank _rankOf(List<PlayingCard> cards) =>
      cards.firstWhere((card) => !card.isWild).rank;
}

class _GroupedHand {
  _GroupedHand(Player bot) {
    for (final card in bot.currentHand) {
      if (card.isWild) {
        wilds.add(card);
      } else if (card.isThree) {
        threes++;
      } else {
        naturals.putIfAbsent(card.rank, () => []).add(card);
      }
    }
  }

  final naturals = <CardRank, List<PlayingCard>>{};
  final wilds = <PlayingCard>[];
  int threes = 0;
}
