import 'dart:convert';

import 'random.dart';

enum BetTargetPreset {
  playerFixed,
  bankerFixed,
  random,
  alternating,
  previousWinner,
  previousLoser,
}

extension BetTargetPresetLabel on BetTargetPreset {
  String get japanese => switch (this) {
    BetTargetPreset.playerFixed => 'プレイヤー固定',
    BetTargetPreset.bankerFixed => 'バンカー固定',
    BetTargetPreset.random => 'ランダム',
    BetTargetPreset.alternating => '交互',
    BetTargetPreset.previousWinner => '前回勝った方',
    BetTargetPreset.previousLoser => '前回負けた方',
  };
}

enum CasinoPreset { paradiseCity, inspire, macau, custom }

extension CasinoPresetLabel on CasinoPreset {
  String get japanese => switch (this) {
    CasinoPreset.paradiseCity => 'Paradise City風',
    CasinoPreset.inspire => 'Inspire風',
    CasinoPreset.macau => 'マカオ風',
    CasinoPreset.custom => 'カスタム',
  };
}

enum MaxBetLossAction { stopSession, continueAtMaximum }

enum InsufficientFundsAction { stopSession, reduceBetToBalance }

class SimulatorConfig {
  const SimulatorConfig({
    this.masterSeed = 20261217,
    this.sessionCount = 10000,
    this.initialBankroll = 511,
    this.profitTarget = 100,
    this.baseUnit = 1,
    this.multiplier = 2,
    this.maxBet = 256,
    this.maxSteps = 8,
    this.stopLoss,
    this.maxHands,
    this.maxCycles,
    this.maxTableMoves,
    this.runUntilBankruptcy = false,
    this.maxBetLossAction = MaxBetLossAction.stopSession,
    this.insufficientFundsAction = InsufficientFundsAction.stopSession,
    this.cutCardFromEnd = 14,
    this.extraHandsAfterCut = 0,
    this.zeroValueBurnCards = 10,
    this.noCommission = false,
    this.bankerCommission = 0.05,
    this.tiePayout = 8,
    this.betTarget = BetTargetPreset.playerFixed,
    this.casinoPreset = CasinoPreset.paradiseCity,
  });

  final int masterSeed;
  final int sessionCount;
  final int initialBankroll;
  final int profitTarget;
  final int baseUnit;
  final int multiplier;
  final int maxBet;
  final int maxSteps;
  final int? stopLoss;
  final int? maxHands;
  final int? maxCycles;
  final int? maxTableMoves;
  /// Disables the profit target and ends after the maximum-bet loss sequence.
  final bool runUntilBankruptcy;
  final MaxBetLossAction maxBetLossAction;
  final InsufficientFundsAction insufficientFundsAction;
  final int cutCardFromEnd;
  final int extraHandsAfterCut;
  final int zeroValueBurnCards;
  final bool noCommission;
  final double bankerCommission;
  final int tiePayout;
  final BetTargetPreset betTarget;
  final CasinoPreset casinoPreset;

  SimulatorConfig copyWith({
    int? masterSeed,
    int? sessionCount,
    int? initialBankroll,
    int? profitTarget,
    int? baseUnit,
    int? multiplier,
    int? maxBet,
    int? maxSteps,
    Object? stopLoss = _unset,
    Object? maxHands = _unset,
    Object? maxCycles = _unset,
    Object? maxTableMoves = _unset,
    bool? runUntilBankruptcy,
    MaxBetLossAction? maxBetLossAction,
    InsufficientFundsAction? insufficientFundsAction,
    int? cutCardFromEnd,
    int? extraHandsAfterCut,
    int? zeroValueBurnCards,
    bool? noCommission,
    double? bankerCommission,
    int? tiePayout,
    BetTargetPreset? betTarget,
    CasinoPreset? casinoPreset,
  }) => SimulatorConfig(
    masterSeed: masterSeed ?? this.masterSeed,
    sessionCount: sessionCount ?? this.sessionCount,
    initialBankroll: initialBankroll ?? this.initialBankroll,
    profitTarget: profitTarget ?? this.profitTarget,
    baseUnit: baseUnit ?? this.baseUnit,
    multiplier: multiplier ?? this.multiplier,
    maxBet: maxBet ?? this.maxBet,
    maxSteps: maxSteps ?? this.maxSteps,
    stopLoss: identical(stopLoss, _unset) ? this.stopLoss : stopLoss as int?,
    maxHands: identical(maxHands, _unset) ? this.maxHands : maxHands as int?,
    maxCycles: identical(maxCycles, _unset)
        ? this.maxCycles
        : maxCycles as int?,
    maxTableMoves: identical(maxTableMoves, _unset)
        ? this.maxTableMoves
        : maxTableMoves as int?,
    runUntilBankruptcy: runUntilBankruptcy ?? this.runUntilBankruptcy,
    maxBetLossAction: maxBetLossAction ?? this.maxBetLossAction,
    insufficientFundsAction:
        insufficientFundsAction ?? this.insufficientFundsAction,
    cutCardFromEnd: cutCardFromEnd ?? this.cutCardFromEnd,
    extraHandsAfterCut: extraHandsAfterCut ?? this.extraHandsAfterCut,
    zeroValueBurnCards: zeroValueBurnCards ?? this.zeroValueBurnCards,
    noCommission: noCommission ?? this.noCommission,
    bankerCommission: bankerCommission ?? this.bankerCommission,
    tiePayout: tiePayout ?? this.tiePayout,
    betTarget: betTarget ?? this.betTarget,
    casinoPreset: casinoPreset ?? this.casinoPreset,
  );

