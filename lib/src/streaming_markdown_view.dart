// package:flutter/material.dart is deprecated in Flutter >=3.47, but
// Flutter >=3.24 compatibility requires keeping it.
// ignore_for_file: deprecated_member_use

import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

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

/// Builds the widget for an image. Without one, the view shows the [alt] text.
typedef MarkdownImageBuilder = Widget Function(BuildContext context, String url, String alt);

/// Shows the Markdown of a [StreamingMarkdownController] and follows it as it grows.
///
/// Frozen blocks are built once. An [append](StreamingMarkdownController.append) builds only the
/// blocks at the end. The view has no scrolling of its own, so put it in a scroll view.
///
/// The view opens no link and loads no image by itself.
class StreamingMarkdownView extends StatefulWidget {
  /// Creates a view of [controller].
  const StreamingMarkdownView({
    super.key,
    required this.controller,
    this.registry,
    this.theme,
    this.onCopy,
    this.onLinkTap,
    this.imageBuilder,
    this.padding = EdgeInsets.zero,
    this.selectable = false,
    this.codeBlockBuilder,
    this.streamingCursor,
  });

  /// The text to show.
  final StreamingMarkdownController controller;

  /// Your widgets for fenced blocks, by tag. Register them all before the first build: frozen
  /// blocks are only built again when a different registry object is passed.
  final MarkdownBlockRegistry? registry;

  /// The look. Without it, the [StreamingMarkdownTheme] of the app theme or a default is used.
  final StreamingMarkdownTheme? theme;

  /// Called with the code after the copy button of a code block is used.
  final ValueChanged<String>? onCopy;

  /// Called when a link is tapped, with the address as written, including `javascript:` and `data:`
  /// addresses. Check it before you open it. Without this callback links cannot be tapped.
  final ValueChanged<String>? onLinkTap;

  /// Builds images. Without it the alternative text is shown and nothing is loaded.
  final MarkdownImageBuilder? imageBuilder;

  /// Space around the content.
  final EdgeInsetsGeometry padding;

  /// Makes each piece of text selectable on its own. Leave it off and use a [SelectionArea] to let
  /// a selection run across blocks.
  final bool selectable;

  /// Replaces the built-in code block. A registry builder for the tag comes first.
  final MarkdownCodeBlockBuilder? codeBlockBuilder;

  /// A widget shown after the last block while the text is streaming.
  final Widget? streamingCursor;

  @override
  State<StreamingMarkdownView> createState() => _StreamingMarkdownViewState();
}

/// Blocks are laid out in groups of this size, so that an append does not touch every frozen block.
const int _groupSize = 32;

typedef _Cached = ({MarkdownBlock first, MarkdownBlock last, Widget widget});

class _StreamingMarkdownViewState extends State<StreamingMarkdownView> {
  final Map<int, _Cached> _blockCache = <int, _Cached>{};
  final Map<int, _Cached> _groupCache = <int, _Cached>{};
  final _LineBreakSelectionDelegate _selection = _LineBreakSelectionDelegate();
  ThemeData? _themeData;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(StreamingMarkdownView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final newController = oldWidget.controller != widget.controller;
    if (newController) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
    // New callbacks do not matter: blocks call through to the current ones.
    if (newController ||
        oldWidget.registry != widget.registry ||
        oldWidget.theme != widget.theme ||
        oldWidget.selectable != widget.selectable ||
        oldWidget.codeBlockBuilder != widget.codeBlockBuilder ||
        oldWidget.imageBuilder != widget.imageBuilder ||
        (oldWidget.onLinkTap == null) != (widget.onLinkTap == null)) {
      _clearCache();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _selection.dispose();
    super.dispose();
  }

  void _clearCache() {
    _blockCache.clear();
    _groupCache.clear();
  }

  void _onControllerChanged() {
    if (widget.controller.frozenCount == 0) {
      _clearCache();
    }
    setState(() {});
  }

  void _copy(String code) => widget.onCopy?.call(code);

  void _tapLink(String url) => widget.onLinkTap?.call(url);

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    if (_themeData != themeData) {
      _themeData = themeData;
      _clearCache();
    }
    final theme = StreamingMarkdownTheme.resolve(context, override: widget.theme);
    final frozen = widget.controller.frozenBlocks;
    final active = widget.controller.activeBlocks;
    final total = frozen.length + active.length;
    MarkdownBlock blockAt(int i) => i < frozen.length ? frozen[i] : active[i - frozen.length];

    Widget blockWidget(int i) {
      final block = blockAt(i);
      if (i >= frozen.length) {
        return _topLevel(block, i, theme);
      }
      final cached = _blockCache[i];
      if (cached != null && identical(cached.first, block)) {
        return cached.widget;
      }
      final built = _topLevel(block, i, theme);
      _blockCache[i] = (first: block, last: block, widget: built);
      return built;
    }

    Widget group(int index) {
      final start = index * _groupSize;
      final end = min(start + _groupSize, total);
      final full = end - start == _groupSize && end <= frozen.length;
      if (full) {
        final cached = _groupCache[index];
        if (cached != null &&
            identical(cached.first, frozen[start]) &&
            identical(cached.last, frozen[end - 1])) {
          return cached.widget;
        }
      }
      final built = RepaintBoundary(
        key: ValueKey<int>(index),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[for (var i = start; i < end; i++) blockWidget(i)],
        ),
      );
      if (full) {
        _groupCache[index] = (first: frozen[start], last: frozen[end - 1], widget: built);
        for (var i = start; i < end; i++) {
          _blockCache.remove(i);
        }
      }
      return built;
    }

