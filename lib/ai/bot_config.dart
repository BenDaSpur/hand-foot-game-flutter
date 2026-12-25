/// Centralized configuration for bot AI behavior.
///
/// This class consolidates all magic numbers and thresholds used by the bot AI
/// into a single location for easy tuning and consistency.
class BotConfig {
  // ===== HAND SIZE THRESHOLDS =====

  /// Hand size at which emergency protocols activate (force melding)
  static const int emergencyHandSizeThreshold = 15;

  /// Critical hand size - panic mode, any meld is better than none
  static const int criticalHandSizeThreshold = 18;

  /// Hand size threshold to force play-down
  static const int playDownEmergencyThreshold = 14;

  /// Minimum turns before emergency protocols can activate
  static const int minTurnsForEmergency = 4;

  /// When opponent hand size exceeds ours by this much, apply pressure
  static const int competitiveThreatHandSizeGap = 15;

  // ===== FOOT TRANSITION THRESHOLDS =====

  /// Trigger aggressive foot transition at this card count
  static const int aggressiveFootTransitionThreshold = 10;

  /// Start pressure to transition when hand reaches this size
  static const int handSizePressureThreshold = 15;

  /// Emergency transition at this card count
  static const int emergencyTransitionThreshold = 8;

  /// Rush hand→foot when any opponent is on foot and hand is at or below this size
  static const int handToFootRushOpponentOnFootThreshold = 8;

  /// Aggressive bots rush hand→foot at or below this size even without opponent pressure
  static const int handToFootRushAggressiveThreshold = 6;

  /// Never stall on hand pile at or below this size — melt or discard to foot
  static const int handToFootCriticalHandSize = 4;

  /// On hand pile: multi-meld / empty-to-foot at or below this size (inclusive;
  /// e.g. 5-card hands qualify). Opponent-on-foot pressure may extend the limit.
  static const int handPileFootCompletionMaxHand = 5;

  /// After play-down, empty the hand pile at or below this size regardless of
  /// book count. Booked bots used to stop at [handPileFootCompletionMaxHand],
  /// so a mandatory deck draw (+2) escaped the window and left 6–7 card
  /// leftovers off foot with books already built (analytics 2026.10:
  /// ~20% of bot end-states).
  static const int handPileForceFootMaxHand = 8;

  /// Alias of [handPileForceFootMaxHand] — historically bookless-only.
  static const int booklessFarmForceFootMaxHand = handPileForceFootMaxHand;

  /// Extra hand-size margin for aggressive bots racing foot under opponent pressure
  static const int handToFootRushAggressiveOpponentPressureMargin = 2;

  /// Emergency at this large hand size
  static const int largeHandEmergencyThreshold = 10;

  /// Transition threshold after play-down
  static const int postPlaydownTransitionThreshold = 8;

  // ===== PLAY-DOWN STRATEGY =====

  /// Maximum turns to wait before forcing play-down
  static const int maxTurnsBeforeForcePlayDown = 4;

  /// Buffer points to add when evaluating play-down timing
  static const int strongPlayDownBuffer = 5;

  // ===== DISCARD PILE EVALUATION =====

  /// Multiplier for aggressive discard pile evaluation
  static const double aggressiveDiscardMultiplier = 0.8;

  /// Multiplier for competitive discard pile evaluation
  static const double competitiveDiscardMultiplier = 0.6;

  /// Multiplier for defensive discard pile evaluation
  static const double defensiveDiscardMultiplier = 0.7;

  /// Minimum cards in discard pile to consider taking
  static const int minimumDiscardPileSize = 2;

  /// After play-down, piles at or above this size are almost always worth taking
  /// (analytics: humans unlock ~12% of draws vs bots ~1.5%; churn mid-size piles).
  static const int postPlayDownHardTakePileSize = 6;

  /// Huge piles — take unless a tight go-out race forbids it.
  /// Note: unlock pickup is top + [GameConfig.additionalDiscardPickup] (~6 cards),
  /// filling from the draw pile when the discard is short — optimize for
  /// unlock rate/denial, not haul size.
  static const int postPlayDownAlmostAlwaysTakePileSize = 25;