  Map<String, Object?> toJson() => {
    'rngVersion': rngAlgorithmVersion,
    'masterSeed': masterSeed,
    'sessionCount': sessionCount,
    'initialBankroll': initialBankroll,
    'profitTarget': profitTarget,
    'baseUnit': baseUnit,
    'multiplier': multiplier,
    'maxBet': maxBet,
    'maxSteps': maxSteps,
    'stopLoss': stopLoss,
    'maxHands': maxHands,
    'maxCycles': maxCycles,
    'maxTableMoves': maxTableMoves,
    'runUntilBankruptcy': runUntilBankruptcy,
    'maxBetLossAction': maxBetLossAction.name,
    'insufficientFundsAction': insufficientFundsAction.name,
    'cutCardFromEnd': cutCardFromEnd,
    'extraHandsAfterCut': extraHandsAfterCut,
    'zeroValueBurnCards': zeroValueBurnCards,
    'noCommission': noCommission,
    'bankerCommission': bankerCommission,
    'tiePayout': tiePayout,
    'betTarget': betTarget.name,
    'casinoPreset': casinoPreset.name,
  };

  String toJsonString() => jsonEncode(toJson());

  factory SimulatorConfig.fromJson(Map<String, dynamic> json) {
    final encodedRngVersion = (json['rngVersion'] as num?)?.toInt();
    if (encodedRngVersion != null && encodedRngVersion != rngAlgorithmVersion) {
      throw FormatException('対応していない乱数アルゴリズムのバージョンです: $encodedRngVersion');
    }
    T enumValue<T extends Enum>(List<T> values, Object? value, T fallback) {
      for (final item in values) {
        if (item.name == value) return item;
      }
      return fallback;
    }

    int? optionalInt(String key) => (json[key] as num?)?.toInt();
    return SimulatorConfig(
      masterSeed: (json['masterSeed'] as num?)?.toInt() ?? 20261217,
      sessionCount: (json['sessionCount'] as num?)?.toInt() ?? 10000,
      initialBankroll: (json['initialBankroll'] as num?)?.toInt() ?? 511,
      profitTarget: (json['profitTarget'] as num?)?.toInt() ?? 100,
      baseUnit: (json['baseUnit'] as num?)?.toInt() ?? 1,
      multiplier: (json['multiplier'] as num?)?.toInt() ?? 2,
      maxBet: (json['maxBet'] as num?)?.toInt() ?? 256,
      maxSteps: (json['maxSteps'] as num?)?.toInt() ?? 8,
      stopLoss: optionalInt('stopLoss'),
      maxHands: optionalInt('maxHands'),
      maxCycles: optionalInt('maxCycles'),
      maxTableMoves: optionalInt('maxTableMoves'),
      runUntilBankruptcy: json['runUntilBankruptcy'] as bool? ?? false,
      maxBetLossAction: enumValue(
        MaxBetLossAction.values,
        json['maxBetLossAction'],
        MaxBetLossAction.stopSession,
      ),
      insufficientFundsAction: enumValue(
        InsufficientFundsAction.values,
        json['insufficientFundsAction'],
        InsufficientFundsAction.stopSession,
      ),
      cutCardFromEnd: (json['cutCardFromEnd'] as num?)?.toInt() ?? 14,
      extraHandsAfterCut: (json['extraHandsAfterCut'] as num?)?.toInt() ?? 0,
      zeroValueBurnCards: (json['zeroValueBurnCards'] as num?)?.toInt() ?? 10,
      noCommission: json['noCommission'] as bool? ?? false,
      bankerCommission: (json['bankerCommission'] as num?)?.toDouble() ?? 0.05,
      tiePayout: (json['tiePayout'] as num?)?.toInt() ?? 8,
      betTarget: enumValue(
        BetTargetPreset.values,
        json['betTarget'],
        BetTargetPreset.playerFixed,
      ),
      casinoPreset: enumValue(
        CasinoPreset.values,
        json['casinoPreset'],
        CasinoPreset.custom,
      ),
    );
  }

