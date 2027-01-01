// package:flutter/material.dart is deprecated in Flutter >=3.47, but
// Flutter >=3.24 compatibility requires keeping it.
// ignore_for_file: deprecated_member_use

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'code_block_widget.dart';
import 'controller.dart';
import 'models.dart';
import 'registry.dart';
import 'theme.dart';

/// Builder override for standard fenced code blocks when no custom registry
/// builder matches the block's language tag.
typedef MarkdownCodeBlockBuilder = Widget Function(
  BuildContext context,
  CodeBlock block,
  StreamingMarkdownTheme theme,
);

/// Renders streaming Markdown from a [StreamingMarkdownController].
///
/// Frozen blocks are cached by [MarkdownBlock.id] so appending new chunks only
/// rebuilds the active trailing block(s).
class StreamingMarkdownView extends StatefulWidget {
  /// Creates a streaming Markdown view bound to [controller].
  const StreamingMarkdownView({
    super.key,
    required this.controller,
    this.registry,
    this.theme,
    this.onCopy,
    this.onLinkTap,
    this.padding = EdgeInsets.zero,
    this.selectable = false,
    this.codeBlockBuilder,
    this.streamingCursor,
  });

  /// Controller providing incrementally parsed Markdown blocks.
  final StreamingMarkdownController controller;

  /// Optional registry of custom widget builders keyed by fenced block tag.
  final MarkdownBlockRegistry? registry;

  /// Optional explicit theme override; falls back to `Theme.of(context)`.
  final StreamingMarkdownTheme? theme;

  /// Optional callback invoked when a built-in code block copy button is used.
  final ValueChanged<String>? onCopy;

  /// Optional callback invoked when a user taps a rendered Markdown link.
  final ValueChanged<String>? onLinkTap;

  /// Outer padding around the rendered Markdown content.
  final EdgeInsetsGeometry padding;

  /// Whether paragraph, heading, list, and table text can be selected.
  final bool selectable;

  /// Optional replacement builder for standard fenced code blocks.
  final MarkdownCodeBlockBuilder? codeBlockBuilder;

  /// Optional widget rendered after the final block while streaming is active.
  final Widget? streamingCursor;

  @override
  State<StreamingMarkdownView> createState() => _StreamingMarkdownViewState();
}

