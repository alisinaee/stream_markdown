import 'package:flutter/foundation.dart';

/// Horizontal alignment for a column inside a [TableBlock].
enum TableAlignment {
  /// Left-aligned column content (default).
  left,

  /// Center-aligned column content.
  center,

  /// Right-aligned column content.
  right,
}

/// Base class for all inline Markdown tokens parsed inside blocks.
@immutable
sealed class InlineSpanToken {
  /// Creates an inline span token.
  const InlineSpanToken();

  /// Returns the flattened plain-text content represented by this token.
  String get plainText;
}

/// Unstyled plain text token.
@immutable
final class PlainTextToken extends InlineSpanToken {
  /// Creates a plain text token with [text].
  const PlainTextToken(this.text);

  /// The literal text content.
  final String text;

  @override
  String get plainText => text;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is PlainTextToken && other.text == text;

  @override
  int get hashCode => Object.hash(PlainTextToken, text);

  @override
  String toString() => 'PlainTextToken($text)';
}

/// Bold (strong emphasis) inline token wrapping [children].
@immutable
final class BoldToken extends InlineSpanToken {
  /// Creates a bold token containing [children].
  const BoldToken(this.children);

  /// Nested inline tokens rendered in bold.
  final List<InlineSpanToken> children;

  @override
  String get plainText => children.map((token) => token.plainText).join();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is BoldToken && listEquals(other.children, children);

  @override
  int get hashCode => Object.hash(BoldToken, Object.hashAll(children));

  @override
  String toString() => 'BoldToken($children)';
}

/// Italic (emphasis) inline token wrapping [children].
@immutable
final class ItalicToken extends InlineSpanToken {
  /// Creates an italic token containing [children].
  const ItalicToken(this.children);

  /// Nested inline tokens rendered in italic.
  final List<InlineSpanToken> children;

  @override
  String get plainText => children.map((token) => token.plainText).join();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is ItalicToken && listEquals(other.children, children);

  @override
  int get hashCode => Object.hash(ItalicToken, Object.hashAll(children));

  @override
  String toString() => 'ItalicToken($children)';
}

/// Strikethrough inline token wrapping [children].
@immutable
final class StrikethroughToken extends InlineSpanToken {
  /// Creates a strikethrough token containing [children].
  const StrikethroughToken(this.children);

  /// Nested inline tokens rendered with a strikethrough decoration.
  final List<InlineSpanToken> children;

  @override
  String get plainText => children.map((token) => token.plainText).join();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is StrikethroughToken && listEquals(other.children, children);

  @override
  int get hashCode => Object.hash(StrikethroughToken, Object.hashAll(children));

  @override
  String toString() => 'StrikethroughToken($children)';
}

/// Inline monospace code span token.
@immutable
final class InlineCodeToken extends InlineSpanToken {
  /// Creates an inline code token with literal [text].
  const InlineCodeToken(this.text);

  /// The raw code text inside backticks.
  final String text;

  @override
  String get plainText => text;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is InlineCodeToken && other.text == text;

  @override
  int get hashCode => Object.hash(InlineCodeToken, text);

  @override
  String toString() => 'InlineCodeToken($text)';
}

/// Image inline token. The view shows [alt] unless you give it an image builder.
@immutable
final class ImageToken extends InlineSpanToken {
  /// Creates an image token with the text [alt] and the source [url].
  const ImageToken({required this.alt, required this.url});

  /// The text between the brackets.
  final String alt;

  /// The image source, exactly as written.
  final String url;

  @override
  String get plainText => alt;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is ImageToken && other.alt == alt && other.url == url;

  @override
  int get hashCode => Object.hash(ImageToken, alt, url);

  @override
  String toString() => 'ImageToken(alt: $alt, url: $url)';
}

/// Hyperlink inline token with display [children] and target [url].
@immutable
final class LinkToken extends InlineSpanToken {
  /// Creates a link token with [children] and target [url].
  const LinkToken({
    required this.children,
    required this.url,
  });

  /// Display inline tokens for the link label.
  final List<InlineSpanToken> children;

  /// Target destination URL or anchor.
  final String url;

  @override
  String get plainText => children.map((token) => token.plainText).join();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LinkToken && other.url == url && listEquals(other.children, children);

  @override
  int get hashCode => Object.hash(LinkToken, url, Object.hashAll(children));

  @override
  String toString() => 'LinkToken(url: $url, children: $children)';
}

/// A single item inside a [ListBlock].
@immutable
final class ListItem {
  /// Creates a list item.
  const ListItem({
    required this.spans,
    this.checked,
    this.indent = 0,
    this.number,
    this.children = const <MarkdownBlock>[],
  });