  static SimulatorConfig? decodeShared(String value) {
    try {
      final encoded = base64Url.decode(base64Url.normalize(value));
      final json = jsonDecode(utf8.decode(encoded)) as Map<String, dynamic>;
      return SimulatorConfig.fromJson(json);
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  String encodeShared() =>
      base64Url.encode(utf8.encode(toJsonString())).replaceAll('=', '');

  List<String> validate() {
    final errors = <String>[];
    if (masterSeed < 0 || masterSeed > 0xffffffff) {
      errors.add('マスターシードは0〜4,294,967,295で指定してください');
    }
    if (sessionCount < 1 || sessionCount > 1000000) {
      errors.add('セッション数は1〜1,000,000で指定してください');
    }
    if (initialBankroll < 1) {
      errors.add('予算は1以上で指定してください');
    }
    if (profitTarget < 1) {
      errors.add('利益目標は1以上で指定してください');
    }
    if (baseUnit < 1 || multiplier < 1 || maxBet < 1 || maxSteps < 0) {
      errors.add('ベット単位・倍率・上限は正しい値を指定してください');
    }
    if (maxSteps > 100) {
      errors.add('最大ステップは100以下にしてください');
    }
    if (stopLoss != null && stopLoss! < 1) {
      errors.add('ストップロスは1以上にしてください');
    }
    if (maxHands != null && maxHands! < 1) {
      errors.add('最大ハンド数は1以上にしてください');
    }
    if (maxCycles != null && maxCycles! < 1) {
      errors.add('最大サイクル数は1以上にしてください');
    }
    if (maxTableMoves != null && maxTableMoves! < 1) {
      errors.add('最大卓移動数は1以上にしてください');
    }
    if (cutCardFromEnd < 0 || cutCardFromEnd >= 416) {
      errors.add('カットカード位置は0〜415にしてください');
    }
    if (extraHandsAfterCut < 0 || extraHandsAfterCut > 10) {
      errors.add('カット後の追加ハンド数は0〜10にしてください');
    }
    if (zeroValueBurnCards < 0 || zeroValueBurnCards > 20) {
      errors.add('0点カードのバーン枚数は0〜20にしてください');
    }
    if (bankerCommission < 0 || bankerCommission > 1) {
      errors.add('コミッション率は0〜1にしてください');
    }
    if (tiePayout < 0 || tiePayout > 100) {
      errors.add('タイ配当は0〜100にしてください');
    }
    return errors;
  }
}

class _Unset {
  const _Unset();
}

const _unset = _Unset();

SimulatorConfig presetConfig(CasinoPreset preset, SimulatorConfig current) {
  return switch (preset) {
    CasinoPreset.paradiseCity => current.copyWith(
      casinoPreset: preset,
      noCommission: false,
      bankerCommission: 0.05,
      cutCardFromEnd: 14,
      extraHandsAfterCut: 0,
      zeroValueBurnCards: 10,
    ),
    CasinoPreset.inspire => current.copyWith(
      casinoPreset: preset,
      noCommission: true,
      cutCardFromEnd: 14,
      extraHandsAfterCut: 0,
      zeroValueBurnCards: 10,
    ),
    CasinoPreset.macau => current.copyWith(
      casinoPreset: preset,
      cutCardFromEnd: 14,
      extraHandsAfterCut: 1,
      zeroValueBurnCards: 10,
    ),
    CasinoPreset.custom => current.copyWith(casinoPreset: preset),
  };
}
