// package:flutter/material.dart is deprecated in Flutter >=3.47, but
// Flutter >=3.24 compatibility requires keeping it.
// ignore_for_file: deprecated_member_use

import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// Visual styling configuration for [StreamingMarkdownView].
///
/// Can be passed directly to [StreamingMarkdownView.theme] or registered on
/// `ThemeData.extensions` so every Markdown view in a subtree inherits it.
@immutable
class StreamingMarkdownTheme extends ThemeExtension<StreamingMarkdownTheme> {
  /// Creates a Markdown theme with explicit styling values.
  const StreamingMarkdownTheme({
    required this.paragraphStyle,
    required this.headingStyles,
    required this.inlineCodeStyle,
    required this.inlineCodeBackgroundColor,
    required this.linkStyle,
    required this.codeBlockStyle,
    required this.codeBlockBackgroundColor,
    required this.codeBlockHeaderColor,
    required this.codeBlockHeaderTextStyle,
    required this.codeBlockBorderColor,
    required this.codeBlockBorderRadius,
    required this.codeBlockPadding,
    required this.blockquoteBorderColor,
    required this.blockquoteBackgroundColor,
    required this.blockquoteTextStyle,
    required this.tableHeaderBackgroundColor,
    required this.tableBorderColor,
    required this.tableHeaderStyle,
    required this.tableCellStyle,
    required this.tableCellPadding,
    required this.dividerColor,
    required this.dividerThickness,
    required this.blockSpacing,
    required this.listItemSpacing,
    required this.listIndent,
    required this.copyButtonColor,
    this.copyLabel = 'Copy',
    this.copiedLabel = 'Copied',
  });

