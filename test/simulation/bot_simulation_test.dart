import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'bot_simulator.dart';

/// Plays whole seeded games through the live bot path.
///
/// Compare bot changes on a large sample with:
///
/// ```bash
/// BOT_SIM_GAMES=400 flutter test test/simulation --run-skipped \
///   --tags bot_simulation_large
/// ```
///
/// Set `BOT_SIM_FIRST_SEED` to check a change on games it was not tuned on.
void main() {
  test('bots finish every game and usually reach their foot', () async {
    const games = 12;
    // Reached 60% of rounds on 2026.10-playdown-books, the last version that
    // left bots stuck on the hand pile.
    const minFootRate = 0.8;
    final result = await BotSimulator().run(games: games);

    printOnFailure('$result');
    expect(result.games, games);
    expect(result.unfinishedGames, 0);
    expect(result.botSummary.footRate, greaterThan(minFootRate));
  });

  test(
    'large bot simulation report',
    () async {
      final games = _readInt('BOT_SIM_GAMES', fallback: 400);
      expect(games, isPositive, reason: 'BOT_SIM_GAMES must be at least 1');
      final result = await BotSimulator().run(
        games: games,
        firstSeed: _readInt('BOT_SIM_FIRST_SEED', fallback: 1),
      );

      print(result);
      expect(result.unfinishedGames, 0);
    },
    tags: 'bot_simulation_large',
    timeout: Timeout.none,
  );
}

int _readInt(String name, {required int fallback}) =>
    int.tryParse(Platform.environment[name] ?? '') ?? fallback;