  /// Parsed inline spans for this item.
  final List<InlineSpanToken> spans;

  /// Task list checkbox state, or `null` for standard list items.
  final bool? checked;

  /// Zero-based nesting level derived from leading indentation.
  final int indent;

  /// The number shown before an ordered item, or `null` for a bullet or a task.
  final int? number;

  /// Blocks inside the item after its first paragraph, such as a fenced code block.
  final List<MarkdownBlock> children;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ListItem &&
          other.checked == checked &&
          other.indent == indent &&
          other.number == number &&
          listEquals(other.spans, spans) &&
          listEquals(other.children, children);

  @override
  int get hashCode =>
      Object.hash(checked, indent, number, Object.hashAll(spans), Object.hashAll(children));

  @override
  String toString() => 'ListItem(indent: $indent, checked: $checked, number: $number, '
      'spans: $spans, children: $children)';
}

/// Base class for all block-level Markdown AST nodes.
@immutable
sealed class MarkdownBlock {
  /// Creates a Markdown block node.
  const MarkdownBlock({
    required this.id,
    required this.raw,
    this.isComplete = true,
  });

  /// Monotonic identifier assigned by [IncrementalMarkdownParser].
  ///
  /// Frozen blocks keep their [id] permanently for the lifetime of the parse
  /// session, enabling stable widget keys and caching.
  final int id;

  /// Normalized raw Markdown source for this block.
  final String raw;

  /// Whether this block is finalized (`true`) or still actively streaming.
  final bool isComplete;
}

/// Heading block (`#` through `######` or Setext heading).
@immutable
final class HeadingBlock extends MarkdownBlock {
  /// Creates a heading block.
  const HeadingBlock({
    required super.id,
    required this.level,
    required this.spans,
    required super.raw,
    super.isComplete = true,
  });

  /// Heading level from `1` (largest) to `6` (smallest).
  final int level;

  /// Parsed inline spans inside the heading text.
  final List<InlineSpanToken> spans;

  /// Returns a copy with [isComplete] set to `true`.
  HeadingBlock copyWithComplete() => HeadingBlock(
        id: id,
        level: level,
        spans: spans,
        raw: raw,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HeadingBlock &&
          other.id == id &&
          other.level == level &&
          other.raw == raw &&
          other.isComplete == isComplete &&
          listEquals(other.spans, spans);

  @override
  int get hashCode => Object.hash(
        HeadingBlock,
        id,
        level,
        raw,
        isComplete,
        Object.hashAll(spans),
      );
}

/// Paragraph block containing parsed inline spans.
@immutable
final class ParagraphBlock extends MarkdownBlock {
  /// Creates a paragraph block.
  const ParagraphBlock({
    required super.id,
    required this.spans,
    required super.raw,
    super.isComplete = true,
  });

  /// Parsed inline spans inside the paragraph.
  final List<InlineSpanToken> spans;

  /// Returns a copy with [isComplete] set to `true`.
  ParagraphBlock copyWithComplete() => ParagraphBlock(
        id: id,
        spans: spans,
        raw: raw,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ParagraphBlock &&
          other.id == id &&
          other.raw == raw &&
          other.isComplete == isComplete &&
          listEquals(other.spans, spans);

  @override
  int get hashCode => Object.hash(ParagraphBlock, id, raw, isComplete, Object.hashAll(spans));
}

/// Fenced code block (```` ``` ```` or `~~~`).
///
/// Custom GenUI widgets can also be matched against [language] via
/// [MarkdownBlockRegistry].
@immutable
final class CodeBlock extends MarkdownBlock {
  /// Creates a fenced code block.
  const CodeBlock({
    required super.id,
    required this.language,
    required this.code,
    required super.raw,
    this.infoString = '',
    this.fence = '```',
    super.isComplete = true,
  });

  /// Lowercased primary language or custom tag from the opening fence.
  final String language;

  /// Full trimmed info string following the opening fence marker.
  final String infoString;

  /// Raw code payload inside the fence.
  final String code;

  /// The opening fence marker (for example ```` ``` ```` or `~~~`).
  final String fence;