  /// Builds a sensible light or dark default derived from [theme].
  factory StreamingMarkdownTheme.fromTheme(ThemeData theme) {
    final scheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final isDark = theme.brightness == Brightness.dark;
    final baseBody = textTheme.bodyMedium ??
        TextStyle(fontSize: 15, height: 1.5, color: scheme.onSurface);
    final bodyColor = baseBody.color ?? scheme.onSurface;
    final codeBg =
        isDark ? scheme.surfaceContainerHigh : scheme.surfaceContainerHighest;
    final headerBg =
        isDark ? scheme.surfaceContainerHighest : scheme.surfaceContainer;
    final subtleBorder = scheme.outlineVariant;
    final tintBg = scheme.surfaceContainerLow;

    final mono = TextStyle(
      fontFamily: 'monospace',
      fontSize: (baseBody.fontSize ?? 15) * 0.9,
      height: 1.45,
      color: scheme.onSurface,
    );

    return StreamingMarkdownTheme(
      paragraphStyle: baseBody.copyWith(height: 1.55, color: bodyColor),
      headingStyles: <int, TextStyle>{
        1: (textTheme.headlineMedium ?? baseBody).copyWith(
          fontWeight: FontWeight.w700,
          color: bodyColor,
          height: 1.25,
        ),
        2: (textTheme.headlineSmall ?? baseBody).copyWith(
          fontWeight: FontWeight.w700,
          color: bodyColor,
          height: 1.3,
        ),
        3: (textTheme.titleLarge ?? baseBody).copyWith(
          fontWeight: FontWeight.w600,
          color: bodyColor,
          height: 1.35,
        ),
        4: (textTheme.titleMedium ?? baseBody).copyWith(
          fontWeight: FontWeight.w600,
          color: bodyColor,
          height: 1.35,
        ),
        5: (textTheme.titleSmall ?? baseBody).copyWith(
          fontWeight: FontWeight.w600,
          color: bodyColor,
          height: 1.4,
        ),
        6: (textTheme.labelLarge ?? baseBody).copyWith(
          fontWeight: FontWeight.w600,
          color: scheme.onSurfaceVariant,
          height: 1.4,
        ),
      },
      inlineCodeStyle: mono.copyWith(
        fontSize: (baseBody.fontSize ?? 15) * 0.88,
        color: scheme.onSurface,
      ),
      inlineCodeBackgroundColor: codeBg,
      linkStyle: baseBody.copyWith(
        color: scheme.primary,
        decoration: TextDecoration.underline,
        decorationColor: scheme.primary,
      ),
      codeBlockStyle: mono,
      codeBlockBackgroundColor: codeBg,
      codeBlockHeaderColor: headerBg,
      codeBlockHeaderTextStyle: (textTheme.labelMedium ?? mono).copyWith(
        fontWeight: FontWeight.w600,
        color: scheme.onSurfaceVariant,
      ),
      codeBlockBorderColor: subtleBorder,
      codeBlockBorderRadius: BorderRadius.circular(10),
      codeBlockPadding: const EdgeInsets.all(14),
      blockquoteBorderColor: scheme.primary,
      blockquoteBackgroundColor: tintBg,
      blockquoteTextStyle: baseBody.copyWith(
        color: scheme.onSurfaceVariant,
        height: 1.5,
      ),
      tableHeaderBackgroundColor: headerBg,
      tableBorderColor: subtleBorder,
      tableHeaderStyle: baseBody.copyWith(
        fontWeight: FontWeight.w600,
        color: bodyColor,
      ),
      tableCellStyle: baseBody.copyWith(color: bodyColor),
      tableCellPadding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 8,
      ),
      dividerColor: subtleBorder,
      dividerThickness: 1,
      blockSpacing: 12,
      listItemSpacing: 6,
      listIndent: 18,
      copyButtonColor: scheme.onSurfaceVariant,
    );
  }

  /// Resolves the active theme from [override], [ThemeData.extensions], or
  /// [StreamingMarkdownTheme.fromTheme].
  static StreamingMarkdownTheme resolve(
    BuildContext context, {
    StreamingMarkdownTheme? override,
  }) {
    if (override != null) {
      return override;
    }
    final theme = Theme.of(context);
    return theme.extension<StreamingMarkdownTheme>() ??
        StreamingMarkdownTheme.fromTheme(theme);
  }

  /// Text style applied to paragraphs.
  final TextStyle paragraphStyle;

  /// Map of heading levels (`1`–`6`) to their corresponding [TextStyle].
  final Map<int, TextStyle> headingStyles;

  /// Text style applied to inline code spans.
  final TextStyle inlineCodeStyle;

  /// Background color behind inline code spans.
  final Color inlineCodeBackgroundColor;

  /// Text style applied to hyperlinks.
  final TextStyle linkStyle;

  /// Monospace text style used inside fenced code blocks.
  final TextStyle codeBlockStyle;

  /// Background color for fenced code block bodies.
  final Color codeBlockBackgroundColor;

  /// Background color for fenced code block headers.
  final Color codeBlockHeaderColor;

  /// Text style for the language badge in code block headers.
  final TextStyle codeBlockHeaderTextStyle;

  /// Border color surrounding fenced code blocks.
  final Color codeBlockBorderColor;

  /// Corner radius for fenced code blocks.
  final BorderRadius codeBlockBorderRadius;

  /// Inner padding around code block source text.
  final EdgeInsets codeBlockPadding;

  /// Accent color for the left border of blockquotes.
  final Color blockquoteBorderColor;

  /// Background fill color inside blockquotes.
  final Color blockquoteBackgroundColor;

  /// Text style used inside blockquotes.
  final TextStyle blockquoteTextStyle;

  /// Background color of table header rows.
  final Color tableHeaderBackgroundColor;

  /// Color of table grid borders.
  final Color tableBorderColor;

  /// Text style for table header cells.
  final TextStyle tableHeaderStyle;

  /// Text style for table body cells.
  final TextStyle tableCellStyle;

  /// Padding applied inside each table cell.
  final EdgeInsets tableCellPadding;

  /// Color of horizontal rule dividers.
  final Color dividerColor;

  /// Stroke thickness of horizontal rule dividers.
  final double dividerThickness;

  /// Vertical gap between consecutive top-level blocks.
  final double blockSpacing;

  /// Vertical gap between items inside a list block.
  final double listItemSpacing;

  /// Horizontal indentation step per nested list level.
  final double listIndent;

  /// Icon and text color for the code block copy button.
  final Color copyButtonColor;

  /// Label displayed on the code block copy button.
  final String copyLabel;

  /// Temporary label displayed after code is copied.
  final String copiedLabel;

  /// Returns the [TextStyle] for heading [level], clamped to `1..6`.
  TextStyle headingStyleFor(int level) {
    final clamped = level.clamp(1, 6);
    return headingStyles[clamped] ?? paragraphStyle;
  }

  @override
  StreamingMarkdownTheme copyWith({
    TextStyle? paragraphStyle,
    Map<int, TextStyle>? headingStyles,
    TextStyle? inlineCodeStyle,
    Color? inlineCodeBackgroundColor,
    TextStyle? linkStyle,
    TextStyle? codeBlockStyle,
    Color? codeBlockBackgroundColor,
    Color? codeBlockHeaderColor,
    TextStyle? codeBlockHeaderTextStyle,
    Color? codeBlockBorderColor,
    BorderRadius? codeBlockBorderRadius,
    EdgeInsets? codeBlockPadding,
    Color? blockquoteBorderColor,
    Color? blockquoteBackgroundColor,
    TextStyle? blockquoteTextStyle,
    Color? tableHeaderBackgroundColor,
    Color? tableBorderColor,
    TextStyle? tableHeaderStyle,
    TextStyle? tableCellStyle,
    EdgeInsets? tableCellPadding,
    Color? dividerColor,
    double? dividerThickness,
    double? blockSpacing,
    double? listItemSpacing,
    double? listIndent,
    Color? copyButtonColor,
    String? copyLabel,
    String? copiedLabel,
  }) {
    return StreamingMarkdownTheme(
      paragraphStyle: paragraphStyle ?? this.paragraphStyle,
      headingStyles: headingStyles ?? this.headingStyles,
      inlineCodeStyle: inlineCodeStyle ?? this.inlineCodeStyle,
      inlineCodeBackgroundColor:
          inlineCodeBackgroundColor ?? this.inlineCodeBackgroundColor,
      linkStyle: linkStyle ?? this.linkStyle,
      codeBlockStyle: codeBlockStyle ?? this.codeBlockStyle,
      codeBlockBackgroundColor:
          codeBlockBackgroundColor ?? this.codeBlockBackgroundColor,
      codeBlockHeaderColor: codeBlockHeaderColor ?? this.codeBlockHeaderColor,
      codeBlockHeaderTextStyle:
          codeBlockHeaderTextStyle ?? this.codeBlockHeaderTextStyle,
      codeBlockBorderColor: codeBlockBorderColor ?? this.codeBlockBorderColor,
      codeBlockBorderRadius:
          codeBlockBorderRadius ?? this.codeBlockBorderRadius,
      codeBlockPadding: codeBlockPadding ?? this.codeBlockPadding,
      blockquoteBorderColor:
          blockquoteBorderColor ?? this.blockquoteBorderColor,
      blockquoteBackgroundColor:
          blockquoteBackgroundColor ?? this.blockquoteBackgroundColor,
      blockquoteTextStyle: blockquoteTextStyle ?? this.blockquoteTextStyle,
      tableHeaderBackgroundColor:
          tableHeaderBackgroundColor ?? this.tableHeaderBackgroundColor,
      tableBorderColor: tableBorderColor ?? this.tableBorderColor,
      tableHeaderStyle: tableHeaderStyle ?? this.tableHeaderStyle,
      tableCellStyle: tableCellStyle ?? this.tableCellStyle,
      tableCellPadding: tableCellPadding ?? this.tableCellPadding,
      dividerColor: dividerColor ?? this.dividerColor,
      dividerThickness: dividerThickness ?? this.dividerThickness,
      blockSpacing: blockSpacing ?? this.blockSpacing,
      listItemSpacing: listItemSpacing ?? this.listItemSpacing,
      listIndent: listIndent ?? this.listIndent,
      copyButtonColor: copyButtonColor ?? this.copyButtonColor,
      copyLabel: copyLabel ?? this.copyLabel,
      copiedLabel: copiedLabel ?? this.copiedLabel,
    );
  }

  @override
  StreamingMarkdownTheme lerp(
    covariant ThemeExtension<StreamingMarkdownTheme>? other,
    double t,
  ) {
    if (other is! StreamingMarkdownTheme) {
      return this;
    }
    final lerpedHeadings = <int, TextStyle>{
      for (var level = 1; level <= 6; level++)
        level: TextStyle.lerp(
              headingStyleFor(level),
              other.headingStyleFor(level),
              t,
            ) ??
            other.headingStyleFor(level),
    };
    return StreamingMarkdownTheme(
      paragraphStyle: TextStyle.lerp(paragraphStyle, other.paragraphStyle, t) ??
          other.paragraphStyle,
      headingStyles: lerpedHeadings,
      inlineCodeStyle:
          TextStyle.lerp(inlineCodeStyle, other.inlineCodeStyle, t) ??
              other.inlineCodeStyle,
      inlineCodeBackgroundColor: Color.lerp(
            inlineCodeBackgroundColor,
            other.inlineCodeBackgroundColor,
            t,
          ) ??
          other.inlineCodeBackgroundColor,
      linkStyle:
          TextStyle.lerp(linkStyle, other.linkStyle, t) ?? other.linkStyle,
      codeBlockStyle: TextStyle.lerp(codeBlockStyle, other.codeBlockStyle, t) ??
          other.codeBlockStyle,
      codeBlockBackgroundColor: Color.lerp(
            codeBlockBackgroundColor,
            other.codeBlockBackgroundColor,
            t,
          ) ??
          other.codeBlockBackgroundColor,
      codeBlockHeaderColor:
          Color.lerp(codeBlockHeaderColor, other.codeBlockHeaderColor, t) ??
              other.codeBlockHeaderColor,
      codeBlockHeaderTextStyle: TextStyle.lerp(
            codeBlockHeaderTextStyle,
            other.codeBlockHeaderTextStyle,
            t,
          ) ??
          other.codeBlockHeaderTextStyle,
      codeBlockBorderColor:
          Color.lerp(codeBlockBorderColor, other.codeBlockBorderColor, t) ??
              other.codeBlockBorderColor,
      codeBlockBorderRadius: BorderRadius.lerp(
            codeBlockBorderRadius,
            other.codeBlockBorderRadius,
            t,
          ) ??
          other.codeBlockBorderRadius,
      codeBlockPadding:
          EdgeInsets.lerp(codeBlockPadding, other.codeBlockPadding, t) ??
              other.codeBlockPadding,
      blockquoteBorderColor:
          Color.lerp(blockquoteBorderColor, other.blockquoteBorderColor, t) ??
              other.blockquoteBorderColor,
      blockquoteBackgroundColor: Color.lerp(
            blockquoteBackgroundColor,
            other.blockquoteBackgroundColor,
            t,
          ) ??
          other.blockquoteBackgroundColor,
      blockquoteTextStyle:
          TextStyle.lerp(blockquoteTextStyle, other.blockquoteTextStyle, t) ??
              other.blockquoteTextStyle,
      tableHeaderBackgroundColor: Color.lerp(
            tableHeaderBackgroundColor,
            other.tableHeaderBackgroundColor,
            t,
          ) ??
          other.tableHeaderBackgroundColor,
      tableBorderColor:
          Color.lerp(tableBorderColor, other.tableBorderColor, t) ??
              other.tableBorderColor,
      tableHeaderStyle:
          TextStyle.lerp(tableHeaderStyle, other.tableHeaderStyle, t) ??
              other.tableHeaderStyle,
      tableCellStyle: TextStyle.lerp(tableCellStyle, other.tableCellStyle, t) ??
          other.tableCellStyle,
      tableCellPadding:
          EdgeInsets.lerp(tableCellPadding, other.tableCellPadding, t) ??
              other.tableCellPadding,
      dividerColor:
          Color.lerp(dividerColor, other.dividerColor, t) ?? other.dividerColor,
      dividerThickness:
          lerpDouble(dividerThickness, other.dividerThickness, t) ??
              other.dividerThickness,
      blockSpacing:
          lerpDouble(blockSpacing, other.blockSpacing, t) ?? other.blockSpacing,
      listItemSpacing: lerpDouble(listItemSpacing, other.listItemSpacing, t) ??
          other.listItemSpacing,
      listIndent:
          lerpDouble(listIndent, other.listIndent, t) ?? other.listIndent,
      copyButtonColor: Color.lerp(copyButtonColor, other.copyButtonColor, t) ??
          other.copyButtonColor,
      copyLabel: t < 0.5 ? copyLabel : other.copyLabel,
      copiedLabel: t < 0.5 ? copiedLabel : other.copiedLabel,
    );
  }
}
