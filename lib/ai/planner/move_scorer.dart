import '../../config/game_config.dart';
import '../../models/card.dart';
import '../../models/meld.dart';
import '../../models/player.dart';
import '../bot_config.dart';
import '../bot_game_context.dart';
import 'competitive_policy.dart';
import 'legal_actions.dart';

/// A candidate plus its competitive score (higher is better).
class ScoredCandidate {
  final LegalCandidate candidate;
  final double score;

  const ScoredCandidate({required this.candidate, required this.score});
}

/// Planner score magnitudes. Personality weights multiply these.
class _MoveScores {
  static const takePileBase = 1000.0;
  static const denialBonus = 400.0;
  static const contestableTakeBonus = 200.0;
  static const drawDeckBase = 10.0;
  static const goOutSkipPile = 800.0;
  static const playDownBase = 900.0;
  static const contestablePlayDown = 250.0;
  static const playDownPointsFactor = 0.4;
  static const createMeldBase = 80.0;
  static const footCreateBonus = 120.0;
  static const addToMeldBase = 90.0;
  static const footAddBonus = 100.0;
  static const noMeldBase = 1.0;
  static const noMeldPrePlayDown = 20.0;
  static const goOut = 2000.0;
  static const endTurn = 500.0;
  static const discardBase = 50.0;
  static const discardGoOut = 300.0;
  static const error = -10000.0;
  static const burstBase = 220.0;
  static const burstPointsFactor = 0.5;
  static const burstPerCard = 12.0;
  static const burstEmptyBonus = 400.0;
  static const cleanLaneCreate = 300.0;
  static const dirtyAfterClean = 200.0;
  static const cleanBookComplete = 500.0;
  static const dirtyBookComplete = 300.0;
  static const addToMeldFlat = 40.0;
  static const completeCleanBookAdd = 400.0;
  static const completeDirtyBookAdd = 280.0;
  static const handPileExtraMeldPenalty = 160.0;
  static const nearBookAdd = 220.0;
  static const missingGoOutBookAdd = 260.0;
  static const footMissingCleanCreate = 180.0;
  static const footMissingDirtyCreate = 160.0;

  /// Penalize opening a non-go-out new rank while on foot missing books.
  static const footSpreadCreatePenalty = 220.0;

  /// On foot with clean and dirty books, a new rank loses to discarding.
  static const goOutSpreadPenalty = 800.0;
}