    final cursor = widget.streamingCursor;
    Widget content = Column(
      key: ObjectKey(widget.controller),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var g = 0; g * _groupSize < total; g++) group(g),
        if (widget.controller.isStreaming && cursor != null)
          Padding(
            padding: EdgeInsets.only(top: total > 0 ? 4 : 0),
            child: Align(alignment: AlignmentDirectional.centerStart, child: cursor),
          ),
      ],
    );
    if (SelectionContainer.maybeOf(context) != null) {
      content = SelectionContainer(delegate: _selection, child: content);
    }
    return Padding(padding: widget.padding, child: content);
  }

  Widget _topLevel(MarkdownBlock block, int index, StreamingMarkdownTheme theme) {
    return Padding(
      key: ValueKey<int>(block.id),
      padding: EdgeInsets.only(top: index == 0 ? 0 : theme.blockSpacing),
      child: _buildBlock(block, theme),
    );
  }

  Widget _buildBlock(MarkdownBlock block, StreamingMarkdownTheme theme) {
    return switch (block) {
      HeadingBlock() => Semantics(
          header: true,
          child: _text(block.spans, theme.headingStyleFor(block.level), theme),
        ),
      ParagraphBlock() => _text(block.spans, theme.paragraphStyle, theme),
      CodeBlock() => _buildCodeBlock(block, theme),
      ListBlock() => _buildList(block, theme),
      BlockquoteBlock() => _buildQuote(block, theme),
      TableBlock() => _buildTable(block, theme),
      DividerBlock() => Divider(
          color: theme.dividerColor,
          thickness: theme.dividerThickness,
          height: theme.dividerThickness + 8,
        ),
    };
  }

  Widget _text(
    List<InlineSpanToken> tokens,
    TextStyle style,
    StreamingMarkdownTheme theme, [
    TextAlign textAlign = TextAlign.start,
  ]) {
    return _InlineRichText(
      tokens: tokens,
      baseStyle: style,
      theme: theme,
      selectable: widget.selectable,
      textAlign: textAlign,
      onLinkTap: widget.onLinkTap == null ? null : _tapLink,
      imageBuilder: widget.imageBuilder,
    );
  }

  Widget _buildCodeBlock(CodeBlock block, StreamingMarkdownTheme theme) {
    Widget builtIn() => MarkdownCodeBlockWidget(
          block: block,
          theme: theme,
          onCopy: _copy,
          selectable: widget.selectable,
        );
    final custom = widget.registry?.builderFor(block.language) ?? widget.codeBlockBuilder;
    if (custom == null) {
      return builtIn();
    }
    return _guarded((context) => custom(context, block, theme), builtIn);
  }

  Widget _buildList(ListBlock block, StreamingMarkdownTheme theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 0; i < block.items.length; i++)
          Padding(
            padding: EdgeInsetsDirectional.only(
              start: block.items[i].indent * theme.listIndent,
              top: i == 0 ? 0 : theme.listItemSpacing,
            ),
            child: _buildItem(block.items[i], theme),
          ),
      ],
    );
  }

  Widget _buildItem(ListItem item, StreamingMarkdownTheme theme) {
    final body = <Widget>[
      if (item.spans.isNotEmpty) _text(item.spans, theme.paragraphStyle, theme),
      for (final child in item.children) _buildBlock(child, theme),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _ListMarker(number: item.number, checked: item.checked, theme: theme),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (var i = 0; i < body.length; i++)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : theme.listItemSpacing),
                  child: body[i],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildQuote(BlockquoteBlock block, StreamingMarkdownTheme theme) {
    final inner = theme.copyWith(paragraphStyle: theme.blockquoteTextStyle);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.blockquoteBackgroundColor,
        border: BorderDirectional(
          start: BorderSide(color: theme.blockquoteBorderColor, width: 3),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var i = 0; i < block.children.length; i++)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : theme.blockSpacing * 0.75),
                child: _buildBlock(block.children[i], inner),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTable(TableBlock block, StreamingMarkdownTheme theme) {
    TableRow row(
      List<List<InlineSpanToken>> cells,
      TextStyle style, [
      BoxDecoration? decoration,
    ]) {
      return TableRow(
        decoration: decoration,
        children: <Widget>[
          for (var c = 0; c < block.headers.length; c++)
            Padding(
              padding: theme.tableCellPadding,
              child: _text(
                cells[c],
                style,
                theme,
                switch (block.alignments[c]) {
                  TableAlignment.left => TextAlign.start,
                  TableAlignment.center => TextAlign.center,
                  TableAlignment.right => TextAlign.right,
                },
              ),
            ),
        ],
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        border: TableBorder.all(color: theme.tableBorderColor),
        defaultColumnWidth: const IntrinsicColumnWidth(),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: <TableRow>[
          row(
            block.headers,
            theme.tableHeaderStyle,
            BoxDecoration(color: theme.tableHeaderBackgroundColor),
          ),
          for (final cells in block.rows) row(cells, theme.tableCellStyle),
        ],
      ),
    );
  }
}