class _StreamingMarkdownViewState extends State<StreamingMarkdownView> {
  final Map<int, Widget> _frozenCache = <int, Widget>{};
  ThemeData? _cachedThemeData;
  StreamingMarkdownTheme? _cachedOverride;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant StreamingMarkdownView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _frozenCache.clear();
    }
    if (oldWidget.registry != widget.registry ||
        oldWidget.theme != widget.theme ||
        oldWidget.onCopy != widget.onCopy ||
        oldWidget.onLinkTap != widget.onLinkTap ||
        oldWidget.selectable != widget.selectable ||
        oldWidget.codeBlockBuilder != widget.codeBlockBuilder) {
      _frozenCache.clear();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _frozenCache.clear();
    super.dispose();
  }

  void _onControllerChanged() {
    if (widget.controller.frozenCount < _frozenCache.length) {
      _frozenCache.clear();
    }
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final flutterTheme = Theme.of(context);
    if (_cachedThemeData != flutterTheme || _cachedOverride != widget.theme) {
      _cachedThemeData = flutterTheme;
      _cachedOverride = widget.theme;
      _frozenCache.clear();
    }
    final resolvedTheme = StreamingMarkdownTheme.resolve(
      context,
      override: widget.theme,
    );

    final frozen = widget.controller.frozenBlocks;
    final active = widget.controller.activeBlocks;
    final total = frozen.length + active.length;
    final children = <Widget>[];

    for (var i = 0; i < frozen.length; i++) {
      final block = frozen[i];
      if (i > 0) {
        children.add(SizedBox(height: resolvedTheme.blockSpacing));
      }
      final cached = _frozenCache.putIfAbsent(
        block.id,
        () => KeyedSubtree(
          key: ValueKey<String>('md_frozen_${block.id}'),
          child: _buildBlock(context, block, resolvedTheme),
        ),
      );
      children.add(cached);
    }

    for (var i = 0; i < active.length; i++) {
      final block = active[i];
      if (frozen.length + i > 0) {
        children.add(SizedBox(height: resolvedTheme.blockSpacing));
      }
      children.add(
        KeyedSubtree(
          key: ValueKey<String>('md_active_${block.id}'),
          child: _buildBlock(context, block, resolvedTheme),
        ),
      );
    }

    if (widget.controller.isStreaming && widget.streamingCursor != null) {
      if (total > 0) {
        children.add(const SizedBox(height: 4));
      }
      children.add(
        Align(
          alignment: Alignment.centerLeft,
          child: widget.streamingCursor!,
        ),
      );
    }

    Widget content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );

    if (widget.padding != EdgeInsets.zero) {
      content = Padding(
        padding: widget.padding,
        child: content,
      );
    }
    return content;
  }

  Widget _buildBlock(
    BuildContext context,
    MarkdownBlock block,
    StreamingMarkdownTheme theme,
  ) {
    return switch (block) {
      HeadingBlock() => _InlineRichText(
          tokens: block.spans,
          baseStyle: theme.headingStyleFor(block.level),
          theme: theme,
          selectable: widget.selectable,
          onLinkTap: widget.onLinkTap,
        ),
      ParagraphBlock() => _InlineRichText(
          tokens: block.spans,
          baseStyle: theme.paragraphStyle,
          theme: theme,
          selectable: widget.selectable,
          onLinkTap: widget.onLinkTap,
        ),
      CodeBlock() => _buildCodeBlock(context, block, theme),
      ListBlock() => _buildListBlock(block, theme),
      BlockquoteBlock() => _buildBlockquote(context, block, theme),
      TableBlock() => _buildTable(block, theme),
      DividerBlock() => Divider(
          color: theme.dividerColor,
          thickness: theme.dividerThickness,
          height: theme.dividerThickness + 8,
        ),
    };
  }

  Widget _buildCodeBlock(
    BuildContext context,
    CodeBlock block,
    StreamingMarkdownTheme theme,
  ) {
    final customBuilder = widget.registry?.builderFor(block.language);
    if (customBuilder != null) {
      return customBuilder(context, block, theme);
    }
    if (widget.codeBlockBuilder != null) {
      return widget.codeBlockBuilder!(context, block, theme);
    }
    return MarkdownCodeBlockWidget(
      block: block,
      theme: theme,
      onCopy: widget.onCopy,
    );
  }

  Widget _buildListBlock(ListBlock block, StreamingMarkdownTheme theme) {
    final rows = <Widget>[];
    for (var i = 0; i < block.items.length; i++) {
      final item = block.items[i];
      if (i > 0) {
        rows.add(SizedBox(height: theme.listItemSpacing));
      }
      final marker = _buildListMarker(
        ordered: block.ordered,
        index: block.startIndex + i,
        checked: item.checked,
        theme: theme,
      );
      rows.add(
        Padding(
          padding: EdgeInsets.only(left: item.indent * theme.listIndent),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: block.ordered ? 26 : 20,
                child: marker,
              ),
              Expanded(
                child: _InlineRichText(
                  tokens: item.spans,
                  baseStyle: theme.paragraphStyle,
                  theme: theme,
                  selectable: widget.selectable,
                  onLinkTap: widget.onLinkTap,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: rows,
    );
  }

  Widget _buildListMarker({
    required bool ordered,
    required int index,
    required bool? checked,
    required StreamingMarkdownTheme theme,
  }) {
    if (checked != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Icon(
          checked
              ? Icons.check_box_rounded
              : Icons.check_box_outline_blank_rounded,
          size: 16,
          color: checked
              ? theme.blockquoteBorderColor
              : theme.paragraphStyle.color,
        ),
      );
    }
    return Text(
      ordered ? '$index.' : '•',
      style: theme.paragraphStyle.copyWith(fontWeight: FontWeight.w600),
    );
  }

  Widget _buildBlockquote(
    BuildContext context,
    BlockquoteBlock block,
    StreamingMarkdownTheme theme,
  ) {
    final nestedTheme = theme.copyWith(
      paragraphStyle: theme.blockquoteTextStyle,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.blockquoteBackgroundColor,
        border: Border(
          left: BorderSide(
            color: theme.blockquoteBorderColor,
            width: 3,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var i = 0; i < block.children.length; i++) ...<Widget>[
              if (i > 0) SizedBox(height: theme.blockSpacing * 0.75),
              _buildBlock(context, block.children[i], nestedTheme),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTable(TableBlock block, StreamingMarkdownTheme theme) {
    final colCount = block.headers.length;
    if (colCount == 0) {
      return const SizedBox.shrink();
    }

    final border = TableBorder.all(
      color: theme.tableBorderColor,
    );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        border: border,
        defaultColumnWidth: const IntrinsicColumnWidth(),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: <TableRow>[
          TableRow(
            decoration: BoxDecoration(
              color: theme.tableHeaderBackgroundColor,
            ),
            children: <Widget>[
              for (var c = 0; c < colCount; c++)
                Padding(
                  padding: theme.tableCellPadding,
                  child: _InlineRichText(
                    tokens: block.headers[c],
                    baseStyle: theme.tableHeaderStyle,
                    theme: theme,
                    selectable: widget.selectable,
                    textAlign: _mapAlignment(block.alignments[c]),
                    onLinkTap: widget.onLinkTap,
                  ),
                ),
            ],
          ),
          for (final row in block.rows)
            TableRow(
              children: <Widget>[
                for (var c = 0; c < colCount; c++)
                  Padding(
                    padding: theme.tableCellPadding,
                    child: _InlineRichText(
                      tokens:
                          c < row.length ? row[c] : const <InlineSpanToken>[],
                      baseStyle: theme.tableCellStyle,
                      theme: theme,
                      selectable: widget.selectable,
                      textAlign: _mapAlignment(block.alignments[c]),
                      onLinkTap: widget.onLinkTap,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  static TextAlign _mapAlignment(TableAlignment alignment) {
    return switch (alignment) {
      TableAlignment.left => TextAlign.left,
      TableAlignment.center => TextAlign.center,
      TableAlignment.right => TextAlign.right,
    };
  }
}

class _InlineRichText extends StatefulWidget {
  const _InlineRichText({
    required this.tokens,
    required this.baseStyle,
    required this.theme,
    required this.selectable,
    this.textAlign = TextAlign.start,
    this.onLinkTap,
  });

  final List<InlineSpanToken> tokens;
  final TextStyle baseStyle;
  final StreamingMarkdownTheme theme;
  final bool selectable;
  final TextAlign textAlign;
  final ValueChanged<String>? onLinkTap;

  @override
  State<_InlineRichText> createState() => _InlineRichTextState();
}

class _InlineRichTextState extends State<_InlineRichText> {
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final span = TextSpan(
      style: widget.baseStyle,
      children: _buildSpans(
        widget.tokens,
        widget.baseStyle,
        widget.theme,
        widget.onLinkTap,
      ),
    );

    if (widget.selectable) {
      return SelectableText.rich(
        span,
        textAlign: widget.textAlign,
      );
    }
    return Text.rich(
      span,
      textAlign: widget.textAlign,
    );
  }

  List<InlineSpan> _buildSpans(
    List<InlineSpanToken> tokens,
    TextStyle parentStyle,
    StreamingMarkdownTheme theme,
    ValueChanged<String>? onLinkTap, {
    TapGestureRecognizer? activeRecognizer,
  }) {
    final result = <InlineSpan>[];
    for (final token in tokens) {
      switch (token) {
        case PlainTextToken():
          result.add(
            TextSpan(
              text: token.text,
              recognizer: activeRecognizer,
            ),
          );
        case BoldToken():
          result.add(
            TextSpan(
              style: const TextStyle(fontWeight: FontWeight.w700),
              children: _buildSpans(
                token.children,
                parentStyle.copyWith(fontWeight: FontWeight.w700),
                theme,
                onLinkTap,
                activeRecognizer: activeRecognizer,
              ),
            ),
          );
        case ItalicToken():
          result.add(
            TextSpan(
              style: const TextStyle(fontStyle: FontStyle.italic),
              children: _buildSpans(
                token.children,
                parentStyle.copyWith(fontStyle: FontStyle.italic),
                theme,
                onLinkTap,
                activeRecognizer: activeRecognizer,
              ),
            ),
          );
        case StrikethroughToken():
          result.add(
            TextSpan(
              style: const TextStyle(decoration: TextDecoration.lineThrough),
              children: _buildSpans(
                token.children,
                parentStyle.copyWith(decoration: TextDecoration.lineThrough),
                theme,
                onLinkTap,
                activeRecognizer: activeRecognizer,
              ),
            ),
          );
        case InlineCodeToken():
          result.add(
            TextSpan(
              text: token.text,
              style: theme.inlineCodeStyle.copyWith(
                backgroundColor: theme.inlineCodeBackgroundColor,
              ),
              recognizer: activeRecognizer,
            ),
          );
        case LinkToken():
          TapGestureRecognizer? recognizer;
          if (onLinkTap != null) {
            recognizer = TapGestureRecognizer()
              ..onTap = () => onLinkTap(token.url);
            _recognizers.add(recognizer);
          }
          result.add(
            TextSpan(
              style: theme.linkStyle.copyWith(
                fontWeight: parentStyle.fontWeight,
                fontStyle: parentStyle.fontStyle,
              ),
              children: _buildSpans(
                token.children,
                theme.linkStyle,
                theme,
                onLinkTap,
                activeRecognizer: recognizer,
              ),
            ),
          );
      }
    }
    return result;
  }
}