/// Scores legal actions with personality-weighted features.
class MoveScorer {
  ScoredCandidate score({
    required LegalCandidate candidate,
    required Player bot,
    required BotGameContext context,
    required ScorerWeights weights,
    required bool humanCanUnlock,
    required bool goOutThisTurn,
    bool waiveHandPileCapPenalty = false,
  }) {
    var value = 0.0;
    final pileSize = context.discardPileSize;
    final handSize = bot.currentHand.length;
    final nearFoot =
        !bot.hasPickedUpFoot &&
        handSize <= BotConfig.emergencyTransitionThreshold;

    switch (candidate.kind) {
      case LegalActionKind.drawDiscard:
        {
          value += _MoveScores.takePileBase * weights.takePile;
          if (humanCanUnlock) {
            value += _MoveScores.denialBonus * weights.denial;
          }
          if (pileSize >= CompetitivePolicy.contestablePileSize) {
            value += _MoveScores.contestableTakeBonus * weights.takePile;
          }
        }
      case LegalActionKind.drawDeck:
        {
          value += _MoveScores.drawDeckBase;
          if (goOutThisTurn) {
            value += _MoveScores.goOutSkipPile * weights.goOut;
          }
        }
      case LegalActionKind.playDown:
        {
          value += _MoveScores.playDownBase * weights.playDown;
          if (pileSize >= CompetitivePolicy.contestablePileSize) {
            value += _MoveScores.contestablePlayDown * weights.takePile;
          }
          value +=
              _meldedPoints(candidate) *
              _MoveScores.playDownPointsFactor *
              weights.points;
        }
      case LegalActionKind.createMeld:
        {
          value += _MoveScores.createMeldBase * weights.bookProgress;
          value += _createMeldScore(candidate, bot, weights);
          if (nearFoot) {
            value += _MoveScores.footCreateBonus * weights.footTransition;
          }
          if (!waiveHandPileCapPenalty &&
              !bot.hasPickedUpFoot &&
              handSize <= BotConfig.handPileForceFootMaxHand &&
              bot.melds.length >= BotConfig.handPileNewMeldCap) {
            value -= _MoveScores.handPileExtraMeldPenalty;
          }
        }
      case LegalActionKind.maximalBurst:
        {
          value += _maximalBurstScore(candidate, bot, weights);
        }
      case LegalActionKind.addToMeld:
        {
          value += _MoveScores.addToMeldBase * weights.bookProgress;
          value += _addToMeldScore(candidate, bot, weights);
          if (nearFoot) {
            value += _MoveScores.footAddBonus * weights.footTransition;
          }
        }
      case LegalActionKind.noMeld:
        {
          value += _MoveScores.noMeldBase;
          if (!bot.hasPlayedDown) {
            // Large hands should not prefer stalling once a play-down
            // candidate exists (hard constraints usually force play-down;
            // this keeps scoring consistent if both remain).
            if (handSize < CompetitivePolicy.latePlayDownHandSize) {
              value += _MoveScores.noMeldPrePlayDown;
            }
          }
        }
      case LegalActionKind.goOut:
        {
          value += _MoveScores.goOut * weights.goOut;
        }
      case LegalActionKind.endTurn:
        {
          value += _MoveScores.endTurn;
        }
      case LegalActionKind.discard:
        {
          value += _MoveScores.discardBase;
          if (goOutThisTurn) {
            value += _MoveScores.discardGoOut * weights.goOut;
          }
        }
      case LegalActionKind.error:
        {
          value += _MoveScores.error;
        }
    }

    return ScoredCandidate(candidate: candidate, score: value);
  }

  double _meldedPoints(LegalCandidate candidate) {
    final data = candidate.decision.data;
    if (data is List<PlayingCard>) {
      return data.fold<double>(0, (sum, card) => sum + card.pointValue);
    }
    if (data is List<List<PlayingCard>>) {
      return data.fold<double>(
        0,
        (sum, meld) =>
            sum +
            meld.fold<double>(0, (inner, card) => inner + card.pointValue),
      );
    }
    return 0;
  }

  double _maximalBurstScore(
    LegalCandidate candidate,
    Player bot,
    ScorerWeights weights,
  ) {
    final points = _meldedPoints(candidate);
    final data = candidate.decision.data;
    var cardsUsed = 0;
    if (data is List<List<PlayingCard>>) {
      cardsUsed = data.fold<int>(0, (sum, meld) => sum + meld.length);
    }
    var score = _MoveScores.burstBase * weights.footTransition;
    score += points * _MoveScores.burstPointsFactor * weights.points;
    score += cardsUsed * _MoveScores.burstPerCard;
    if (cardsUsed >= bot.currentHand.length - 1) {
      score += _MoveScores.burstEmptyBonus * weights.footTransition;
    }
    return score;
  }