/// Runs your builder in its own context. If it throws, the error is reported and [fallback] is
/// shown, so one block cannot take the message down.
Widget _guarded(WidgetBuilder builder, Widget Function() fallback) {
  return Builder(
    builder: (context) {
      try {
        return builder(context);
      } catch (error, stack) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'stream_markdown',
            context: ErrorDescription('while running a Markdown builder'),
          ),
        );
        return fallback();
      }
    },
  );
}

/// Joins selected text with line breaks between lines. Flutter joins it with nothing.
class _LineBreakSelectionDelegate extends MultiSelectableSelectionContainerDelegate {
  SelectionEdgeUpdateEvent? _start;
  SelectionEdgeUpdateEvent? _end;

  /// A child that a selection passes over gets only one edge, so it is given the other one too.
  @override
  SelectionResult dispatchSelectionEventToChild(Selectable selectable, SelectionEvent event) {
    if (event is SelectionEdgeUpdateEvent) {
      final isStart = event.type == SelectionEventType.startEdgeUpdate;
      isStart ? _start = event : _end = event;
      final other = isStart ? _end : _start;
      if (other != null) {
        super.dispatchSelectionEventToChild(selectable, other);
      }
    }
    return super.dispatchSelectionEventToChild(selectable, event);
  }

  @override
  SelectionResult handleClearSelection(ClearSelectionEvent event) {
    _start = _end = null;
    return super.handleClearSelection(event);
  }

  @override
  void ensureChildUpdated(Selectable selectable) {
    for (final event in <SelectionEdgeUpdateEvent?>[_start, _end]) {
      if (event != null) {
        super.dispatchSelectionEventToChild(selectable, event);
      }
    }
  }

  @override
  SelectedContent? getSelectedContent() {
    final text = StringBuffer();
    Rect? previous;
    for (final selectable in selectables) {
      final content = selectable.getSelectedContent();
      if (content == null) {
        continue;
      }
      final rect = MatrixUtils.transformRect(
        selectable.getTransformTo(null),
        Offset.zero & selectable.size,
      );
      if (previous != null) {
        text.write(rect.top > previous.center.dy ? '\n' : ' ');
      }
      previous = rect;
      text.write(content.plainText);
    }
    return previous == null ? null : SelectedContent(plainText: text.toString());
  }
}

