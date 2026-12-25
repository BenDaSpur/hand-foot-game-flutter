import '../../models/card.dart';
import '../../models/game_state.dart';
import '../../models/player.dart';
import '../bot_config.dart';
import '../bot_decision.dart';
import '../bot_discard_analyzer.dart';
import '../bot_game_context.dart';
import '../bot_meld_analyzer.dart';
import '../bot_personality.dart';
import 'competitive_policy.dart';
import 'legal_actions.dart';
import 'move_scorer.dart';

/// One-turn competitive planner: generate legal actions, apply hard
/// constraints, then pick the highest-scoring remainder.
class TurnPlanner {
  final LegalActionGenerator _generator;
  final BotMeldAnalyzer _meldAnalyzer;
  final MoveScorer _scorer;
  final BotPersonality Function(String playerId) _personalityOf;

  Map<String, dynamic> lastAnalytics = const {};

  TurnPlanner({
    required BotMeldAnalyzer meldAnalyzer,
    required BotDiscardAnalyzer discardAnalyzer,
    required BotPersonality Function(String playerId) personalityOf,
  }) : _meldAnalyzer = meldAnalyzer,
       _generator = LegalActionGenerator(
         meldAnalyzer: meldAnalyzer,
         discardAnalyzer: discardAnalyzer,
       ),
       _scorer = MoveScorer(),
       _personalityOf = personalityOf;

