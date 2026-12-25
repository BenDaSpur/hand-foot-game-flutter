import 'dart:math';

import 'package:hand_foot_game_flutter/config/game_config.dart';
import 'package:hand_foot_game_flutter/game/game_controller.dart';
import 'package:hand_foot_game_flutter/models/card.dart';
import 'package:hand_foot_game_flutter/models/game_state.dart';
import 'package:hand_foot_game_flutter/models/meld.dart';
import 'package:hand_foot_game_flutter/models/player.dart';

/// Stand-in for the human seat in bot simulations.
///
/// A human usually ends the round, so all-bot tables run longer than real games
/// and overstate how often bots reach the foot. This player is tuned to the
/// pace of 112 finished production games (550 human rounds): about 21 turns
/// per round, on the foot by turn 12, 95% of rounds reaching the foot. It
/// deliberately shares no code with `lib/ai`, so the yardstick stays the same
/// when the bots change.
class HumanLikePlayer {
  HumanLikePlayer({required int seed}) : _random = Random(seed);

  /// Chance per turn of taking a legal play-down. Humans often wait.
  static const _playDownChance = 0.6;

  /// Chance per turn of noticing that the hand can be cleared.
  static const _exitChance = 0.75;

  /// Chance of playing a natural that fits an open meld off the foot.
  static const _addNaturalChance = 0.7;

  /// Chance of taking a pile that can be unlocked.
  static const _unlockChance = 0.75;

  final Random _random;

  /// Plays one full turn. Returns true when it took the discard pile.
  bool takeTurn(GameController controller, Player player) {
    final state = controller.gameState;
    final tookPile = _takePile(controller);
    if (!tookPile && !controller.drawFromDeck()) {
      return false;
    }
    if (!player.hasPlayedDown) {
      if (_random.nextDouble() < _playDownChance) {
        _playDown(controller, player);
      }
    }
    if (player.hasPlayedDown && _isPlaying(state, player)) {
      _meld(controller, player);
    }
    if (_isPlaying(state, player) && player.currentHand.isNotEmpty) {
      controller.discardCard(_chooseDiscard(player));
    }
    return tookPile;
  }

  bool _isPlaying(GameState state, Player player) =>
      state.phase == GamePhase.playing &&
      identical(state.currentPlayer, player);

  bool _takePile(GameController controller) =>
      controller.gameState.canUnlockDiscard() &&
      _random.nextDouble() < _unlockChance &&
      controller.unlockDiscardPile();

  void _playDown(GameController controller, Player player) {
    final hand = _Hand(player);
    final wilds = List<PlayingCard>.from(hand.wilds);
    final melds = <List<PlayingCard>>[];
    var points = 0;
    final needed = controller.gameState.playDownRequirement;

    void addMeld(List<PlayingCard> cards) {
      melds.add(cards);
      points += _points(cards);
    }

    final triples = hand.groups.where((g) => g.length >= 3).toList()
      ..sort((a, b) => _points(b).compareTo(_points(a)));
    final pairs = hand.groups.where((g) => g.length == 2).toList()
      ..sort((a, b) => _points(b).compareTo(_points(a)));
    for (final group in triples) {
      if (points < needed) {
        addMeld([...group]);
      }
    }
    for (final pair in pairs) {
      if (points < needed && wilds.isNotEmpty) {
        addMeld([...pair, wilds.removeLast()]);
      }
    }
    for (final meld in melds) {
      while (points < needed && wilds.isNotEmpty && _takesWild(meld)) {
        final wild = wilds.removeLast();
        meld.add(wild);
        points += wild.pointValue;
      }
    }
    if (points >= needed) {
      _playGroups(controller, player, melds);
    }
  }

  void _meld(GameController controller, Player player) {
    final onFoot = player.hasPickedUpFoot;
    if ((!onFoot || player.canGoOutWithBooks) &&
        _random.nextDouble() < _exitChance) {
      final exit = _findExit(player);
      if (exit != null) {
        _play(controller, player, exit);
        if (!onFoot && player.hasPickedUpFoot) {
          _meld(controller, player);
        }
        return;
      }
    }

    for (final card in List<PlayingCard>.from(player.currentHand)) {
      final index = _meldIndex(player, card.rank);
      if (!card.isWild &&
          index >= 0 &&
          (onFoot || _random.nextDouble() < _addNaturalChance)) {
        controller.addCardToMeld(index, card);
        if (!_isPlaying(controller.gameState, player)) {
          return;
        }
      }
    }
    for (final group in _Hand(player).groups) {
      if (group.length >= 3 && _meldIndex(player, group.first.rank) < 0) {
        controller.createMeld(group);
      }
    }
    _finishBooks(controller, player);
  }

