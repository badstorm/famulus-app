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
  // One scale for the whole app: 14 for reading and typing, 12 for what goes beside it, headings by weight.
  final base = (brightness == Brightness.dark ? Typography.material2021().white : Typography.material2021().black)
      .apply(bodyColor: t.text, displayColor: t.text);
  final text = base.copyWith(
    headlineSmall: base.headlineSmall!.copyWith(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.4, height: 1.2),
    titleLarge: base.titleLarge!.copyWith(fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: -0.2, height: 1.25),
    titleMedium: base.titleMedium!.copyWith(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: 0, height: 1.3),
    titleSmall: base.titleSmall!.copyWith(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0, height: 1.3),
    bodyLarge: base.bodyLarge!.copyWith(fontSize: 14, letterSpacing: 0, height: 1.4),
    bodyMedium: base.bodyMedium!.copyWith(fontSize: 14, letterSpacing: 0, height: 1.4),
    bodySmall: base.bodySmall!.copyWith(fontSize: 12, letterSpacing: 0, height: 1.35, color: t.muted),
    labelLarge: base.labelLarge!.copyWith(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0),
    labelMedium: base.labelMedium!.copyWith(fontSize: 12, letterSpacing: 0),
    labelSmall: base.labelSmall!.copyWith(fontSize: 11, letterSpacing: 0),
  );
  final buttonText = WidgetStatePropertyAll(text.labelLarge);
  const buttonSize = WidgetStatePropertyAll(Size(0, 36));
  const buttonPadding = WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14));
  final buttonShape = WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)));
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: BorderSide(color: t.line),
  );
  return ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: t.bg,
    textTheme: text,
    hoverColor: t.selected.withValues(alpha: 0.6),
    focusColor: t.selected,
    splashFactory: NoSplash.splashFactory,
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: t.text, borderRadius: BorderRadius.circular(6)),
      textStyle: text.bodySmall!.copyWith(color: t.bg),
      waitDuration: const Duration(milliseconds: 500),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(t.line),
      radius: const Radius.circular(4),
      thickness: const WidgetStatePropertyAll(6),
    ),
    dividerColor: t.line,
    dividerTheme: DividerThemeData(color: t.line, thickness: 1, space: 1),
    extensions: [t],
    visualDensity: VisualDensity.standard,
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      fillColor: t.panel,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(borderSide: BorderSide(color: t.leaf)),
      hintStyle: text.bodyMedium!.copyWith(color: t.muted),
      labelStyle: text.bodyMedium!.copyWith(color: t.muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(backgroundColor: t.accent, foregroundColor: t.onAccent, elevation: 0).copyWith(
        textStyle: buttonText,
        minimumSize: buttonSize,
        padding: buttonPadding,
        shape: buttonShape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(foregroundColor: t.text, side: BorderSide(color: t.line)).copyWith(
        textStyle: buttonText,
        minimumSize: buttonSize,
        padding: buttonPadding,
        shape: buttonShape,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: t.muted).copyWith(
        textStyle: WidgetStatePropertyAll(text.labelLarge!.copyWith(fontWeight: FontWeight.w500)),
        minimumSize: buttonSize,
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10)),
        shape: buttonShape,
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: t.panel,
      elevation: 6,
      shadowColor: const Color(0x33080628),
      surfaceTintColor: Colors.transparent,
      textStyle: text.bodyMedium,
      labelTextStyle: WidgetStatePropertyAll(text.bodyMedium),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: t.line)),
    ),
    canvasColor: t.panel,
    chipTheme: ChipThemeData(
      backgroundColor: t.panel,
      selectedColor: t.selected,
      side: BorderSide(color: t.line),
      labelStyle: text.bodyMedium!.copyWith(fontSize: 13),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: t.text,
      contentTextStyle: text.bodyMedium!.copyWith(color: t.bg),
      actionTextColor: t.bg,
      behavior: SnackBarBehavior.floating,
      width: 520,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: t.leaf, linearTrackColor: t.panel2, circularTrackColor: Colors.transparent),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.onAccent : t.muted),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.accent : t.panel2),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.accent : t.line),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.accent : Colors.transparent),
      checkColor: WidgetStatePropertyAll(t.onAccent),
      side: BorderSide(color: t.muted, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: t.panel,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyMedium,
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
