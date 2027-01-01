<h1 align="center">stream_markdown</h1>

<p align="center">
  <b>Markdown that stays readable while your LLM is still writing it.</b><br>
  A Flutter widget that freezes finished blocks and only works on the end of the text.
</p>

<p align="center">
  <a href="https://pub.dev/packages/stream_markdown"><img src="https://img.shields.io/pub/v/stream_markdown?label=pub&color=DB2777" alt="pub version"></a>
  <a href="https://pub.dev/packages/stream_markdown/score"><img src="https://img.shields.io/pub/points/stream_markdown" alt="pub points"></a>
  <a href="https://pub.dev/packages/stream_markdown/score"><img src="https://img.shields.io/pub/likes/stream_markdown" alt="pub likes"></a>
  <a href="https://github.com/alisinaee/stream_markdown/actions/workflows/ci.yml"><img src="https://github.com/alisinaee/stream_markdown/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/platforms-android%20%7C%20ios%20%7C%20web%20%7C%20macos%20%7C%20windows%20%7C%20linux-blue" alt="platforms">
  <a href="https://github.com/alisinaee/stream_markdown/blob/main/LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license"></a>
  <a href="https://alisinaee.github.io/packages/"><img src="https://img.shields.io/badge/more%20packages-Ali%20Sinaee-DB2777?logo=dart&logoColor=white" alt="More Flutter & Dart packages by Ali Sinaee"></a>
</p>

<p align="center">
  <b><a href="https://github.com/alisinaee/stream_markdown/blob/main/example/lib/main.dart">Example app</a></b>
  &nbsp;&middot;&nbsp;
  <b><a href="https://alisinaee.github.io/packages/">More Flutter packages</a></b>
</p>

## Why

An answer from an LLM arrives a few characters at a time.

| While it arrives | Parsing the whole text each time | With this package |
| --- | --- | --- |
| Work per chunk | Grows with the message | Stays on the last block |
| `**bol` | Raw asterisks, then a jump | Bold at once |
| Finished blocks | Built again | Built once |

## Contents

- [Quick start](#quick-start)
- [Recipes](#recipes)
- [What it reads](#what-it-reads)
- [Speed](#speed)
- [Troubleshooting](#troubleshooting)
- [What is tested](#what-is-tested)

## Quick start

```bash
flutter pub add stream_markdown
```

```dart
final controller = StreamingMarkdownController();

// In your widget tree. The view does not scroll by itself.
SingleChildScrollView(child: StreamingMarkdownView(controller: controller));

// As text arrives, then once at the end.
controller.append(chunk);
controller.complete();
```

Dispose the controller with your widget.

## Recipes

### Connect a stream from an LLM API

```dart
final subscription = tokens.listen(
  controller.append,
  onDone: controller.complete,
  onError: (Object error) => controller.complete(),
);
```

`tokens` is a `Stream<String>` from your API client. Cancel the subscription in `dispose`.

### Show a tool call as a card

```dart
final registry = MarkdownBlockRegistry(
  builders: {
    'tool': (context, block, theme) {
      if (!block.isComplete) return const LinearProgressIndicator();
      return Card(child: ListTile(title: Text(block.code)));
    },
  },
);

StreamingMarkdownView(controller: controller, registry: registry);
```

The builder gets the text between ```` ```tool ```` and the closing fence. Parse JSON only when
`isComplete` is true, and handle bad JSON: a stream can stop early. A builder that throws is
reported, and the block is shown as code.

### Use your own code block

```dart
StreamingMarkdownView(
  controller: controller,
  codeBlockBuilder: (context, block, theme) => Text(block.code, style: theme.codeBlockStyle),
);
```

### Change the theme

```dart
ThemeData(
  extensions: [
    StreamingMarkdownTheme.fromTheme(ThemeData()).copyWith(blockSpacing: 16),
  ],
);
```

### Keep the chat at the end

```dart
ListView(reverse: true, children: [StreamingMarkdownView(controller: controller)]);
```

A reversed list stays at the bottom while the text grows.

### Copy and links

```dart
SelectionArea(
  child: StreamingMarkdownView(
    controller: controller,
    onCopy: (code) => debugPrint('copied'),
    onLinkTap: (url) => openIfSafe(url), // Your function.
  ),
);
```

The package opens no link by itself. `onLinkTap` gets every address as written, including
`javascript:` and `data:`, so check it before you open it. Images are not loaded unless you pass
`imageBuilder`; without it the alternative text is shown.

## What it reads

Headings, paragraphs, bulleted, numbered and task lists, quotes, pipe tables, fenced code,
dividers, emphasis, `~~strikethrough~~`, code spans, links, images, `<autolinks>`, bare web
addresses and common HTML entities.

It is not a full CommonMark parser:

- No HTML, reference links, footnotes or indented code blocks. They show as text.
- Every line break is kept, as chat apps do.
- Only common named entities are decoded. Numbered ones all work.

## Speed

A chunk is parsed together with the last block only. Median time for one append and one frame in a
debug-mode widget test on an Apple M5 Pro (`flutter test tool/benchmark.dart`):

| Message | Parse | Parse and frame | With a screen reader |
| --- | --- | --- | --- |
| 20 KB | 0.05 ms | about 1 ms | 6 to 8 ms |
| 200 KB | 0.07 ms | about 3 ms | 70 to 95 ms |

- With a screen reader on, Flutter updates semantics for the whole message, so time grows with it.
- One very large block does not freeze until it ends. A 200 KB code block takes 1.4 to 2.2 ms to
  parse per chunk, before layout.

## Troubleshooting

| Problem | Reason |
| --- | --- |
| A new builder in the registry is not used | Register all builders first, or pass a new registry |
| The text does not scroll | Put the view in a scroll view |
| A link does nothing | `onLinkTap` is not set |
| The last characters appear late | A half written marker is hidden until the next chunk |

## What is tested

- Chunking: 16 documents cut at every place, one code unit at a time and 300 random ways, and 3000
  random documents. The blocks always equal those from parsing at once.
- Widgets: frozen blocks are not rebuilt, selection across blocks, right to left, large text, link
  semantics, controller changes and disposal.

Not tested yet: real devices and screen readers.

## Contributing and license

Issues and pull requests are welcome. MIT license.
