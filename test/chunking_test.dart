import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:stream_markdown/stream_markdown.dart';

/// The one rule: however a text is cut into chunks, the final blocks equal the ones from parsing
/// it in one piece.
const Map<String, String> documents = {
  'setext': 'Title\n=====\n\nTwo line\nsubtitle\n---\n\ntail\n---\n',
  'late table': 'intro\na | b\n--|--\n1 | 2\n3 | 4\nafter\n\n| h |\n|---|\n',
  'pipes without a table': '| not a table\n\na | b\nc | d\n',
  'loose list': '- one\n\n- two\n\n  still two\n\n- three\n\nend\n',
  'ordered nested': '1. a\n   - b\n   - c\n2. d\n\n3. e\n\n\ntext\n1986. A year\n',
  'lazy lines': '> quoted\nlazy\n> more\n\n- item\nlazy item\n\n> - q\nlazy q\n',
  'long closing fence': '```dart\nvar a = 1;\n``\n~~~\n`````\nafter\n~~~~\n~~~\n~~~~~\n',
  'fence in list': '- run:\n\n  ```sh\n  ls\n\n  - not an item\n  ```\n\n- done\n',
  'fence cut by dedent': '1. x\n\n   ```\n   code\nout\n',
  'unclosed fence': 'text\n```json\n{"a": 1,\n"b": 2',
  'emoji and crlf': '# Hi 👩‍👩‍👧 there\r\n\r\nrocket 🚀🚀\r\nline\r\n\r\n- 🇮🇷 flag\r\n',
  'lone cr': 'a\rb\r\rc\r',
  'inline': '**bold *and italic*** snake_case_name ``a ` b`` [x](https://a.b/(c)) '
      '<https://d.e> &amp; ![img](u.png)\\\nnext\n\n**open and `code',
  'rtl and quote': '## سلام دنیا\n\n> > nested\n> > - list\n\n***\n* * *\n___\n',
  'headings': '# one #\n## two\n####### seven\n#none\n\n    indented\n\n\n',
  'table then block': '| a | b |\n|:-:|--:|\n| 1 \\| x | 2 |\n> quote\n| c |\n| - |\n- l | m\n',
};

List<MarkdownBlock> whole(String text) {
  final parser = IncrementalMarkdownParser()..setText(text, isComplete: true);
  return parser.blocks;
}

List<String> cut(String text, Random random) {
  final chunks = <String>[];
  var i = 0;
  while (i < text.length) {
    // Code units, so surrogate pairs and CRLF are split too.
    final end = min(text.length, i + 1 + random.nextInt(random.nextBool() ? 3 : 30));
    chunks.add(text.substring(i, end));
    i = end;
  }
  return chunks;
}

void check(String name, String text, List<String> chunks) {
  final parser = IncrementalMarkdownParser();
  final seen = <MarkdownBlock>[];
  for (final chunk in chunks) {
    parser.append(chunk);
    final frozen = parser.frozenBlocks;
    for (var i = 0; i < seen.length; i++) {
      expect(identical(frozen[i], seen[i]), isTrue, reason: '$name: frozen block replaced');
    }
    seen.addAll(frozen.skip(seen.length).toList());
  }
  parser.complete();
  expect(parser.blocks, whole(text), reason: '$name: chunks $chunks');
}

void main() {
  for (final entry in documents.entries) {
    group(entry.key, () {
      final text = entry.value;
      test('one code unit at a time', () => check(entry.key, text, text.split('')));
      test('cut in two at every place', () {
        for (var i = 1; i < text.length; i++) {
          check(entry.key, text, [text.substring(0, i), text.substring(i)]);
        }
      });
      test('300 random cuts', () {
        final random = Random(entry.key.length * 7919 + text.length);
        for (var run = 0; run < 300; run++) {
          check(entry.key, text, cut(text, random));
        }
      });
    });
  }

  test('random documents made from block fragments', () {
    const parts = [
      '# h\n', 'text\n', 'more | text\n', '\n', '\n', '---\n', '===\n', '- a\n', '  b\n', '1. c\n',
      '> q\n', 'lazy\n', '```\n', '````\n', '  ```\n', '|-|-|\n', '| x | y |\n', '* * *\n',
      '\r\n', //
      '    four\n', '-\n', '**b', '`c', '[l](u', '🚀',
    ];
    final random = Random(42);
    for (var run = 0; run < 3000; run++) {
      final text = [
        for (var i = random.nextInt(12); i >= 0; i--) parts[random.nextInt(parts.length)]
      ].join();
      check('fragments $run', text, cut(text, random));
    }
  });
}
