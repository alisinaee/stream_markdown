import 'package:flutter_test/flutter_test.dart';
import 'package:stream_markdown/stream_markdown.dart';

void main() {
  group('IncrementalMarkdownParser', () {
    test('freezes completed blocks and keeps exact instance identity', () {
      final parser = IncrementalMarkdownParser();

      parser.append('# Title\n');
      expect(parser.frozenCount, 1);
      final heading = parser.frozenBlocks.first;
      expect(heading, isA<HeadingBlock>());
      expect((heading as HeadingBlock).level, 1);
      expect(heading.isComplete, isTrue);

      parser.append('\nFirst paragraph line.\n\nSecond paragraph');
      expect(parser.frozenCount, 2);
      expect(identical(parser.frozenBlocks[0], heading), isTrue);
      final firstPara = parser.frozenBlocks[1];
      expect(firstPara, isA<ParagraphBlock>());
      expect(firstPara.id, 1);
      expect(parser.activeBlocks, hasLength(1));
      expect(parser.activeBlocks.first.isComplete, isFalse);

      parser.append(' continues here.');
      expect(parser.frozenCount, 2);
      expect(identical(parser.frozenBlocks[0], heading), isTrue);
      expect(identical(parser.frozenBlocks[1], firstPara), isTrue);

      parser.complete();
      expect(parser.frozenCount, 3);
      expect(parser.activeBlocks, isEmpty);
      expect(parser.isCompleted, isTrue);
      expect(identical(parser.frozenBlocks[0], heading), isTrue);
      expect(identical(parser.frozenBlocks[1], firstPara), isTrue);
      expect(parser.frozenBlocks[2].isComplete, isTrue);
    });

    test('renders half-closed fenced code block before closing fence', () {
      final parser = IncrementalMarkdownParser();
      parser.append('```dart\nfinal x = 1;\n');

      expect(parser.frozenCount, 0);
      expect(parser.blocks, hasLength(1));
      final partial = parser.blocks.first as CodeBlock;
      expect(partial.language, 'dart');
      expect(partial.code, 'final x = 1;');
      expect(partial.isComplete, isFalse);

      // Closing fence without trailing newline remains active in case more
      // characters turn it into non-closing text.
      parser.append('```');
      final stillActive = parser.activeBlocks.first as CodeBlock;
      expect(stillActive.code, 'final x = 1;');
      expect(stillActive.isComplete, isFalse);

      // Trailing newline confirms and freezes the code block.
      parser.append('\n');
      expect(parser.frozenCount, 1);
      final frozen = parser.frozenBlocks.first as CodeBlock;
      expect(frozen.language, 'dart');
      expect(frozen.code, 'final x = 1;');
      expect(frozen.isComplete, isTrue);
    });

    test('supports tilde fenced code blocks and info strings', () {
      final parser = IncrementalMarkdownParser();
      parser.setText('~~~json title="payload"\n{"ok":true}\n~~~\n');
      expect(parser.frozenCount, 1);
      final block = parser.frozenBlocks.first as CodeBlock;
      expect(block.language, 'json');
      expect(block.infoString, 'json title="payload"');
      expect(block.fence, '~~~');
      expect(block.code, '{"ok":true}');
    });

    test('normalizes CRLF split across chunk boundaries', () {
      final parser = IncrementalMarkdownParser();
      parser.append('# Heading\r');
      parser.append('\nBody\r\nLine 2');
      parser.complete();

      expect(parser.rawText, '# Heading\nBody\nLine 2');
      expect(parser.blocks, hasLength(2));
      expect(parser.blocks[0], isA<HeadingBlock>());
      expect(parser.blocks[1], isA<ParagraphBlock>());
    });

    test('handles incomplete tables and normalizes short rows', () {
      final parser = IncrementalMarkdownParser();
      parser.append('| A | B |\n| :--');
      expect(parser.blocks, hasLength(1));
      final partialTable = parser.blocks.first as TableBlock;
      expect(partialTable.headers, hasLength(2));
      expect(partialTable.isComplete, isFalse);

      parser.append('- | ---: |\n| 1 |\n| 2 | 3 | 4 |\n\nDone');
      expect(parser.frozenCount, 1);
      final table = parser.frozenBlocks.first as TableBlock;
      expect(table.isComplete, isTrue);
      expect(
        table.alignments,
        const <TableAlignment>[TableAlignment.left, TableAlignment.right],
      );
      expect(table.rows, hasLength(2));
      expect(table.rows[0], hasLength(2));
      expect(table.rows[0][1], isEmpty);
      expect(table.rows[1], hasLength(2));
    });

    test('parses all block types under char-by-char streaming', () {
      const document = '''
# H1

Intro with **bold** and [link](https://pub.dev).

---

> Quoted line 1
> Quoted line 2

- First item
- [x] Done task
- [ ] Open task

1. Step one
2. Step two

| Name | Score |
| :--- | ---: |
| Alpha | 95 |

```tool
{"call":"ping"}
```
''';
      final parser = IncrementalMarkdownParser();
      for (var i = 0; i < document.length; i++) {
        final prevFrozen = parser.frozenCount;
        parser.append(document[i]);
        // Frozen count must be monotonically non-decreasing.
        expect(parser.frozenCount, greaterThanOrEqualTo(prevFrozen));
      }
      parser.complete();

      expect(parser.activeBlocks, isEmpty);
      final types = parser.frozenBlocks.map((b) => b.runtimeType).toList();
      expect(
        types,
        <Type>[
          HeadingBlock,
          ParagraphBlock,
          DividerBlock,
          BlockquoteBlock,
          ListBlock,
          ListBlock,
          TableBlock,
          CodeBlock,
        ],
      );

      final unordered = parser.frozenBlocks[4] as ListBlock;
      expect(unordered.ordered, isFalse);
      expect(unordered.items, hasLength(3));
      expect(unordered.items[1].checked, isTrue);
      expect(unordered.items[2].checked, isFalse);

      final ordered = parser.frozenBlocks[5] as ListBlock;
      expect(ordered.ordered, isTrue);
      expect(ordered.startIndex, 1);

      final quote = parser.frozenBlocks[3] as BlockquoteBlock;
      expect(quote.children, hasLength(1));
      expect(quote.children.first, isA<ParagraphBlock>());

      final tool = parser.frozenBlocks[7] as CodeBlock;
      expect(tool.language, 'tool');
      expect(tool.code, '{"call":"ping"}');
    });

    test('clear resets parser state completely', () {
      final parser = IncrementalMarkdownParser();
      parser.setText('# Title\n\nBody', isComplete: true);
      expect(parser.frozenCount, 2);

      parser.clear();
      expect(parser.frozenCount, 0);
      expect(parser.blocks, isEmpty);
      expect(parser.rawText, isEmpty);
      expect(parser.isCompleted, isFalse);
    });

    test('keeps loose lists inside a single ListBlock', () {
      final parser = IncrementalMarkdownParser();
      parser.append('- one\n\n- two\n\nParagraph\n');
      expect(parser.frozenCount, 1);
      final list = parser.frozenBlocks.first as ListBlock;
      expect(list.items, hasLength(2));
    });

    test('parses Setext headings cleanly', () {
      final parser = IncrementalMarkdownParser();
      parser.setText('Title\n=====\n\nSubtitle\n-----\n', isComplete: true);
      expect(parser.frozenCount, 2);
      expect((parser.frozenBlocks[0] as HeadingBlock).level, 1);
      expect((parser.frozenBlocks[1] as HeadingBlock).level, 2);
    });

    test('a setext underline and a late delimiter row are not lost by freezing early', () {
      final parser = IncrementalMarkdownParser()..append('Title\n');
      expect(parser.frozenCount, 0);
      parser.append('---\n');
      expect(parser.frozenBlocks.single, isA<HeadingBlock>());
      parser
        ..clear()
        ..append('a | b\n')
        ..append('--|--\n');
      expect(parser.blocks.single, isA<TableBlock>());
    });

    test('keeps a fenced block inside its list item', () {
      final parser = IncrementalMarkdownParser()
        ..setText('- run:\n\n  ```sh\n  ls\n\n  - x\n  ```\n\n- done\n', isComplete: true);
      final list = parser.blocks.single as ListBlock;
      expect(list.items, hasLength(2));
      expect((list.items.first.children.single as CodeBlock).code, 'ls\n\n- x');
    });

    test('numbers nested lists by level', () {
      final parser = IncrementalMarkdownParser()..setText('1. a\n   - b\n2. c\n', isComplete: true);
      final items = (parser.blocks.single as ListBlock).items;
      expect(items.map((i) => i.number), [1, null, 2]);
      expect(items.map((i) => i.indent), [0, 1, 0]);
    });

    test('follows lazy continuation lines', () {
      final parser = IncrementalMarkdownParser()..setText('> a\nb\n\n- c\nd\n', isComplete: true);
      expect((parser.blocks[0] as BlockquoteBlock).children.single.raw, 'a\nb');
      expect((parser.blocks[1] as ListBlock).items.single.spans.single.plainText, 'c\nd');
    });

    test('a year at the start of a line does not start a list', () {
      final parser = IncrementalMarkdownParser()..setText('born in\n1986. A', isComplete: true);
      expect(parser.blocks.single, isA<ParagraphBlock>());
    });

    test('does not show half a marker while streaming', () {
      for (final marker in ['-', '#', '1.', '``', '> ', '=']) {
        final parser = IncrementalMarkdownParser()..append('text\n$marker');
        expect((parser.blocks.single as ParagraphBlock).spans.single.plainText, 'text');
        parser.complete();
        expect(parser.rawText, 'text\n$marker');
      }
      final code = IncrementalMarkdownParser()..append('```\nx\n``');
      expect((code.blocks.single as CodeBlock).code, 'x');
      final table = IncrementalMarkdownParser()..append('| a | b |');
      expect(table.blocks.single, isA<TableBlock>());
    });
  });
}