  /// Wilds go on piles they finish, or on the foot onto a growing dirty pile.
  void _finishBooks(GameController controller, Player player) {
    var played = true;
    while (played && _isPlaying(controller.gameState, player)) {
      played = false;
      final wilds = _Hand(player).wilds;
      if (wilds.isEmpty) {
        return;
      }
      for (var i = 0; i < player.melds.length && !played; i++) {
        final meld = player.melds[i];
        final size = meld.cards.length;
        final dirty = meld.cards.any((card) => card.isWild);
        final missing = GameConfig.bookSize - size;
        final wanted =
            missing > 0 &&
            missing <= (player.hasPickedUpFoot ? 3 : 1) &&
            (dirty || player.hasCleanBook);
        if (wanted && meld.canAddCard(wilds.first)) {
          played = controller.addCardToMeld(i, wilds.first);
        }
      }
    }
    if (player.hasPickedUpFoot && _isPlaying(controller.gameState, player)) {
      final hand = _Hand(player);
      final hasDirtyPile = player.melds.any(
        (meld) => meld.cards.any((card) => card.isWild),
      );
      for (final group in hand.groups) {
        if (!hasDirtyPile &&
            group.length == 2 &&
            hand.wilds.isNotEmpty &&
            _meldIndex(player, group.first.rank) < 0) {
          controller.createMeld([...group, hand.wilds.first]);
          return;
        }
      }
    }
  }

  /// Plays that leave at most one card, or null when there are none.
  _Exit? _findExit(Player player) {
    final hand = _Hand(player);
    final wilds = List<PlayingCard>.from(hand.wilds);
    final exit = _Exit();
    var leftover = hand.threes.length;
    for (final group in hand.groups) {
      if (_meldIndex(player, group.first.rank) >= 0) {
        exit.additions.addAll(group);
      } else if (group.length >= 3) {
        exit.groups.add([...group]);
      } else if (group.length == 2 && wilds.isNotEmpty) {
        exit.groups.add([...group, wilds.removeLast()]);
      } else {
        leftover += group.length;
      }
    }
    for (final group in exit.groups) {
      while (wilds.isNotEmpty && _takesWild(group)) {
        group.add(wilds.removeLast());
      }
    }
    // Going out needs a clean book, so one of them takes no wilds.
    final keptClean = player.melds.where((meld) => meld.isClean).lastOrNull;
    for (final meld in player.melds) {
      var room =
          meld.cards.where((card) => !card.isWild).length -
          meld.cards.where((card) => card.isWild).length;
      final isNatural = !meld.cards.any((card) => card.isWild);
      if (identical(meld, keptClean) || (keptClean == null && isNatural)) {
        continue;
      }
      while (room > 0 && wilds.isNotEmpty) {
        exit.wildAdditions.add((meld, wilds.removeLast()));
        room--;
      }
    }
    return leftover + wilds.length <= 1 ? exit : null;
  }

  void _play(GameController controller, Player player, _Exit exit) {
    final state = controller.gameState;
    for (final group in exit.groups) {
      if (_isPlaying(state, player)) {
        controller.createMeld(group);
      }
    }
    for (final card in exit.additions) {
      if (_isPlaying(state, player)) {
        controller.addCardToMeld(_meldIndex(player, card.rank), card);
      }
    }
    for (final (meld, card) in exit.wildAdditions) {
      if (_isPlaying(state, player)) {
        controller.addCardToMeld(player.melds.indexOf(meld), card);
      }
    }
  }

  void _playGroups(
    GameController controller,
    Player player,
    List<List<PlayingCard>> melds,
  ) {
    final used = <int>{};
    final indices = <List<int>>[];
    for (final meld in melds) {
      final positions = <int>[];
      for (final card in meld) {
        for (var i = 0; i < player.currentHand.length; i++) {
          if (!used.contains(i) && player.currentHand[i] == card) {
            used.add(i);
            positions.add(i);
            break;
          }
        }
      }
      indices.add(positions);
    }
    controller.createMultipleMeldsFromIndices(indices);
  }

  /// 3s first, then low singles that fit nothing, then anything else.
  PlayingCard _chooseDiscard(Player player) {
    final counts = <CardRank, int>{};
    for (final card in player.currentHand) {
      counts[card.rank] = (counts[card.rank] ?? 0) + 1;
    }
    int cost(PlayingCard card) {
      if (card.isThree) {
        return card.isRed ? -2000 : -1000;
      }
      if (card.isWild) {
        return 1000 + card.pointValue;
      }
      return card.pointValue +
          100 * (counts[card.rank]! - 1) +
          (_meldIndex(player, card.rank) >= 0 ? 60 : 0);
    }

    return player.currentHand.reduce((a, b) => cost(b) < cost(a) ? b : a);
  }

  int _meldIndex(Player player, CardRank rank) =>
      player.melds.indexWhere((meld) => meld.rank == rank);

  bool _takesWild(List<PlayingCard> cards) {
    final wilds = cards.where((card) => card.isWild).length;
    return wilds + 1 <= cards.length - wilds;
  }

  int _points(List<PlayingCard> cards) =>
      cards.fold(0, (sum, card) => sum + card.pointValue);
}

class _Exit {
  final groups = <List<PlayingCard>>[];
  final additions = <PlayingCard>[];
  final wildAdditions = <(Meld, PlayingCard)>[];
}

class _Hand {
  _Hand(Player player) {
    final byRank = <CardRank, List<PlayingCard>>{};
    for (final card in player.currentHand) {
      if (card.isWild) {
        wilds.add(card);
      } else if (card.isThree) {
        threes.add(card);
      } else {
        byRank.putIfAbsent(card.rank, () => []).add(card);
      }
    }
    groups = byRank.values.toList();
    // Jokers first, so removeLast() spends 2s before jokers.
    wilds.sort((a, b) => b.pointValue.compareTo(a.pointValue));
  }

  late final List<List<PlayingCard>> groups;
  final wilds = <PlayingCard>[];
  final threes = <PlayingCard>[];
}
