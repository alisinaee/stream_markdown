# Changelog

## 0.1.0

- Initial release of `stream_markdown`.
- Added `MarkdownBlock` sealed hierarchy (`HeadingBlock`, `ParagraphBlock`, `CodeBlock`, `ListBlock`, `BlockquoteBlock`, `TableBlock`, `DividerBlock`).
- Added tolerant `InlineSpanToken` parser supporting plain text, bold, italic, strikethrough, inline code, and links without throwing on unclosed streaming delimiters.
- Added `IncrementalMarkdownParser` that freezes completed blocks and only re-parses the active trailing buffer, including half-closed fenced code blocks and incomplete tables.
- Added `StreamingMarkdownController` (`ChangeNotifier`) with `append`, `setText`, `complete`, and `clear`.
- Added `MarkdownBlockRegistry` for custom interactive GenUI / tool-call block builders keyed by fenced block tag.
- Added `StreamingMarkdownTheme` (`ThemeExtension`) and `StreamingMarkdownView` with frozen widget caching and a built-in copyable code block widget.
