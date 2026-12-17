import 'package:material_ui/material_ui.dart';

/// Shared colors for the classic felt theme and Korean baccarat conventions.
class CasinoPalette {
  const CasinoPalette._();

  static const background = Color(0xFF071F18);
  static const felt = Color(0xFF0B3D2E);
  static const feltHighlight = Color(0xFF14513D);
  static const surface = Color(0xFF10352B);
  static const surfaceRaised = Color(0xFF164638);
  static const gold = Color(0xFFC9A227);
  static const cream = Color(0xFFF5EFE0);
  static const mutedText = Color(0xFFB8C8BB);
  static const border = Color(0xFF48685B);

  // Brightened from #C0392B and #2E6FDB so both remain readable on felt.
  static const player = Color(0xFFFF8F86);
  static const banker = Color(0xFF79A9FF);
  static const tie = Color(0xFF5BCB84);

  // Dark fills keep cream text readable in banners and selected controls.
  static const playerSurface = Color(0xFF742B27);
  static const bankerSurface = Color(0xFF1C4D91);
  static const tieSurface = Color(0xFF155A3D);
  static const profit = Color(0xFF5BCB84);
  static const loss = Color(0xFFFF8277);

  static const cardFace = Color(0xFFFFFDF5);
  static const cardRed = Color(0xFFC62835);
  static const cardInk = Color(0xFF18212B);
  static const noticeSurface = Color(0xFF3B3116);
  static const shadow = Color(0x55000000);
  static const cream70 = Color(0xB3F5EFE0);
  static const cream54 = Color(0x8AF5EFE0);
  static const cream38 = Color(0x61F5EFE0);
  static const cream24 = Color(0x3DF5EFE0);
}

@immutable
class CasinoColors extends ThemeExtension<CasinoColors> {
  const CasinoColors({
    required this.background,
    required this.felt,
    required this.gold,
    required this.cream,
    required this.player,
    required this.banker,
    required this.tie,
    required this.profit,
    required this.loss,
  });

  final Color background;
  final Color felt;
  final Color gold;
  final Color cream;
  final Color player;
  final Color banker;
  final Color tie;
  final Color profit;
  final Color loss;

  static const classic = CasinoColors(
    background: CasinoPalette.background,
    felt: CasinoPalette.felt,
    gold: CasinoPalette.gold,
    cream: CasinoPalette.cream,
    player: CasinoPalette.player,
    banker: CasinoPalette.banker,
    tie: CasinoPalette.tie,
    profit: CasinoPalette.profit,
    loss: CasinoPalette.loss,
  );

  static CasinoColors of(BuildContext context) =>
      Theme.of(context).extension<CasinoColors>() ?? classic;

  @override
  CasinoColors copyWith({
    Color? background,
    Color? felt,
    Color? gold,
    Color? cream,
    Color? player,
    Color? banker,
    Color? tie,
    Color? profit,
    Color? loss,
  }) => CasinoColors(
    background: background ?? this.background,
    felt: felt ?? this.felt,
    gold: gold ?? this.gold,
    cream: cream ?? this.cream,
    player: player ?? this.player,
    banker: banker ?? this.banker,
    tie: tie ?? this.tie,
    profit: profit ?? this.profit,
    loss: loss ?? this.loss,
  );

  @override
  CasinoColors lerp(ThemeExtension<CasinoColors>? other, double t) {
    if (other is! CasinoColors) return this;
    return CasinoColors(
      background: Color.lerp(background, other.background, t)!,
      felt: Color.lerp(felt, other.felt, t)!,
      gold: Color.lerp(gold, other.gold, t)!,
      cream: Color.lerp(cream, other.cream, t)!,
      player: Color.lerp(player, other.player, t)!,
      banker: Color.lerp(banker, other.banker, t)!,
      tie: Color.lerp(tie, other.tie, t)!,
      profit: Color.lerp(profit, other.profit, t)!,
      loss: Color.lerp(loss, other.loss, t)!,
    );
  }
}

ThemeData buildCasinoTheme() {
  final colors = ColorScheme.fromSeed(
    seedColor: CasinoPalette.gold,
    brightness: Brightness.dark,
    primary: CasinoPalette.gold,
    onPrimary: CasinoPalette.background,
    secondary: CasinoPalette.player,
    onSecondary: CasinoPalette.background,
    tertiary: CasinoPalette.tie,
    onTertiary: CasinoPalette.background,
    error: CasinoPalette.loss,
    onError: CasinoPalette.background,
    surface: CasinoPalette.surface,
    onSurface: CasinoPalette.cream,
    onSurfaceVariant: CasinoPalette.mutedText,
    outline: CasinoPalette.border,
  );

  final roundedShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
  );
  final inputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: CasinoPalette.border),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: colors,
    scaffoldBackgroundColor: CasinoPalette.background,
    canvasColor: CasinoPalette.surface,
    dividerColor: CasinoPalette.border,
    extensions: const [CasinoColors.classic],
    appBarTheme: const AppBarTheme(
      backgroundColor: CasinoPalette.background,
      foregroundColor: CasinoPalette.cream,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: CasinoPalette.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: CasinoPalette.border),
      ),
    ),
    textTheme: Typography.material2021().white.apply(
      bodyColor: CasinoPalette.cream,
      displayColor: CasinoPalette.cream,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: CasinoPalette.surfaceRaised,
      labelStyle: const TextStyle(color: CasinoPalette.mutedText),
      hintStyle: const TextStyle(color: CasinoPalette.mutedText),
      prefixIconColor: CasinoPalette.gold,
      border: inputBorder,
      enabledBorder: inputBorder,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: CasinoPalette.gold, width: 1.8),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: CasinoPalette.gold,
        foregroundColor: CasinoPalette.background,
        shape: roundedShape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: CasinoPalette.cream,
        side: const BorderSide(color: CasinoPalette.border),
        shape: roundedShape,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: CasinoPalette.gold),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: CasinoPalette.surfaceRaised,
      contentTextStyle: TextStyle(color: CasinoPalette.cream),
      behavior: SnackBarBehavior.floating,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: CasinoPalette.gold,
      linearTrackColor: CasinoPalette.border,
    ),
  );
}
