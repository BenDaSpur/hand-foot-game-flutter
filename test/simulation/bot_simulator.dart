import 'dart:async';

import 'package:hand_foot_game_flutter/ai/bot_personality.dart';
import 'package:hand_foot_game_flutter/ai/enhanced_bot_ai.dart';
import 'package:hand_foot_game_flutter/config/solo_game_settings.dart';
import 'package:hand_foot_game_flutter/game/events/game_event_bus.dart';
import 'package:hand_foot_game_flutter/game/game_controller.dart';
import 'package:hand_foot_game_flutter/models/game_state.dart';
import 'package:hand_foot_game_flutter/models/player.dart';
import 'package:hand_foot_game_flutter/screens/managers/bot_turn_manager.dart';

import 'human_like_player.dart';

/// One player's result for one round.
class SimRound {
  SimRound({required this.isHuman, required this.round});

  final bool isHuman;
  final int round;
  int turns = 0;
  int unlocks = 0;
  int actionLimitHits = 0;

  /// Turns started played down but still on the hand pile.
  int stuckTurns = 0;
  int? playDownTurn;
  int? footTurn;
  int books = 0;
  int cleanBooks = 0;
  int points = 0;
  bool wentOut = false;
}

/// Averages over many [SimRound]s.
class SimSummary {
  SimSummary(this.rounds);

  final List<SimRound> rounds;

  double _mean(num Function(SimRound round) value) => rounds.isEmpty
      ? 0
      : rounds.fold<double>(0, (sum, r) => sum + value(r)) / rounds.length;

  double get footRate => _mean((r) => r.footTurn == null ? 0 : 1);
  double get stuckTurns => _mean((r) => r.stuckTurns);
  double get books => _mean((r) => r.books);
  double get cleanBooks => _mean((r) => r.cleanBooks);
  double get points => _mean((r) => r.points);
  double get unlocks => _mean((r) => r.unlocks);
  double get turns => _mean((r) => r.turns);
  double get goOutRate => _mean((r) => r.wentOut ? 1 : 0);
  int get actionLimitHits =>
      rounds.fold(0, (sum, r) => sum + r.actionLimitHits);

  /// Median play-down turn for one round number; never down counts as latest.
  int? medianPlayDownTurn(int round) {
    final turns = [
      for (final r in rounds)
        if (r.round == round) r.playDownTurn ?? 999,
    ]..sort();
    return turns.isEmpty ? null : turns[turns.length ~/ 2];
  }

  @override
  String toString() {
    final playDown = [
      for (var round = 1; round <= 6; round++) medianPlayDownTurn(round) ?? '-',
    ].join('/');
    return 'rounds ${rounds.length}, foot ${(footRate * 100).toStringAsFixed(1)}%, '
        'stuck ${stuckTurns.toStringAsFixed(2)}, '
        'books ${books.toStringAsFixed(2)} '
        '(clean ${cleanBooks.toStringAsFixed(2)}), '
        'points ${points.toStringAsFixed(0)}, '
        'unlocks ${unlocks.toStringAsFixed(2)}, '
        'out ${(goOutRate * 100).toStringAsFixed(1)}%, '
        'turns ${turns.toStringAsFixed(1)}, '
        'play-down turn R1-6 $playDown, action limit $actionLimitHits';
  }
}

class SimResult {
  final bots = <SimRound>[];
  final humans = <SimRound>[];
  int games = 0;
  int botWins = 0;
  int unfinishedGames = 0;

  SimSummary get botSummary => SimSummary(bots);
  SimSummary get humanSummary => SimSummary(humans);

  @override
  String toString() =>
      'games $games, bots win $botWins, unfinished $unfinishedGames\n'
      '  bots:  $botSummary\n'
      '  human: $humanSummary';
}

/// Plays seeded solo games through the real [BotTurnManager] with no delays.
class BotSimulator {
  BotSimulator({this.actionLimit = 15});

  /// Matches the per-turn action limit in [BotTurnManager.processBotTurn].
  final int actionLimit;

  static const _maxTurnsPerGame = 3000;

