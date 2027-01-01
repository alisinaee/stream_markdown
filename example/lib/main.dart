// package:flutter/material.dart is deprecated in Flutter >=3.47, but
// Flutter >=3.24 compatibility requires keeping it.
// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:stream_markdown/stream_markdown.dart';

void main() {
  runApp(const StreamMarkdownExampleApp());
}

/// Minimal demo showcasing chunked streaming, tables, copyable code blocks,
/// and custom GenUI tool cards via [MarkdownBlockRegistry].
class StreamMarkdownExampleApp extends StatelessWidget {
  /// Creates the example application.
  const StreamMarkdownExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'stream_markdown Demo',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.indigo,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const StreamDemoPage(),
    );
  }
}

/// Interactive page that replays a sample Markdown response in small chunks.
class StreamDemoPage extends StatefulWidget {
  /// Creates the streaming demo page.
  const StreamDemoPage({super.key});

  @override
  State<StreamDemoPage> createState() => _StreamDemoPageState();
}

class _StreamDemoPageState extends State<StreamDemoPage> {
  static const String _sampleMarkdown = '''
# Deployment Summary

Everything is ready with **incremental block freezing**, *tolerant* inline spans, and `zero` runtime dependencies.

| Service | Status | Latency |
| :--- | :---: | ---: |
| API Gateway | Healthy | 18 ms |
| Worker Pool | Healthy | 42 ms |
| Cache Layer | Healthy | 3 ms |

```dart
void main() {
  final controller = StreamingMarkdownController();
  controller.append('# Hello, **stream_markdown**!');
  controller.complete();
}
```

```tool
{"name":"deploy_release","environment":"production","status":"succeeded"}
```

> Completed blocks stay frozen while only the active trailing block re-parses.

Learn more at [pub.dev](https://pub.dev).
''';

  final StreamingMarkdownController _controller = StreamingMarkdownController();
  late final MarkdownBlockRegistry _registry = MarkdownBlockRegistry(
    builders: <String, MarkdownCustomBlockBuilder>{
      'tool': (context, block, theme) => _ToolCallCard(block: block),
    },
  );
  Timer? _streamTimer;
  int _cursor = 0;

  @override
  void initState() {
    super.initState();
    _startStream();
  }

  @override
  void dispose() {
    _streamTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _startStream() {
    _streamTimer?.cancel();
    _controller.clear();
    _cursor = 0;
    _streamTimer = Timer.periodic(const Duration(milliseconds: 28), (timer) {
      if (_cursor >= _sampleMarkdown.length) {
        timer.cancel();
        _controller.complete();
        return;
      }
      final nextEnd = (_cursor + 9).clamp(0, _sampleMarkdown.length);
      _controller.append(_sampleMarkdown.substring(_cursor, nextEnd));
      _cursor = nextEnd;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('stream_markdown'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Replay stream',
            onPressed: _startStream,
            icon: const Icon(Icons.replay_rounded),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: StreamingMarkdownView(
          controller: _controller,
          registry: _registry,
          onCopy: (code) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Copied ${code.length} characters')),
            );
          },
          onLinkTap: (url) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Link tapped: $url')),
            );
          },
          streamingCursor: const SizedBox(
            width: 8,
            height: 16,
            child: DecoratedBox(
              decoration: BoxDecoration(color: Colors.indigo),
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolCallCard extends StatelessWidget {
  const _ToolCallCard({required this.block});

  final CodeBlock block;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    String title = 'Tool Call';
    String subtitle = block.code.trim();

    if (block.isComplete) {
      try {
        final decoded = jsonDecode(block.code);
        if (decoded is Map<String, dynamic>) {
          title = decoded['name']?.toString() ?? title;
          subtitle =
              'env: ${decoded['environment'] ?? '-'} • status: ${decoded['status'] ?? '-'}';
        }
      } on FormatException {
        // Keep raw payload text while streaming or for non-JSON payloads.
      }
    }

    return Card(
      color: scheme.secondaryContainer,
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: Icon(
          block.isComplete ? Icons.check_circle_rounded : Icons.sync_rounded,
          color: scheme.onSecondaryContainer,
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: scheme.onSecondaryContainer,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(color: scheme.onSecondaryContainer),
        ),
      ),
    );
  }
}
