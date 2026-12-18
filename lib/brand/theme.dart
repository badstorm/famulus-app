// The Famulus brand (duckpage-brand/brands/famulus): ink or paper grounds, green as the one accent, no red (a status
// is a word, never a colour), the system sans, mono for paths and module names.
import 'package:material_ui/material_ui.dart';

/// The brand's colours for one theme, read with `context.tokens`.
@immutable
class FamulusTokens extends ThemeExtension<FamulusTokens> {
  const FamulusTokens({
    required this.bg,
    required this.panel,
    required this.panel2,
    required this.line,
    required this.text,
    required this.muted,
    required this.leaf,
    required this.accent,
    required this.onAccent,
    required this.selected,
  });

  final Color bg;
  final Color panel;
  final Color panel2;
  final Color line;
  final Color text;
  final Color muted;

  /// The light green: the current agent, focus.
  final Color leaf;

  /// The one accent: the primary action of a view.
  final Color accent;
  final Color onAccent;
  final Color selected;

  static const ink = Color(0xFF080628);
  static const paper = Color(0xFFF7F5F2);
  static const green = Color(0xFF00963C);
  static const greenInk = Color(0xFF017C32);
  static const leafGreen = Color(0xFF6FD070);

  static const dark = FamulusTokens(
    bg: ink,
    panel: Color(0xFF14122A),
    panel2: Color(0xFF211F31),
    line: Color(0xFF34313F),
    text: paper,
    muted: Color(0xFFB6B1AA),
    leaf: leafGreen,
    accent: greenInk,
    onAccent: Color(0xFFFFFFFF),
    selected: Color(0xFF211F31),
  );

  static const light = FamulusTokens(
    bg: paper,
    panel: Color(0xFFFFFFFF),
    panel2: Color(0xFFEDEAE6),
    line: Color(0xFFD8D4CE),
    text: ink,
    muted: Color(0xFF4C4950),
    leaf: greenInk,
    accent: greenInk,
    onAccent: Color(0xFFFFFFFF),
    selected: Color(0xFFEDEAE6),
  );

  @override
  FamulusTokens copyWith() => this;

  @override
  FamulusTokens lerp(ThemeExtension<FamulusTokens>? other, double t) =>
      other is FamulusTokens && t >= 0.5 ? other : this;
}

const monoFamilies = ['JetBrains Mono', 'SF Mono', 'Menlo', 'Consolas', 'DejaVu Sans Mono', 'monospace'];

ThemeData famulusTheme(Brightness brightness) {
  final t = brightness == Brightness.dark ? FamulusTokens.dark : FamulusTokens.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: t.accent,
    onPrimary: t.onAccent,
    secondary: t.leaf,
    onSecondary: t.bg,
    error: t.text,
    onError: t.bg,
    surface: t.bg,
    onSurface: t.text,
    surfaceContainerLowest: t.bg,
    surfaceContainerLow: t.panel,
    surfaceContainer: t.panel,
    surfaceContainerHigh: t.panel2,
    surfaceContainerHighest: t.panel2,
    outline: t.line,
    outlineVariant: t.line,
    onSurfaceVariant: t.muted,
  );
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: BorderSide(color: t.line),
  );
  return ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: t.bg,
    dividerColor: t.line,
    dividerTheme: DividerThemeData(color: t.line, thickness: 1, space: 1),
    extensions: [t],
    visualDensity: VisualDensity.compact,
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: t.panel,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(borderSide: BorderSide(color: t.leaf)),
      hintStyle: TextStyle(color: t.muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: t.accent,
        foregroundColor: t.onAccent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: t.text,
        side: BorderSide(color: t.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: t.muted)),
    popupMenuTheme: PopupMenuThemeData(
      color: t.panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: t.line)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: t.panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: t.line)),
    ),
  );
}

extension FamulusContext on BuildContext {
  FamulusTokens get tokens => Theme.of(this).extension<FamulusTokens>()!;

  /// Small upper-case mono labels: section headings, origins, run numbers.
  TextStyle get label => TextStyle(
        fontFamily: monoFamilies.first,
        fontFamilyFallback: monoFamilies.sublist(1),
        fontSize: 11,
        letterSpacing: 1.3,
        color: tokens.muted,
      );

  TextStyle get mono => TextStyle(
        fontFamily: monoFamilies.first,
        fontFamilyFallback: monoFamilies.sublist(1),
        fontSize: 12,
        color: tokens.muted,
      );
}