  BotDecision plan(
    Player bot,
    BotGameContext context, {
    Set<CardRank> extraProtectedRanks = const <CardRank>{},
    Set<CardRank> extraFeedRanks = const <CardRank>{},
    ScorerWeights Function(ScorerWeights weights)? adjustWeights,
  }) {
    final gameState = context.gameState;
    final liveTop = CompetitivePolicy.liveTopRank(gameState);
    final liveKeys = CompetitivePolicy.liveKeyRanks(gameState);
    final keyCount = CompetitivePolicy.keyCount(bot, liveTop);
    final goOutThisTurn = CompetitivePolicy.canEmptyThisTurn(
      bot,
      context: context,
      meldAnalyzer: _meldAnalyzer,
    );
    final canUnlock = context.canUnlockDiscard();
    final skipThrees = CompetitivePolicy.shouldSkipUnlockForThrees(
      bot,
      gameState,
    );
    final pickupThrees = CompetitivePolicy.pickupThreeCount(gameState);
    final threeDumpTurns = CompetitivePolicy.threeDumpTurns(bot, gameState);
    final topUnlockable = liveTop != null && !gameState.discardPileFrozen;
    final humanCanUnlock = CompetitivePolicy.humanLikelyCanUnlock(
      gameState,
      bot.id,
    );
    final personality = _personalityOf(bot.id);
    final baseWeights = CompetitivePolicy.weightsFor(personality);
    final weights = adjustWeights?.call(baseWeights) ?? baseWeights;
    final emptyHandPile = CompetitivePolicy.shouldEmptyHandPile(
      bot,
      gameState,
      personality: personality,
    );

    final skipReason = CompetitivePolicy.drawSkipReason(
      hasPlayedDown: bot.hasPlayedDown,
      topUnlockable: topUnlockable,
      naturalTopCount: keyCount,
      goOutThisTurn: goOutThisTurn,
      toxicThrees: skipThrees,
    );

    // Spend keys while melding to empty the hand pile. Keep them on discard
    // for bookless leftovers so a thin hand does not toss the live unlock
    // pair — but once books exist, pitch the key to reach foot (analytics
    // 2026.10: booked bots stalled at handSize 1–5 off foot).
    final forceSpendKeys =
        gameState.discardPileFrozen ||
        liveTop == null ||
        (canUnlock && goOutThisTurn) ||
        (emptyHandPile && context.turnPhase != TurnPhase.discard) ||
        (emptyHandPile && bot.bookCount >= 1);

    final candidates = _generator.generate(
      bot,
      context,
      liveKeyRanks: liveKeys,
      liveTop: liveTop,
      forceSpendKeys: forceSpendKeys,
      emptyHandPile: emptyHandPile,
      // Analytics 2026.10: allowWildFreeze while !hasPlayedDown burned 2s/jokers
      // at hand 19–27 (session_17934670363126312 dumped seven wilds in R5/R6),
      // delaying 180–210pt play-downs. On the hand pile those wilds are what
      // gets the bot to its foot, so freeze only from the foot.
      allowWildFreeze:
          bot.hasPlayedDown &&
          bot.hasPickedUpFoot &&
          humanCanUnlock &&
          !canUnlock &&
          !goOutThisTurn &&
          !skipThrees,
      extraProtectedRanks: extraProtectedRanks,
      extraFeedRanks: extraFeedRanks,
    );

    if (candidates.isEmpty) {
      lastAnalytics = _analytics(
        couldUnlock: canUnlock,
        keyCount: keyCount,
        skipReason: skipReason,
        chosen: 'fallback',
        pickupThrees: pickupThrees,
        threeDumpTurns: threeDumpTurns,
        emptyHandPile: emptyHandPile,
        forceSpendKeys: forceSpendKeys,
        leftoverUnmeldable: emptyHandPile,
        candidateKinds: const [],
        liveTop: liveTop?.name,
        humanCanUnlock: humanCanUnlock,
      );
      return _withAnalytics(_fallback(context.turnPhase), lastAnalytics);
    }

    final constrained = _applyHardConstraints(
      bot: bot,
      context: context,
      candidates: candidates,
      canUnlock: canUnlock,
      goOutThisTurn: goOutThisTurn,
      skipThrees: skipThrees,
      emptyHandPile: emptyHandPile,
    );

    final hasAddCandidate = constrained.any(
      (candidate) => candidate.kind == LegalActionKind.addToMeld,
    );
    ScoredCandidate? best;
    for (final candidate in constrained) {
      final scored = _scorer.score(
        candidate: candidate,
        bot: bot,
        context: context,
        weights: weights,
        humanCanUnlock: humanCanUnlock,
        goOutThisTurn: goOutThisTurn,
        waiveHandPileCapPenalty: emptyHandPile && !hasAddCandidate,
      );
      if (best == null || scored.score > best.score) {
        best = scored;
      }
    }

    final chosen = best?.candidate ?? candidates.first;
    final emptyingKinds = {
      LegalActionKind.addToMeld,
      LegalActionKind.createMeld,
      LegalActionKind.maximalBurst,
      LegalActionKind.playDown,
    };
    final leftoverUnmeldable =
        emptyHandPile &&
        context.turnPhase == TurnPhase.meld &&
        !candidates.any((candidate) => emptyingKinds.contains(candidate.kind));
    lastAnalytics = _analytics(
      couldUnlock: canUnlock,
      keyCount: keyCount,
      skipReason: chosen.kind == LegalActionKind.drawDeck ? skipReason : null,
      chosen: chosen.kind.name,
      pickupThrees: pickupThrees,
      threeDumpTurns: threeDumpTurns,
      emptyHandPile: emptyHandPile,
      forceSpendKeys: forceSpendKeys,
      leftoverUnmeldable: leftoverUnmeldable,
      candidateKinds: candidates
          .map((candidate) => candidate.kind.name)
          .toList(),
      liveTop: liveTop?.name,
      humanCanUnlock: humanCanUnlock,
    );
    return _withAnalytics(chosen.decision, lastAnalytics);
  }

