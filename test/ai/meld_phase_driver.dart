import 'package:hand_foot_game_flutter/ai/enhanced_bot_ai.dart';
import 'package:hand_foot_game_flutter/game/game_controller.dart';
import 'package:hand_foot_game_flutter/models/game_state.dart';
import 'package:hand_foot_game_flutter/models/player.dart';
import 'package:hand_foot_game_flutter/screens/managers/bot_turn_manager.dart';

/// Runs [bot]'s meld phase the way the app does and stops when the bot chooses
/// to stop melding, picks up its foot, or loses the turn.
void playMeldPhase(EnhancedBotAI botAI, GameController controller, Player bot) {
  const maxPlays = 40;
  final startedOnFoot = bot.hasPickedUpFoot;
  final manager = BotTurnManager(
    gameController: controller,
    botAI: botAI,
    onStateChanged: () {},
    logHumanAction: (_) {},
    logBotDecision: ({
      required botId,
      required decision,
      required reasoning,
      context,
      gameStateSnapshot,
    }) {},
  );
  for (var play = 0; play < maxPlays; play++) {
    if (controller.gameState.turnPhase != TurnPhase.meld ||
        bot.hasPickedUpFoot != startedOnFoot) {
      return;
    }
    final decision = botAI.makeDecision(bot, controller);
    if (decision.action == 'noMeld' ||
        !manager.executeBotDecision(decision, bot)) {
      return;
    }
  }
}