  /// Round requirement (round 4+) at which play-down search widens and a
  /// legal dump is taken even from a modest hand. Analytics 2026.10:
  /// round 6 foot fell to 55% and play-down slipped off 100%.
  static const int lateRoundWidePlayDownRequirement = 150;

  /// Late-round hand size that forces play-down when still not down
  static const int lateRoundForcePlayDownHandSize = 18;

  /// Score gap vs best opponent that forces late-round play-down
  static const int lateRoundForcePlayDownScoreGap = 2000;

  /// Prefer play-downs that keep unlock keys when discard pile is at least this large
  static const int preserveUnlockKeysPileSize = 8;

  /// Hold unlock natural pairs through meld/add when pile is at least this large
  /// (analytics: bots burned keys then could not contest human 10–40 card farms).
  static const int preserveUnlockKeysMeldPileSize = 5;

  /// Force play-down when discard pile reaches this size and bot can meet
  /// requirement / hold unlock keys — stop 20–28 card hoards while humans farm.
  static const int pileFarmForcePlayDownPileSize = 12;

  /// Hand size that, with a farmable pile, forces play-down even mid-patience
  static const int pileFarmForcePlayDownHandSize = 14;

  /// After unlocking discard this turn, burst-dump at this hand size
  static const int postUnlockBurstHandSize = 18;

  /// In foot phase, become urgent about discards at this threshold
  static const int footPhaseUrgencyThreshold = 5;

  /// In foot phase, force melding (all personalities) at this hand size
  static const int footPhaseAggressiveMeldingThreshold = 8;

  /// Played-down bots with this many cards should meld instead of draw-looping
  static const int drawLoopMeldHandThreshold = 10;

  /// Opponent book count that triggers foot-phase panic melding
  static const int footPhaseOpponentBookPanicThreshold = 4;

  // ===== WILD CARD MANAGEMENT =====

  /// Threshold to consider discarding wild cards
  static const int wildCardDiscardThreshold = 8;

  /// Number of wilds considered excessive (affects strategy)
  static const int excessiveWildsThreshold = 6;

  /// Wilds only become discardable at or below this hand size. Above it a wild
  /// is worth far more as a book completer than as a discard, and pitching one
  /// also freezes the pile the bot may still want to unlock.
  static const int wildDiscardDesperationHandSize = 3;

  // ===== RISK TOLERANCE =====

  /// Emergency risk tolerance ceiling
  static const double emergencyRiskTolerance = 1.8;

  /// Maximum emergency risk tolerance
  static const double maxEmergencyRiskTolerance = 6.0;

  // ===== MELD EVALUATION =====

  /// Minimum meld size
  static const int minMeldSize = 3;

  /// Weak meld point threshold
  static const int weakMeldThreshold = 50;

  /// Strong meld point threshold
  static const int strongMeldThreshold = 100;

  /// Cards needed for a book
  static const int bookSize = 7;

  /// Bonus points for clean melds
  static const int cleanMeldBonus = 50;

  /// Bonus for book progress
  static const int bookProgressBonus = 30;

  /// Extra penalty for starting/growing a wild meld when a clean book is still required
  static const int dirtyNewMeldWhenCleanBookNeededPenalty = 4500;

  // ===== END GAME =====

  /// Winning position hand size threshold
  static const int winningPositionHandSize = 6;

  /// Aggressive go-out hand size under pressure
  static const int aggressiveGoOutHandSize = 8;

  /// Prefer aggressive go-out when an opponent's hand+foot penalty value is at least this high
  static const int aggressiveGoOutOpponentPenaltyThreshold = 180;

  /// A played-down opponent holding at least this many unmelded cards is a
  /// hoarder — adaptive bots counter with max go-out urgency and pile freezing
  static const int hoarderCounterHandThreshold = 20;

  /// If all opponents' unplayed-card penalty is below this, bots may delay rushing go-out (when safe)
  static const int rushDelayOpponentPenaltyCeiling = 140;

  /// Clean book bonus points
  static const int cleanBookBonus = 500;

  /// Dirty book bonus points
  static const int dirtyBookBonus = 300;

  /// Clean book completion priority
  static const int cleanBookCompletionPriority = 2000;

  /// Dirty book completion priority
  static const int dirtyBookCompletionPriority = 1500;

  /// Clean meld protection bonus
  static const int cleanMeldProtectionBonus = 1000;