  List<LegalCandidate> _applyHardConstraints({
    required Player bot,
    required BotGameContext context,
    required List<LegalCandidate> candidates,
    required bool canUnlock,
    required bool goOutThisTurn,
    required bool skipThrees,
    required bool emptyHandPile,
  }) {
    if (context.turnPhase == TurnPhase.draw) {
      if (!bot.hasPickedUpFoot &&
          bot.currentHand.length <= BotConfig.handPileSkipPickupMaxHand) {
        return candidates
            .where((candidate) => candidate.kind == LegalActionKind.drawDeck)
            .toList();
      }
      if (canUnlock && !goOutThisTurn && !skipThrees) {
        final take = candidates
            .where((candidate) => candidate.kind == LegalActionKind.drawDiscard)
            .toList();
        if (take.isNotEmpty) {
          return take;
        }
      }
      // Leftover hand-pile trap: take a legal unlock instead of drawing +2
      // / discarding −1 forever. Still honor toxic-3 skips; huge on-foot
      // farms already clear skipThrees in CompetitivePolicy.
      if (canUnlock && emptyHandPile && !skipThrees) {
        final take = candidates
            .where((candidate) => candidate.kind == LegalActionKind.drawDiscard)
            .toList();
        if (take.isNotEmpty) {
          return take;
        }
      }
      return candidates
          .where((candidate) => candidate.kind == LegalActionKind.drawDeck)
          .toList();
    }

    if (context.turnPhase == TurnPhase.meld && !bot.hasPlayedDown) {
      final playDown = candidates
          .where((candidate) => candidate.kind == LegalActionKind.playDown)
          .toList();
      if (playDown.isNotEmpty) {
        return playDown;
      }
    }

    if (context.turnPhase == TurnPhase.meld && emptyHandPile) {
      final emptying = candidates
          .where(
            (candidate) =>
                candidate.kind == LegalActionKind.addToMeld ||
                candidate.kind == LegalActionKind.createMeld ||
                candidate.kind == LegalActionKind.maximalBurst ||
                candidate.kind == LegalActionKind.playDown,
          )
          .toList();
      if (emptying.isNotEmpty) {
        return emptying;
      }
    }

    return candidates;
  }

  BotDecision _fallback(TurnPhase phase) {
    switch (phase) {
      case TurnPhase.draw:
        {
          return BotDecision(action: 'drawFromDeck');
        }
      case TurnPhase.meld:
        {
          return BotDecision(action: 'noMeld');
        }
      case TurnPhase.discard:
        {
          return BotDecision(action: 'endTurn');
        }
    }
  }

  Map<String, dynamic> _analytics({
    required bool couldUnlock,
    required int keyCount,
    required String? skipReason,
    required String chosen,
    required int pickupThrees,
    required int threeDumpTurns,
    required bool emptyHandPile,
    required bool forceSpendKeys,
    required bool leftoverUnmeldable,
    required List<String> candidateKinds,
    required String? liveTop,
    required bool humanCanUnlock,
  }) {
    return {
      'couldUnlock': couldUnlock,
      'keyCount': keyCount,
      if (skipReason != null) 'skipReason': skipReason,
      'chosenKind': chosen,
      'pickupThrees': pickupThrees,
      'threeDumpTurns': threeDumpTurns,
      'emptyHandPile': emptyHandPile,
      'forceSpendKeys': forceSpendKeys,
      'leftoverUnmeldable': leftoverUnmeldable,
      'candidateKinds': candidateKinds,
      if (liveTop != null) 'liveTop': liveTop,
      'humanCanUnlock': humanCanUnlock,
    };
  }

  BotDecision _withAnalytics(
    BotDecision decision,
    Map<String, dynamic> analytics,
  ) {
    final discarded = _discardedCardFields(decision);
    return BotDecision(
      action: decision.action,
      data: decision.data,
      skipPlayDownCheck: decision.skipPlayDownCheck,
      analyticsContext: {...analytics, ...discarded},
    );
  }

  Map<String, dynamic> _discardedCardFields(BotDecision decision) {
    if (decision.action != 'discard') {
      return const {};
    }
    final card = decision.data;
    if (card is! PlayingCard) {
      return const {};
    }
    return {'discardedRank': card.rank.name, 'discardedCard': card.compactName};
  }
}
