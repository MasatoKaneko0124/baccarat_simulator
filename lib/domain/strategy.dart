import 'baccarat.dart';
import 'config.dart';
import 'random.dart';

enum BetSide { player, banker, tie }

enum StrategyStage { stage1, stage2, stage3 }

class StrategyTransition {
  const StrategyTransition({
    required this.stageAtBet,
    required this.nextLossStep,
    required this.cycleCompleted,
    required this.moveToNewTable,
    required this.startNewShoe,
    required this.stopAfterMaxBetLoss,
  });

  final StrategyStage stageAtBet;
  final int nextLossStep;
  final bool cycleCompleted;
  final bool moveToNewTable;
  final bool startNewShoe;
  final bool stopAfterMaxBetLoss;
}

StrategyTransition settleStrategyStep({
  required int lossStep,
  required HandOutcome outcome,
  required bool betWon,
  required bool shoeEnded,
  required int baseUnit,
  required int multiplier,
  required int maxBet,
  required int maxSteps,
  required MaxBetLossAction maxBetLossAction,
}) {
  final stage = stageForStep(lossStep);
  if (outcome == HandOutcome.tie) {
    return StrategyTransition(
      stageAtBet: stage,
      nextLossStep: lossStep,
      cycleCompleted: false,
      moveToNewTable: false,
      startNewShoe: shoeEnded,
      stopAfterMaxBetLoss: false,
    );
  }
  if (betWon) {
    final move = stage != StrategyStage.stage1;
    return StrategyTransition(
      stageAtBet: stage,
      nextLossStep: 0,
      cycleCompleted: true,
      moveToNewTable: move,
      startNewShoe: move || shoeEnded,
      stopAfterMaxBetLoss: false,
    );
  }
  final stopAtMaximum =
      isMaximumBetStep(
        step: lossStep,
        baseUnit: baseUnit,
        multiplier: multiplier,
        maxBet: maxBet,
        maxSteps: maxSteps,
      ) &&
      maxBetLossAction == MaxBetLossAction.stopSession;
  final nextLossStep = lossStep < maxSteps ? lossStep + 1 : maxSteps;
  final moveToNewTable = stageForStep(nextLossStep).index > stage.index;
  return StrategyTransition(
    stageAtBet: stage,
    nextLossStep: nextLossStep,
    cycleCompleted: false,
    moveToNewTable: moveToNewTable,
    startNewShoe: moveToNewTable || shoeEnded,
    stopAfterMaxBetLoss: stopAtMaximum,
  );
}

extension StrategyStageLabel on StrategyStage {
  String get japanese => switch (this) {
    StrategyStage.stage1 => 'Stage 1',
    StrategyStage.stage2 => 'Stage 2',
    StrategyStage.stage3 => 'Stage 3',
  };
}

StrategyStage stageForStep(int lossStep) => lossStep < 4
    ? StrategyStage.stage1
    : lossStep < 8
    ? StrategyStage.stage2
    : StrategyStage.stage3;

double betForStep({
  required int step,
  required int baseUnit,
  required int multiplier,
  required int maxBet,
  required int maxSteps,
}) {
  var amount = baseUnit.toDouble();
  final limitedStep = step.clamp(0, maxSteps);
  for (var i = 0; i < limitedStep; i++) {
    if (amount >= maxBet / multiplier) return maxBet.toDouble();
    amount *= multiplier;
  }
  return amount.clamp(0, maxBet).toDouble();
}

bool isMaximumBetStep({
  required int step,
  required int baseUnit,
  required int multiplier,
  required int maxBet,
  required int maxSteps,
}) {
  if (step >= maxSteps) return true;
  return betForStep(
        step: step,
        baseUnit: baseUnit,
        multiplier: multiplier,
        maxBet: maxBet,
        maxSteps: maxSteps,
      ) >=
      maxBet;
}

class BettingContext {
  const BettingContext({required this.previousOutcome, required this.random});

  final HandOutcome? previousOutcome;
  final Xoshiro128 random;
}

/// The extension point for future side-bet or compound betting strategies.
abstract interface class BettingStrategy {
  BetSide choose(BettingContext context);
}

class PresetBettingStrategy implements BettingStrategy {
  PresetBettingStrategy(this.preset);

  final BetTargetPreset preset;
  bool _nextAlternatingPlayer = true;

  @override
  BetSide choose(BettingContext context) => switch (preset) {
    BetTargetPreset.playerFixed => BetSide.player,
    BetTargetPreset.bankerFixed => BetSide.banker,
    BetTargetPreset.random =>
      context.random.nextBool() ? BetSide.player : BetSide.banker,
    BetTargetPreset.alternating => _alternating(),
    BetTargetPreset.previousWinner => _previous(context.previousOutcome, false),
    BetTargetPreset.previousLoser => _previous(context.previousOutcome, true),
  };

  BetSide _alternating() {
    final side = _nextAlternatingPlayer ? BetSide.player : BetSide.banker;
    _nextAlternatingPlayer = !_nextAlternatingPlayer;
    return side;
  }

  BetSide _previous(HandOutcome? outcome, bool loser) {
    final winner = switch (outcome) {
      HandOutcome.playerWin => BetSide.player,
      HandOutcome.bankerWin => BetSide.banker,
      HandOutcome.tie || null => BetSide.banker,
    };
    if (!loser) return winner;
    return winner == BetSide.player ? BetSide.banker : BetSide.player;
  }
}

double payoutFor({
  required BetSide betOn,
  required HandOutcome outcome,
  required double amount,
  required bool noCommission,
  required double bankerCommission,
  required int bankerFinalTotal,
  required int tiePayout,
}) {
  if (betOn == BetSide.tie) {
    return outcome == HandOutcome.tie ? amount * tiePayout : -amount;
  }
  if (outcome == HandOutcome.tie) return 0;
  final won =
      (betOn == BetSide.player && outcome == HandOutcome.playerWin) ||
      (betOn == BetSide.banker && outcome == HandOutcome.bankerWin);
  if (!won) return -amount;
  if (betOn == BetSide.player) return amount;
  if (noCommission && bankerFinalTotal == 6) return amount * 0.5;
  return amount * (1 - (noCommission ? 0 : bankerCommission));
}