  /// Wild penalty for clean melds
  static const int wildPenaltyForCleanMeld = 500;

  /// Oversized book penalty
  static const int oversizedBookPenalty = 100;

  /// Excessive wild penalty
  static const int excessiveWildPenalty = 200;

  // ===== OPPONENT ANALYSIS =====

  /// Dangerous opponent threshold (turns to win)
  static const int dangerousTurnThreshold = 2;

  /// Near-book threshold (cards in meld)
  static const int nearBookThreshold = 6;

  /// High hand quality threshold (0.0-1.0)
  static const double highHandQualityThreshold = 0.7;

  /// Low hand quality threshold (0.0-1.0)
  static const double lowHandQualityThreshold = 0.4;

  /// Emergency hand size for analyzer
  static const int analyzerEmergencyHandSize = 20;

  /// End game hand size threshold
  static const int endGameHandSize = 5;

  // ===== HAND QUALITY EVALUATION =====

  /// Negative hand value threshold to trigger transition
  static const int handQualityNegativeThreshold = -40;

  /// Number of 3s that trigger quality-based transition
  static const int handQualityThreeCountThreshold = 3;

  /// Average value threshold for large hands
  static const int handQualityAvgValueThreshold = 5;

  /// Hand size for quality evaluation
  static const int handSizeQualityThreshold = 6;

  // ===== ADAPTIVE PERSONALITY =====

  /// Threshold for playing most cards (foot transition)
  static const double mostCardsPlayableThreshold = 0.6;

  /// Threshold for playing some cards
  static const double someCardsPlayableThreshold = 0.5;

  /// Round to start late-game strategy
  static const int lateGameRound = 3;

  /// Round to trigger late-round transition logic
  static const int lateRoundTransitionRound = 2;

  /// Hand size for late-round transition
  static const int lateRoundHandSizeThreshold = 10;

  /// Hand size pressure negative threshold
  static const int handSizePressureNegativeThreshold = -30;

  /// Late round moderate negative threshold
  static const int lateRoundModerateNegativeThreshold = -20;

  /// Improved emergency threshold
  static const int improvedEmergencyThreshold = -60;

  // ===== CACHING =====

  /// Cache expiry for pressure analysis (milliseconds)
  static const int pressureCacheExpiryMs = 1000;

  /// Cache expiry for meld analysis (milliseconds)
  static const int meldCacheExpiryMs = 500;

  // ===== DISCARD ANALYZER =====

  /// Priority for discarding 3s (always discard first)
  static const int threesPriority = 1000;

  /// Weight penalty for feeding opponents
  static const int opponentNeedsWeight = 50;

  /// Extra penalty for near-book cards
  static const int nearBookPenalty = 100;

  /// Penalty for discarding a rank an opponent has visibly melded (size 3-4).
  /// Must dominate low-rank dump bonuses — analytics session 17849271160166016
  /// showed 18/37 bot discards feeding ranks the human had already melded.
  static const int opponentMeldedRankPenalty = 150;

  /// Penalty for feeding an opponent meld that is close to a book (size 5)
  static const int opponentNearBookFeedPenalty = 300;

  /// Penalty for a discard that could complete an opponent book (size 6+)
  static const int opponentBookFeedPenalty = 500;

  /// Opponent hand size at which a matching visible meld implies they can
  /// hold natural pairs to unlock the discard pile
  static const int opponentUnlockRiskHandSize = 10;

  /// Extra penalty when the opponent with a matching meld also has a large hand
  static const int opponentUnlockRiskPenalty = 100;

  /// Keep a 4–8 natural pair as a generic unlock key (analytics: humans unlock
  /// on 4/5/6 tops; bots dumped those pairs then had 278+171 no-key draws).
  static const int genericUnlockKeyHoldPenalty = 90;

  /// Extra discard penalty on top of [genericUnlockKeyHoldPenalty] when the
  /// card is the live discard top or a recent contestable rank.
  static const int liveTopKeyHoldExtraPenalty = 40;

  /// Go-out race may skip an unlockable pile at or below this hand size.
  /// 2–5 cards can finish soon; 6+ still contests a fat farm (analytics:
  /// 8-card foot skipped pile 51; 5-card race must not take +7).
  static const int goOutThisTurnMaxHand = 5;

