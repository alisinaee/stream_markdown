## 0.1.0

First release.

- `StreamingMarkdownView` and `StreamingMarkdownController` show Markdown while it arrives in chunks.
- Finished blocks are frozen and not built again. The result does not depend on how the text is cut.
- Headings, paragraphs, lists and task lists, quotes, tables, fenced code and dividers.
- Emphasis, strikethrough, code spans, links, images, autolinks and common HTML entities.
- Half written markers are not shown as raw symbols.
- Code blocks with a copy button, your own widgets for fenced blocks, and `onLinkTap`.
- `StreamingMarkdownTheme` as a `ThemeExtension`.