class _ListMarker extends StatelessWidget {
  const _ListMarker({required this.number, required this.checked, required this.theme});

  final int? number;
  final bool? checked;
  final StreamingMarkdownTheme theme;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final done = checked;
    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: scaler.scale(number == null ? 20 : 26)),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: 4),
        child: done != null
            ? Semantics(
                checked: done,
                child: Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Icon(
                    done ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                    size: scaler.scale(16),
                    color: done ? theme.blockquoteBorderColor : theme.paragraphStyle.color,
                  ),
                ),
              )
            : Text(
                number == null ? '•' : '$number.',
                softWrap: false,
                style: theme.paragraphStyle.copyWith(fontWeight: FontWeight.w600),
              ),
      ),
    );
  }
}

class _InlineRichText extends StatefulWidget {
  const _InlineRichText({
    required this.tokens,
    required this.baseStyle,
    required this.theme,
    required this.selectable,
    required this.textAlign,
    required this.onLinkTap,
    required this.imageBuilder,
  });

  final List<InlineSpanToken> tokens;
  final TextStyle baseStyle;
  final StreamingMarkdownTheme theme;
  final bool selectable;
  final TextAlign textAlign;
  final ValueChanged<String>? onLinkTap;
  final MarkdownImageBuilder? imageBuilder;

  @override
  State<_InlineRichText> createState() => _InlineRichTextState();
}

class _InlineRichTextState extends State<_InlineRichText> {
  /// One per link, in order. They are kept across builds, so that a tap that began before a chunk
  /// arrived still counts.
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];
  int _links = 0;

  @override
  void dispose() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    super.dispose();
  }

  TapGestureRecognizer? _recognizer(String url) {
    final onLinkTap = widget.onLinkTap;
    if (onLinkTap == null) {
      return null;
    }
    if (_links == _recognizers.length) {
      _recognizers.add(TapGestureRecognizer());
    }
    return _recognizers[_links++]..onTap = () => onLinkTap(url);
  }

  @override
  Widget build(BuildContext context) {
    _links = 0;
    final span = TextSpan(style: widget.baseStyle, children: _spans(widget.tokens, null));
    while (_recognizers.length > _links) {
      _recognizers.removeLast().dispose();
    }
    return widget.selectable
        ? SelectableText.rich(span, textAlign: widget.textAlign)
        : Text.rich(span, textAlign: widget.textAlign);
  }

  List<InlineSpan> _spans(List<InlineSpanToken> tokens, TapGestureRecognizer? link) {
    final theme = widget.theme;
    TextSpan styled(TextStyle style, List<InlineSpanToken> children) =>
        TextSpan(style: style, children: _spans(children, link));
    return <InlineSpan>[
      for (final token in tokens)
        switch (token) {
          PlainTextToken() => TextSpan(text: token.text, recognizer: link),
          BoldToken() => styled(const TextStyle(fontWeight: FontWeight.w700), token.children),
          ItalicToken() => styled(const TextStyle(fontStyle: FontStyle.italic), token.children),
          StrikethroughToken() =>
            styled(const TextStyle(decoration: TextDecoration.lineThrough), token.children),
          InlineCodeToken() => TextSpan(
              text: token.text,
              style: theme.inlineCodeStyle.copyWith(
                backgroundColor: theme.inlineCodeBackgroundColor,
              ),
              recognizer: link,
            ),
          ImageToken() => _image(token, link),
          LinkToken() => TextSpan(
              style: TextStyle(
                color: theme.linkStyle.color,
                decoration: theme.linkStyle.decoration,
                decorationColor: theme.linkStyle.decorationColor,
              ),
              children: _spans(token.children, _recognizer(token.url)),
            ),
        },
    ];
  }

  InlineSpan _image(ImageToken token, TapGestureRecognizer? link) {
    final builder = widget.imageBuilder;
    if (builder == null) {
      return TextSpan(text: token.alt, recognizer: link);
    }
    Widget image = _guarded(
      (context) => builder(context, token.url, token.alt),
      () => Text(token.alt),
    );
    final onTap = link?.onTap;
    if (onTap != null) {
      image = Semantics(link: true, child: GestureDetector(onTap: onTap, child: image));
    }
    return WidgetSpan(alignment: PlaceholderAlignment.middle, child: image);
  }
}