  /// Opponent melds at or above this size reveal a rank they are collecting
  static const int meldRankTrackingThreshold = 3;

  /// Bonus for keeping duplicates
  static const int duplicateBonus = 20;

  // ===== HUMAN PLAY PATTERNS (analytics: 87 sessions, 4590 human events) =====

  /// Humans accumulate before burst-melding; hold window lower bound
  static const int humanAccumulationMinHand = 8;

  /// Stop accumulating and start burst-melding above this size
  static const int humanAccumulationMaxHand = 14;

  /// Trigger multi-meld burst strategy (660 meld actions had 15+ cards in hand)
  static const int humanBurstMeldHandThreshold = 15;

  /// Minimum dump potential to burst at threshold hand size
  static const double humanBurstDumpPotential = 0.45;

  /// Humans average ~16.6 cards when discarding — trim large hands aggressively
  static const int humanLargeHandDiscardThreshold = 14;

  /// Bonus for discarding low ranks (4–8 are top human discard targets)
  static const int humanLowRankDiscardBonus = 25;

  /// After play-down, do not start another meld rank once this many exist
  /// (analytics 2026.09: bots opened 5–7 dirty piles after the first book).
  static const int handPileNewMeldCap = 4;

  /// Penalty for discarding 4–8/K/A onto a contestable pile the bot cannot take.
  static const int contestableUnlockFeedPenalty = 90;

  /// Hold 2+ naturals of the live discard top regardless of pile size / play-down.
  /// Must beat extra-copy dump bonuses — session 17899333117151715 discarded
  /// 4♦ onto 4♦ at pile 4 while holding three fours.
  static const int liveTopNaturalHoldPenalty = 400;

  /// After play-down, dump a singleton 4–8 before a singleton 9–A. Must beat
  /// [contestableUnlockFeedPenalty], which was protecting 4–8 and leaving
  /// 9/10/J/Q as the card humans then unlocked. Applies for the whole
  /// played-down hand, not only the 8-card force-foot window — humans
  /// discard 4–8 first at every hand size.
  static const int stuckLowSingletonDiscardBonus = 160;

  /// Prefer freezing the pile with a wild when the human can unlock and the
  /// bot cannot. Must beat a played-down 4–8 singleton
  /// (base ~45 + [stuckLowSingletonDiscardBonus]) so the freeze actually
  /// wins, and stay under [threesPriority] so penalty 3s still go first.
  /// Humans discarded wilds on ~10% of discards in 2026.10-playdown-books;
  /// bots were at 2.4%.
  static const int wildFreezeDiscardBonus = 260;

  /// Extra scorer weight for adds that grow a 4–6 card pile toward a book
  /// when the bot is already on foot with fewer than two books (analytics
  /// 2026.10-force-foot: humans ~3.8 books, bots ~1.9 — raise catch-up).
  static const int onFootBookCatchUpBonus = 280;

  /// Wilds a played-down bot keeps on the hand pile until they finish a book
  /// or complete an exit.
  static const int handPileWildReserve = 2;

  /// Discard bonus for a single that fits none of the bot's melds, while it is
  /// clearing the hand pile. Large enough to beat breaking up a pair.
  static const int handPileSingleDiscardBonus = 400;

  /// Extra discard bonus per copy of that rank already seen on the table.
  static const int handPileSeenCopyDiscardBonus = 100;

  /// Share of the usual opponent-feeding penalty applied to discards while the
  /// bot is clearing the hand pile.
  static const int handPileOpponentCautionPercent = 25;

  /// With this few cards left in the hand pile, the discard pile is a setback.
  static const int handPileSkipPickupMaxHand = 3;

  /// Discard penalty for pitching a high-value natural pair (9–A) before
  /// play-down. Late-round requirements (180–210) need that meld fuel.
  static const int prePlayDownMeldFuelHoldPenalty = 220;

  /// On foot without go-out books, do not open more than this many ranks
  /// unless the new meld is the missing clean/dirty near-book lane.
  static const int onFootMissingBookMeldCap = 4;

  /// Bump when bot AI logic changes — stored on analytics docs for cross-version analysis.
  static const String botAiVersion = '2026.11-foot-and-out';

  // Prevent instantiation
  BotConfig._();
}