  /// Returns a copy with [isComplete] set to `true`.
  CodeBlock copyWithComplete() => CodeBlock(
        id: id,
        language: language,
        infoString: infoString,
        code: code,
        fence: fence,
        raw: raw,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CodeBlock &&
          other.id == id &&
          other.language == language &&
          other.infoString == infoString &&
          other.code == code &&
          other.fence == fence &&
          other.raw == raw &&
          other.isComplete == isComplete;

  @override
  int get hashCode => Object.hash(
        CodeBlock,
        id,
        language,
        infoString,
        code,
        fence,
        raw,
        isComplete,
      );
}

/// Ordered or unordered list block.
@immutable
final class ListBlock extends MarkdownBlock {
  /// Creates a list block.
  const ListBlock({
    required super.id,
    required this.ordered,
    required this.items,
    required super.raw,
    this.startIndex = 1,
    super.isComplete = true,
  });

  /// `true` for numbered lists, `false` for bulleted or task lists.
  final bool ordered;

  /// Starting number for ordered lists.
  final int startIndex;

  /// Items belonging to this list.
  final List<ListItem> items;

  /// Returns a copy with [isComplete] set to `true`.
  ListBlock copyWithComplete() => ListBlock(
        id: id,
        ordered: ordered,
        startIndex: startIndex,
        items: items,
        raw: raw,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ListBlock &&
          other.id == id &&
          other.ordered == ordered &&
          other.startIndex == startIndex &&
          other.raw == raw &&
          other.isComplete == isComplete &&
          listEquals(other.items, items);

  @override
  int get hashCode => Object.hash(
        ListBlock,
        id,
        ordered,
        startIndex,
        raw,
        isComplete,
        Object.hashAll(items),
      );
}

/// Blockquote block containing nested [children] blocks.
@immutable
final class BlockquoteBlock extends MarkdownBlock {
  /// Creates a blockquote block.
  const BlockquoteBlock({
    required super.id,
    required this.children,
    required super.raw,
    super.isComplete = true,
  });

  /// Nested blocks parsed from the stripped blockquote content.
  final List<MarkdownBlock> children;

  /// Returns a copy with [isComplete] set to `true`.
  BlockquoteBlock copyWithComplete() => BlockquoteBlock(
        id: id,
        children: children,
        raw: raw,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BlockquoteBlock &&
          other.id == id &&
          other.raw == raw &&
          other.isComplete == isComplete &&
          listEquals(other.children, children);

  @override
  int get hashCode => Object.hash(
        BlockquoteBlock,
        id,
        raw,
        isComplete,
        Object.hashAll(children),
      );
}

/// GFM-style pipe table block.
@immutable
final class TableBlock extends MarkdownBlock {
  /// Creates a table block.
  const TableBlock({
    required super.id,
    required this.headers,
    required this.alignments,
    required this.rows,
    required super.raw,
    super.isComplete = true,
  });

  /// Parsed inline spans for each header cell.
  final List<List<InlineSpanToken>> headers;

  /// Column alignments matching [headers].
  final List<TableAlignment> alignments;

  /// Body rows, each padded or truncated to match [headers] length.
  final List<List<List<InlineSpanToken>>> rows;

  /// Returns a copy with [isComplete] set to `true`.
  TableBlock copyWithComplete() => TableBlock(
        id: id,
        headers: headers,
        alignments: alignments,
        rows: rows,
        raw: raw,
      );

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! TableBlock ||
        other.id != id ||
        other.raw != raw ||
        other.isComplete != isComplete ||
        !listEquals(other.alignments, alignments) ||
        other.headers.length != headers.length ||
        other.rows.length != rows.length) {
      return false;
    }
    for (var i = 0; i < headers.length; i++) {
      if (!listEquals(other.headers[i], headers[i])) return false;
    }
    for (var r = 0; r < rows.length; r++) {
      final a = rows[r];
      final b = other.rows[r];
      if (a.length != b.length) return false;
      for (var c = 0; c < a.length; c++) {
        if (!listEquals(a[c], b[c])) return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        TableBlock,
        id,
        raw,
        isComplete,
        Object.hashAll(alignments),
        Object.hashAll(headers.map(Object.hashAll)),
        Object.hashAll(rows.map((r) => Object.hashAll(r.map(Object.hashAll)))),
      );
}

/// Thematic break / horizontal rule block (`---`, `***`, or `___`).
@immutable
final class DividerBlock extends MarkdownBlock {
  /// Creates a divider block.
  const DividerBlock({
    required super.id,
    required super.raw,
    super.isComplete = true,
  });

  /// Returns a copy with [isComplete] set to `true`.
  DividerBlock copyWithComplete() => DividerBlock(
        id: id,
        raw: raw,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DividerBlock && other.id == id && other.raw == raw && other.isComplete == isComplete;

  @override
  int get hashCode => Object.hash(DividerBlock, id, raw, isComplete);
}