  double _createMeldScore(
    LegalCandidate candidate,
    Player bot,
    ScorerWeights weights,
  ) {
    final data = candidate.decision.data;
    if (data is! List<PlayingCard> || data.isEmpty) {
      return 0;
    }
    var score = data.fold<double>(0, (sum, card) => sum + card.pointValue);
    final isClean = !data.any((c) => c.isWild);
    if (isClean && !bot.hasCleanBook) {
      score += _MoveScores.cleanLaneCreate * weights.cleanBook;
    }
    if (!isClean && !bot.hasDirtyBook && bot.hasCleanBook) {
      score += _MoveScores.dirtyAfterClean * weights.bookProgress;
    }
    if (data.length >= GameConfig.bookSize) {
      score += isClean
          ? _MoveScores.cleanBookComplete * weights.cleanBook
          : _MoveScores.dirtyBookComplete * weights.bookProgress;
    }
    // Both go-out books already exist: opening another rank holds the foot.
    // An emptying meld (leave <= 1) is the go-out itself and stays valuable.
    if (bot.hasPickedUpFoot &&
        bot.canGoOutWithBooks &&
        data.length < bot.currentHand.length - 1) {
      score -= _MoveScores.goOutSpreadPenalty * weights.goOut;
    }
    if (bot.hasPickedUpFoot &&
        bot.bookCount == 0 &&
        isClean &&
        !bot.hasCleanBook) {
      score += _MoveScores.footMissingCleanCreate * weights.cleanBook;
    }
    if (bot.hasPickedUpFoot &&
        bot.hasCleanBook &&
        !bot.hasDirtyBook &&
        !isClean) {
      score += _MoveScores.footMissingDirtyCreate * weights.bookProgress;
    }
    // Analytics 2026.10: on-foot bots opened many small piles and finished
    // with ~1.9 books. Prefer growing existing lanes over new ranks unless
    // this meld is the missing clean/dirty go-out lane.
    if (bot.hasPickedUpFoot && !bot.canGoOutWithBooks) {
      final fillsMissingClean = !bot.hasCleanBook && isClean;
      final fillsMissingDirty =
          bot.hasCleanBook && !bot.hasDirtyBook && !isClean;
      if (!fillsMissingClean && !fillsMissingDirty) {
        score -= _MoveScores.footSpreadCreatePenalty * weights.bookProgress;
      }
    }
    return score;
  }

  double _addToMeldScore(
    LegalCandidate candidate,
    Player bot,
    ScorerWeights weights,
  ) {
    final data = candidate.decision.data;
    if (data is! Map<String, dynamic>) {
      return 0;
    }
    final card = data['card'];
    final meldIndex = data['meldIndex'] as int?;
    var score = _MoveScores.addToMeldFlat;
    if (card is PlayingCard) {
      score += card.pointValue * weights.points;
    }
    if (meldIndex != null && meldIndex >= 0 && meldIndex < bot.melds.length) {
      final meld = bot.melds[meldIndex];
      final nextSize = meld.cards.length + 1;
      // Grow from 4+ toward a book (was 5+). Bots trailed humans by ~1.6
      // books/game after the 2026.10 unstick ship.
      if (meld.cards.length >= 4 && meld.cards.length < GameConfig.bookSize) {
        score += _MoveScores.nearBookAdd * weights.bookProgress;
        if (bot.hasPickedUpFoot && bot.bookCount < 2) {
          score += BotConfig.onFootBookCatchUpBonus * weights.bookProgress;
        }
      }
      if (nextSize >= GameConfig.bookSize &&
          meld.cards.length < GameConfig.bookSize) {
        // Award clean-book only when the completed book stays natural.
        // Meld.isClean requires book size, so it is always false here.
        final completesCleanBook =
            !meld.cards.any((c) => c.isWild) &&
            card is PlayingCard &&
            !card.isWild;
        score += completesCleanBook
            ? _MoveScores.completeCleanBookAdd * weights.cleanBook
            : _MoveScores.completeDirtyBookAdd * weights.bookProgress;
        if (_completesMissingGoOutBook(
          bot,
          meld,
          card is PlayingCard ? card : null,
        )) {
          score += _MoveScores.missingGoOutBookAdd * weights.bookProgress;
        }
        if (bot.hasPickedUpFoot && bot.bookCount < 2) {
          score += BotConfig.onFootBookCatchUpBonus * weights.bookProgress;
        }
      }
    }
    return score;
  }

  bool _completesMissingGoOutBook(Player bot, Meld meld, PlayingCard? card) {
    if (card == null) {
      return false;
    }
    final naturalOnly = !meld.cards.any((held) => held.isWild);
    if (!bot.hasCleanBook && naturalOnly && !card.isWild) {
      return true;
    }
    if (bot.hasCleanBook && !bot.hasDirtyBook && !naturalOnly) {
      return true;
    }
    if (bot.hasCleanBook && !bot.hasDirtyBook && card.isWild && naturalOnly) {
      return true;
    }
    return false;
  }
}
