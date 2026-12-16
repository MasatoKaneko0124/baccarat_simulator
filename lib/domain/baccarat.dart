import 'card.dart';
import 'shoe.dart';

enum HandOutcome { playerWin, bankerWin, tie }

extension HandOutcomeLabel on HandOutcome {
  String get japanese => switch (this) {
    HandOutcome.playerWin => 'プレイヤー',
    HandOutcome.bankerWin => 'バンカー',
    HandOutcome.tie => 'タイ',
  };
}

class BaccaratHand {
  const BaccaratHand({
    required this.playerCards,
    required this.bankerCards,
    required this.playerTotal,
    required this.bankerTotal,
    required this.outcome,
  });

  final List<Card> playerCards;
  final List<Card> bankerCards;
  final int playerTotal;
  final int bankerTotal;
  final HandOutcome outcome;

  bool get playerDrewThirdCard => playerCards.length == 3;
  bool get bankerDrewThirdCard => bankerCards.length == 3;

  static bool playerShouldDraw(int initialTotal) => initialTotal <= 5;

  static int total(Iterable<Card> cards) =>
      cards.fold<int>(0, (sum, card) => sum + card.baccaratValue) % 10;

  static bool bankerShouldDraw({
    required int bankerTotal,
    required int? playerThirdCardValue,
  }) {
    if (playerThirdCardValue == null) return bankerTotal <= 5;
    return switch (bankerTotal) {
      0 || 1 || 2 => true,
      3 => playerThirdCardValue != 8,
      4 => playerThirdCardValue >= 2 && playerThirdCardValue <= 7,
      5 => playerThirdCardValue >= 4 && playerThirdCardValue <= 7,
      6 => playerThirdCardValue == 6 || playerThirdCardValue == 7,
      _ => false,
    };
  }

  /// Deals a complete hand. Six cards are reserved to avoid partial hands at
  /// the end of a finite shoe.
  static BaccaratHand? deal(BaccaratShoe shoe) {
    if (!shoe.canDealHand) return null;
    final player = <Card>[shoe.draw()!];
    final banker = <Card>[shoe.draw()!];
    player.add(shoe.draw()!);
    banker.add(shoe.draw()!);
    var playerTotal = total(player);
    var bankerTotal = total(banker);
    final natural = playerTotal >= 8 || bankerTotal >= 8;
    Card? playerThird;
    if (!natural && playerShouldDraw(playerTotal)) {
      playerThird = shoe.draw();
      if (playerThird == null) return null;
      player.add(playerThird);
      playerTotal = total(player);
    }
    if (!natural &&
        bankerShouldDraw(
          bankerTotal: bankerTotal,
          playerThirdCardValue: playerThird?.baccaratValue,
        )) {
      final third = shoe.draw();
      if (third == null) return null;
      banker.add(third);
      bankerTotal = total(banker);
    }
    return BaccaratHand(
      playerCards: List.unmodifiable(player),
      bankerCards: List.unmodifiable(banker),
      playerTotal: playerTotal,
      bankerTotal: bankerTotal,
      outcome: playerTotal > bankerTotal
          ? HandOutcome.playerWin
          : bankerTotal > playerTotal
          ? HandOutcome.bankerWin
          : HandOutcome.tie,
    );
  }
}