  Future<SimResult> run({required int games, int firstSeed = 1}) async {
    final result = SimResult();
    await runZoned(
      () async {
        for (var i = 0; i < games; i++) {
          await _playGame(firstSeed + i, result);
        }
      },
      zoneSpecification: ZoneSpecification(
        // Bot turns pause so players can follow them. Skip the waiting, and
        // drop the per-decision debug log.
        createTimer: (self, parent, zone, duration, callback) =>
            parent.createTimer(zone, Duration.zero, callback),
        print: (self, parent, zone, line) {},
      ),
    );
    return result;
  }

  Future<void> _playGame(int seed, SimResult result) async {
    final personalities = BotPersonality.values;
    // Two thirds of production tables have two bots, the rest have one.
    final botCount = seed % 3 == 0 ? 1 : 2;
    final settings = SoloGameSettings.defaults.copyWith(
      botCount: botCount,
      botPersonalities: [
        for (var i = 0; i < botCount; i++)
          personalities[(seed + i * (1 + seed ~/ 4 % 3)) %
              personalities.length],
      ],
    );
    final players = [
      Player(id: '1', name: 'You', type: PlayerType.human),
      for (var i = 0; i < botCount; i++)
        Player(id: '${i + 2}', name: 'Bot ${i + 1}', type: PlayerType.bot),
    ];
    final controller = GameController(
      players: players,
      seed: seed,
      eventBus: GameEventBus(),
      soloSettings: settings,
    )..autosaveEnabled = false;
    final state = controller.gameState;
    final human = HumanLikePlayer(seed: seed);

    late Map<String, SimRound> current;
    void startTracking() {
      current = {
        for (final player in players)
          player.id: SimRound(
            isHuman: player.type == PlayerType.human,
            round: state.round,
          ),
      };
    }

    var actionsThisTurn = 0;
    final manager = BotTurnManager(
      gameController: controller,
      botAI: EnhancedBotAI(seed: seed),
      onStateChanged: () {},
      logHumanAction: (_) {},
      logBotDecision:
          ({
            required botId,
            required decision,
            required reasoning,
            context,
            gameStateSnapshot,
          }) {
            actionsThisTurn++;
            if (decision == 'drawFromDiscard' ||
                decision == 'unlockDiscardPile') {
              current[botId]!.unlocks++;
            }
          },
    )..assignBotPersonalities();

    controller.initializeGame();
    startTracking();

    for (var turn = 0; turn < _maxTurnsPerGame; turn++) {
      final player = state.currentPlayer;
      final record = current[player.id]!;
      record.turns++;
      if (player.hasPlayedDown && !player.hasPickedUpFoot) {
        record.stuckTurns++;
      }

      if (player.type == PlayerType.human) {
        if (human.takeTurn(controller, player)) {
          record.unlocks++;
        }
      } else {
        actionsThisTurn = 0;
        await manager.processBotTurn(player);
        if (actionsThisTurn >= actionLimit) {
          record.actionLimitHits++;
        }
      }

      if (player.hasPlayedDown) {
        record.playDownTurn ??= record.turns;
      }
      if (player.hasPickedUpFoot) {
        record.footTurn ??= record.turns;
      }

      if (state.phase == GamePhase.roundEnd ||
          state.phase == GamePhase.gameEnd) {
        for (final entry in current.entries) {
          final seat = players.firstWhere((p) => p.id == entry.key);
          final score = seat.roundScoreHistory.last;
          entry.value
            ..books = score.cleanBooks + score.dirtyBooks
            ..cleanBooks = score.cleanBooks
            ..points = score.totalRoundScore
            ..wentOut = score.goingOutBonus > 0;
          (entry.value.isHuman ? result.humans : result.bots).add(entry.value);
        }
        if (state.phase == GamePhase.gameEnd) {
          result.games++;
          if (state.winner?.type == PlayerType.bot) {
            result.botWins++;
          }
          return;
        }
        controller
          ..prepareNewRoundDeal()
          ..completeRoundStart(earnedPerfectGrabBonus: false);
        startTracking();
      }
    }
    result
      ..games += 1
      ..unfinishedGames += 1;
  }
}
