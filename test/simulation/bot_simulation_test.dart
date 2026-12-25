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
  test('bots finish every game in a small fixed-seed run', () async {
    const games = 12;
    final result = await BotSimulator().run(games: games);

    printOnFailure('$result');
    expect(result.games, games);
    expect(result.unfinishedGames, 0);
  });

  test(
    'large bot simulation report',
    () async {
      final result = await BotSimulator().run(
        games: _readInt('BOT_SIM_GAMES', fallback: 400),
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
