# stream_markdown

An incremental streaming Markdown renderer for Flutter with zero third-party runtime dependencies.

Designed for LLM token streams and generative UI (GenUI) surfaces, `stream_markdown` freezes completed blocks as they finish and only re-parses the active trailing buffer on each appended chunk. Unclosed code fences, incomplete tables, and partial inline formatting delimiters render gracefully without flickering or throwing.

## Features

- **Incremental block freezing**: Completed blocks are assigned stable IDs and frozen permanently; only the active tail is re-parsed and rebuilt.
- **Tolerant inline parsing**: Handles plain text, **bold**, *italic*, ~~strikethrough~~, `` `inline code` ``, and `[links](https://...)` safely even when delimiters are still unclosed mid-stream.
- **Full block hierarchy**: Sealed `MarkdownBlock` types for headings, paragraphs, fenced code blocks, lists (ordered, unordered, task), blockquotes, tables, and dividers.
- **Built-in copyable code blocks**: Displays a language badge, streaming indicator, horizontal scrolling, and a Copy button wired to `Clipboard.setData` plus an optional `onCopy` callback.
- **GenUI custom blocks**: Register interactive Flutter widget builders keyed by fenced code block language/tag (for example ```` ```tool ```` or ```` ```card ````) via `MarkdownBlockRegistry`.
- **Themeable**: Configure typography, colors, spacing, and borders through `StreamingMarkdownTheme` (a Material `ThemeExtension`).
- **Pure Flutter SDK**: No external runtime dependencies; works across Android, iOS, Linux, macOS, Web, and Windows.

## Installation

Add `stream_markdown` to your `pubspec.yaml`:

```yaml
dependencies:
  stream_markdown: ^0.1.0
```

## Quick start

```dart
import 'package:flutter/material.dart';
import 'package:stream_markdown/stream_markdown.dart';

class ChatMessage extends StatefulWidget {
  const ChatMessage({super.key});

  @override
  State<ChatMessage> createState() => _ChatMessageState();
}

class _ChatMessageState extends State<ChatMessage> {
  final _controller = StreamingMarkdownController();
  late final _registry = MarkdownBlockRegistry(
    builders: {
      'tool': (context, block, theme) => Card(
        child: ListTile(
          leading: const Icon(Icons.build_rounded),
          title: const Text('Tool Call'),
          subtitle: Text(block.code),
        ),
      ),
    },
  );

  @override
  void initState() {
    super.initState();
    _controller.append('# Hello\n\nStreaming **bold** and ');
    _controller.append('```dart\nvoid main() => print("hi");\n```\n');
    _controller.complete();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamingMarkdownView(
      controller: _controller,
      registry: _registry,
      onCopy: (code) => debugPrint('Copied ${code.length} chars'),
      onLinkTap: (url) => debugPrint('Tapped $url'),
    );
  }
}
```

## How incremental freezing works

When you call `controller.append(chunk)`:

1. New text is normalized (CRLF → LF, handling split `\r`/`\n` across chunks) and appended to the active tail buffer.
2. Only the active tail buffer is parsed into blocks.
3. Completed leading blocks (terminated headings, dividers, blank-line-separated paragraphs, closed code fences, blockquotes, lists, and tables followed by a new block) are promoted to `frozenBlocks` and never re-parsed.
4. `StreamingMarkdownView` caches frozen block widgets by `block.id`, rebuilding only the active trailing block(s).
5. Calling `controller.complete()` finalizes all remaining active blocks.

## Example

See [example/lib/main.dart](example/lib/main.dart) for a runnable demo simulating chunked LLM streaming with headings, a table, a copyable Dart snippet, and a custom ```` ```tool ```` GenUI card.

## License

MIT License. Copyright (c) 2026 Ali Sinaee.
