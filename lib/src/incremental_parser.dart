import 'inline_parser.dart';
import 'models.dart';

const int _maxBlockDepth = 6;

/// Incremental Markdown parser that freezes completed blocks and only re-parses
/// the active trailing buffer as new text chunks arrive.
///
/// Half-closed fenced code blocks, incomplete tables, and unclosed inline
/// formatting delimiters are parsed gracefully without throwing.
class IncrementalMarkdownParser {
  /// Creates an empty incremental parser.
  IncrementalMarkdownParser();

  final List<MarkdownBlock> _frozenBlocks = <MarkdownBlock>[];
  final StringBuffer _rawBuffer = StringBuffer();
  List<MarkdownBlock> _activeBlocks = const <MarkdownBlock>[];
  String _activeBuffer = '';
  bool _pendingCR = false;
  bool _isCompleted = false;

  /// Completed blocks that will not be re-parsed on subsequent [append] calls.
  List<MarkdownBlock> get frozenBlocks =>
      List<MarkdownBlock>.unmodifiable(_frozenBlocks);

  /// Trailing in-progress blocks derived from the current [activeBuffer].
  List<MarkdownBlock> get activeBlocks =>
      List<MarkdownBlock>.unmodifiable(_activeBlocks);

  /// Combined view of [frozenBlocks] followed by [activeBlocks].
  List<MarkdownBlock> get blocks => List<MarkdownBlock>.unmodifiable(
        <MarkdownBlock>[..._frozenBlocks, ..._activeBlocks],
      );

  /// Number of blocks that have been permanently frozen.
  int get frozenCount => _frozenBlocks.length;

  /// Unfrozen trailing Markdown source that is re-parsed on each [append].
  String get activeBuffer => _activeBuffer;

  /// Whether [complete] has been called since the last [clear] or [setText].
  bool get isCompleted => _isCompleted;

  /// Full normalized raw Markdown text ingested so far.
  String get rawText => _rawBuffer.toString();

  /// Appends [chunk] to the active buffer and updates parsed blocks.
  ///
  /// Only the active trailing buffer is re-parsed; previously frozen blocks
  /// retain their exact object identity and [MarkdownBlock.id].
  void append(String chunk) {
    if (chunk.isEmpty) {
      return;
    }
    _isCompleted = false;
    final normalized = _normalizeChunk(chunk);
    if (normalized.isEmpty) {
      return;
    }
    _rawBuffer.write(normalized);
    _activeBuffer += normalized;
    _reparseActive(isFinal: false);
  }

  /// Replaces all current content with [text].
  ///
  /// If [isComplete] is `true`, all parsed blocks are immediately frozen.
  void setText(String text, {bool isComplete = false}) {
    clear();
    if (text.isNotEmpty) {
      append(text);
    }
    if (isComplete) {
      complete();
    }
  }

  /// Finalizes the stream and freezes all remaining active blocks.
  void complete() {
    if (_pendingCR) {
      _pendingCR = false;
      _rawBuffer.write('\n');
      _activeBuffer += '\n';
    }
    _reparseActive(isFinal: true);
    _isCompleted = true;
  }

  /// Resets the parser to an empty state, discarding all blocks and buffers.
  void clear() {
    _frozenBlocks.clear();
    _rawBuffer.clear();
    _activeBlocks = const <MarkdownBlock>[];
    _activeBuffer = '';
    _pendingCR = false;
    _isCompleted = false;
  }

  String _normalizeChunk(String chunk) {
    final buffer = StringBuffer();
    for (var i = 0; i < chunk.length; i++) {
      final char = chunk[i];
      if (_pendingCR) {
        _pendingCR = false;
        if (char == '\n') {
          buffer.write('\n');
          continue;
        }
        buffer.write('\n');
      }
      if (char == '\r') {
        if (i + 1 < chunk.length) {
          if (chunk[i + 1] == '\n') {
            buffer.write('\n');
            i++;
          } else {
            buffer.write('\n');
          }
        } else {
          _pendingCR = true;
        }
      } else {
        buffer.write(char);
      }
    }
    return buffer.toString();
  }

  void _reparseActive({required bool isFinal}) {
    if (_activeBuffer.isEmpty) {
      _activeBlocks = const <MarkdownBlock>[];
      return;
    }
    final result = _parseSegment(
      _activeBuffer,
      isFinal: isFinal,
      startId: _frozenBlocks.length,
      depth: 0,
    );
    if (result.frozen.isNotEmpty) {
      _frozenBlocks.addAll(result.frozen);
    }
    if (result.consumedChars > 0) {
      _activeBuffer = result.consumedChars >= _activeBuffer.length
          ? ''
          : _activeBuffer.substring(result.consumedChars);
    }
    _activeBlocks = result.active;
  }
}

final class _LineSlice {
  const _LineSlice({
    required this.text,
    required this.start,
    required this.end,
    required this.hasNewline,
  });

  final String text;
  final int start;
  final int end;
  final bool hasNewline;

  bool get isBlank => text.trim().isEmpty;
}

final class _SegmentParseResult {
  const _SegmentParseResult({
    required this.frozen,
    required this.active,
    required this.consumedChars,
  });

  final List<MarkdownBlock> frozen;
  final List<MarkdownBlock> active;
  final int consumedChars;
}

List<_LineSlice> _splitLines(String source) {
  final lines = <_LineSlice>[];
  var start = 0;
  final length = source.length;
  while (start < length) {
    final nl = source.indexOf('\n', start);
    if (nl == -1) {
      lines.add(
        _LineSlice(
          text: source.substring(start),
          start: start,
          end: length,
          hasNewline: false,
        ),
      );
      break;
    }
    lines.add(
      _LineSlice(
        text: source.substring(start, nl),
        start: start,
        end: nl + 1,
        hasNewline: true,
      ),
    );
    start = nl + 1;
  }
  return lines;
}

_SegmentParseResult _parseSegment(
  String source, {
  required bool isFinal,
  required int startId,
  required int depth,
}) {
  final lines = _splitLines(source);
  final frozen = <MarkdownBlock>[];
  final active = <MarkdownBlock>[];
  var consumedChars = 0;
  var nextId = startId;
  var i = 0;
  var canFreeze = true;

  void addBlock(MarkdownBlock block, {required bool freeze, required int end}) {
    if (freeze && canFreeze) {
      frozen.add(block);
      consumedChars = end;
    } else {
      canFreeze = false;
      active.add(block);
    }
    nextId++;
  }

  while (i < lines.length) {
    final line = lines[i];

    // Skip blank lines between blocks.
    if (line.isBlank) {
      if (canFreeze && (line.hasNewline || isFinal)) {
        consumedChars = line.end;
      }
      i++;
      continue;
    }

    // 1. Fenced code block (``` or ~~~).
    final fence = _matchOpeningFence(line.text);
    if (fence != null) {
      var closeIdx = -1;
      for (var j = i + 1; j < lines.length; j++) {
        if (_isClosingFence(lines[j].text, fence.char, fence.length)) {
          closeIdx = j;
          break;
        }
      }

      final hasConfirmedClose =
          closeIdx != -1 && (lines[closeIdx].hasNewline || isFinal);
      final blockComplete = hasConfirmedClose || isFinal;
      final contentEndIdx = closeIdx != -1 ? closeIdx : lines.length;
      final codeLines = <String>[
        for (var j = i + 1; j < contentEndIdx; j++) lines[j].text,
      ];
      final blockEnd = closeIdx != -1 ? lines[closeIdx].end : lines.last.end;
      final raw = source.substring(line.start, blockEnd);

      addBlock(
        CodeBlock(
          id: nextId,
          language: fence.language,
          infoString: fence.infoString,
          code: codeLines.join('\n'),
          fence: fence.marker,
          raw: raw,
          isComplete: blockComplete,
        ),
        freeze: hasConfirmedClose || isFinal,
        end: blockEnd,
      );
      i = closeIdx != -1 ? closeIdx + 1 : lines.length;
      continue;
    }

    // 2. ATX Heading (# ... ######).
    final heading = _matchAtxHeading(line.text);
    if (heading != null) {
      final complete = line.hasNewline || isFinal;
      addBlock(
        HeadingBlock(
          id: nextId,
          level: heading.level,
          spans: parseInlineSpans(heading.text),
          raw: source.substring(line.start, line.end),
          isComplete: complete,
        ),
        freeze: complete,
        end: line.end,
      );
      i++;
      continue;
    }

    // 3. Thematic break / Divider (---, ***, ___).
    if (_isDivider(line.text)) {
      final complete = line.hasNewline || isFinal;
      addBlock(
        DividerBlock(
          id: nextId,
          raw: source.substring(line.start, line.end),
          isComplete: complete,
        ),
        freeze: complete,
        end: line.end,
      );
      i++;
      continue;
    }

    // 4. Blockquote (> ...).
    if (_isBlockquoteLine(line.text)) {
      var j = i + 1;
      while (j < lines.length && _isBlockquoteLine(lines[j].text)) {
        j++;
      }
      final terminated = j < lines.length;
      final complete = terminated || isFinal;
      final stripped = <String>[
        for (var k = i; k < j; k++) _stripBlockquotePrefix(lines[k].text),
      ].join('\n');
      final children = depth < _maxBlockDepth
          ? _parseNestedBlocks(stripped, isFinal: complete, depth: depth + 1)
          : <MarkdownBlock>[
              ParagraphBlock(
                id: 0,
                spans: parseInlineSpans(stripped),
                raw: stripped,
                isComplete: complete,
              ),
            ];
      final blockEnd = lines[j - 1].end;
      addBlock(
        BlockquoteBlock(
          id: nextId,
          children: children,
          raw: source.substring(line.start, blockEnd),
          isComplete: complete,
        ),
        freeze: complete,
        end: blockEnd,
      );
      i = j;
      continue;
    }

    // 5. GFM Table (header + delimiter row + rows).
    if (i + 1 < lines.length && _containsPipe(line.text)) {
      final delimiterLine = lines[i + 1];
      final fullAlignments = _parseTableDelimiter(delimiterLine.text);
      final partialDelimiter = fullAlignments == null &&
          !isFinal &&
          i + 1 == lines.length - 1 &&
          !delimiterLine.hasNewline &&
          _isPartialTableDelimiter(delimiterLine.text);

      if (fullAlignments != null || partialDelimiter) {
        final headerCells = _splitTableRow(line.text);
        if (headerCells.isNotEmpty) {
          final colCount = headerCells.length;
          final alignments = List<TableAlignment>.generate(
            colCount,
            (index) => fullAlignments != null && index < fullAlignments.length
                ? fullAlignments[index]
                : TableAlignment.left,
          );
          final headers =
              headerCells.map(parseInlineSpans).toList(growable: false);

          final rows = <List<List<InlineSpanToken>>>[];
          var j = i + 2;
          while (j < lines.length &&
              !lines[j].isBlank &&
              _containsPipe(lines[j].text)) {
            final rawCells = _splitTableRow(lines[j].text);
            final normalizedRow = List<List<InlineSpanToken>>.generate(
              colCount,
              (col) => col < rawCells.length
                  ? parseInlineSpans(rawCells[col])
                  : const <InlineSpanToken>[],
            );
            rows.add(normalizedRow);
            j++;
          }

          final terminated = j < lines.length &&
              fullAlignments != null &&
              (lines[j].isBlank || !_containsPipe(lines[j].text));
          final complete = terminated || isFinal;
          final blockEnd = lines[j - 1].end;
          addBlock(
            TableBlock(
              id: nextId,
              headers: headers,
              alignments: alignments,
              rows: rows,
              raw: source.substring(line.start, blockEnd),
              isComplete: complete,
            ),
            freeze: complete,
            end: blockEnd,
          );
          i = j;
          continue;
        }
      }
    }

    // 6. List block (ordered, unordered, or task list).
    final firstItem = _matchListItem(line.text);
    if (firstItem != null) {
      final isOrdered = firstItem.ordered;
      final startIndex = firstItem.orderNumber;
      final rawItems = <_RawListItem>[firstItem];
      var lastItemLineIdx = i;
      var nextBlockIdx = -1;
      var j = i + 1;

      while (j < lines.length) {
        final next = lines[j];
        if (next.isBlank) {
          // Look ahead to keep loose lists in a single ListBlock.
          var peek = j + 1;
          while (peek < lines.length && lines[peek].isBlank) {
            peek++;
          }
          if (peek < lines.length) {
            final peekItem = _matchListItem(lines[peek].text);
            if (peekItem != null && peekItem.ordered == isOrdered) {
              j = peek;
              continue;
            }
            if (!isFinal &&
                peek == lines.length - 1 &&
                !lines[peek].hasNewline &&
                _isPotentialListItemPrefix(
                  lines[peek].text,
                  ordered: isOrdered,
                )) {
              break;
            }
            // Followed by a different block: list is terminated.
            nextBlockIdx = peek;
            break;
          }
          // Reaches EOF after blank line(s): leave open while streaming.
          break;
        }

        final nextItem = _matchListItem(next.text);
        if (nextItem != null && nextItem.ordered == isOrdered) {
          rawItems.add(nextItem);
          lastItemLineIdx = j;
          j++;
          continue;
        }

        // Indented continuation line belongs to the previous item.
        if (_leadingSpaces(next.text) >= 2 &&
            !_startsHardBlock(lines, j, isFinal: isFinal)) {
          rawItems.last.appendText(next.text.trim());
          lastItemLineIdx = j;
          j++;
          continue;
        }

        // Incomplete list marker at EOF mid-stream (e.g. `-` or `2.`).
        if (!isFinal &&
            j == lines.length - 1 &&
            !next.hasNewline &&
            _isPotentialListItemPrefix(next.text, ordered: isOrdered)) {
          break;
        }

        // Any other non-list line terminates the list.
        nextBlockIdx = j;
        break;
      }

      final hasFollowingNonBlank = nextBlockIdx != -1;
      final complete = hasFollowingNonBlank || isFinal;
      final blockEnd = lines[lastItemLineIdx].end;
      final items = rawItems
          .map(
            (item) => ListItem(
              spans: parseInlineSpans(item.text),
              checked: item.checked,
              indent: item.indent,
            ),
          )
          .toList(growable: false);

      addBlock(
        ListBlock(
          id: nextId,
          ordered: isOrdered,
          startIndex: startIndex,
          items: items,
          raw: source.substring(line.start, blockEnd),
          isComplete: complete,
        ),
        freeze: complete,
        end: blockEnd,
      );
      i = hasFollowingNonBlank ? nextBlockIdx : lines.length;
      continue;
    }

    // 7. Paragraph (and Setext headings).
    final paraLines = <String>[line.text];
    var j = i + 1;
    var setextLevel = 0;

    while (j < lines.length) {
      final next = lines[j];
      if (next.isBlank) {
        break;
      }
      if (paraLines.length == 1) {
        final level = _matchSetextUnderline(next.text);
        if (level != null && (next.hasNewline || isFinal)) {
          setextLevel = level;
          j++;
          break;
        }
      }
      if (_startsHardBlock(lines, j, isFinal: isFinal)) {
        break;
      }
      paraLines.add(next.text);
      j++;
    }

    if (setextLevel > 0) {
      final blockEnd = lines[j - 1].end;
      addBlock(
        HeadingBlock(
          id: nextId,
          level: setextLevel,
          spans: parseInlineSpans(paraLines.first.trim()),
          raw: source.substring(line.start, blockEnd),
        ),
        freeze: true,
        end: blockEnd,
      );
      i = j;
      continue;
    }

    final terminated = j < lines.length &&
        (lines[j].isBlank || _startsHardBlock(lines, j, isFinal: isFinal));
    final complete = terminated || isFinal;
    final blockEnd = lines[j - 1].end;
    final text = paraLines.map((l) => l.trim()).join('\n');

    addBlock(
      ParagraphBlock(
        id: nextId,
        spans: parseInlineSpans(text),
        raw: source.substring(line.start, blockEnd),
        isComplete: complete,
      ),
      freeze: complete,
      end: blockEnd,
    );
    i = j;
  }

  return _SegmentParseResult(
    frozen: frozen,
    active: active,
    consumedChars: consumedChars,
  );
}

List<MarkdownBlock> _parseNestedBlocks(
  String source, {
  required bool isFinal,
  required int depth,
}) {
  final result = _parseSegment(
    source,
    isFinal: isFinal,
    startId: 0,
    depth: depth,
  );
  return <MarkdownBlock>[...result.frozen, ...result.active];
}

final class _FenceMatch {
  const _FenceMatch({
    required this.char,
    required this.length,
    required this.marker,
    required this.infoString,
    required this.language,
  });

  final String char;
  final int length;
  final String marker;
  final String infoString;
  final String language;
}

_FenceMatch? _matchOpeningFence(String line) {
  final spaces = _leadingSpaces(line);
  if (spaces > 3 || spaces >= line.length) {
    return null;
  }
  final char = line[spaces];
  if (char != '`' && char != '~') {
    return null;
  }
  var count = 0;
  while (spaces + count < line.length && line[spaces + count] == char) {
    count++;
  }
  if (count < 3) {
    return null;
  }
  final infoString = line.substring(spaces + count).trim();
  if (char == '`' && infoString.contains('`')) {
    return null;
  }
  final language = infoString.isEmpty
      ? ''
      : infoString.split(RegExp(r'\s+')).first.toLowerCase();
  return _FenceMatch(
    char: char,
    length: count,
    marker: line.substring(spaces, spaces + count),
    infoString: infoString,
    language: language,
  );
}

bool _isClosingFence(String line, String fenceChar, int minLength) {
  final spaces = _leadingSpaces(line);
  if (spaces > 3 || spaces >= line.length) {
    return false;
  }
  if (line[spaces] != fenceChar) {
    return false;
  }
  var count = 0;
  while (spaces + count < line.length && line[spaces + count] == fenceChar) {
    count++;
  }
  if (count < minLength) {
    return false;
  }
  return line.substring(spaces + count).trim().isEmpty;
}

final class _HeadingMatch {
  const _HeadingMatch({required this.level, required this.text});

  final int level;
  final String text;
}

_HeadingMatch? _matchAtxHeading(String line) {
  final spaces = _leadingSpaces(line);
  if (spaces > 3 || spaces >= line.length || line[spaces] != '#') {
    return null;
  }
  var level = 0;
  while (spaces + level < line.length && line[spaces + level] == '#') {
    level++;
  }
  if (level == 0 || level > 6) {
    return null;
  }
  final after = spaces + level;
  if (after < line.length && line[after] != ' ' && line[after] != '\t') {
    return null;
  }
  var text = line.substring(after).trim();
  // Strip optional closing hash sequence preceded by whitespace.
  text = text.replaceFirst(RegExp(r'(^|\s)#+\s*$'), '').trim();
  return _HeadingMatch(level: level, text: text);
}

int? _matchSetextUnderline(String line) {
  final spaces = _leadingSpaces(line);
  if (spaces > 3) {
    return null;
  }
  final trimmed = line.trim();
  if (trimmed.length < 2) {
    return null;
  }
  if (RegExp(r'^=+$').hasMatch(trimmed)) {
    return 1;
  }
  if (RegExp(r'^-+$').hasMatch(trimmed)) {
    return 2;
  }
  return null;
}

bool _isDivider(String line) {
  final spaces = _leadingSpaces(line);
  if (spaces > 3) {
    return false;
  }
  final trimmed = line.substring(spaces).trimRight();
  if (trimmed.length < 3) {
    return false;
  }
  final marker = trimmed[0];
  if (marker != '-' && marker != '*' && marker != '_') {
    return false;
  }
  var count = 0;
  for (var i = 0; i < trimmed.length; i++) {
    final c = trimmed[i];
    if (c == marker) {
      count++;
    } else if (c != ' ' && c != '\t') {
      return false;
    }
  }
  return count >= 3;
}

bool _isBlockquoteLine(String line) {
  final spaces = _leadingSpaces(line);
  return spaces <= 3 && spaces < line.length && line[spaces] == '>';
}

String _stripBlockquotePrefix(String line) {
  final spaces = _leadingSpaces(line);
  final after = spaces + 1;
  if (after < line.length && line[after] == ' ') {
    return line.substring(after + 1);
  }
  return after <= line.length ? line.substring(after) : '';
}

bool _containsPipe(String line) => line.contains('|');

List<TableAlignment>? _parseTableDelimiter(String line) {
  final trimmed = line.trim();
  if (trimmed.isEmpty || !trimmed.contains('-')) {
    return null;
  }
  final cells = _splitTableRow(trimmed);
  if (cells.isEmpty) {
    return null;
  }
  // Single-column tables must include a pipe to avoid matching `---`.
  if (cells.length == 1 && !trimmed.contains('|')) {
    return null;
  }
  final alignments = <TableAlignment>[];
  for (final cell in cells) {
    final t = cell.trim();
    if (!RegExp(r'^:?-{1,}:?$').hasMatch(t)) {
      return null;
    }
    final startsColon = t.startsWith(':');
    final endsColon = t.endsWith(':');
    if (startsColon && endsColon) {
      alignments.add(TableAlignment.center);
    } else if (endsColon) {
      alignments.add(TableAlignment.right);
    } else {
      alignments.add(TableAlignment.left);
    }
  }
  return alignments;
}

bool _isPartialTableDelimiter(String line) {
  final trimmed = line.trim();
  if (trimmed.isEmpty || !trimmed.contains('|')) {
    return false;
  }
  return RegExp(r'^[\|\-:\s]+$').hasMatch(trimmed);
}

List<String> _splitTableRow(String line) {
  var trimmed = line.trim();
  if (trimmed.startsWith('|')) {
    trimmed = trimmed.substring(1);
  }
  if (trimmed.endsWith('|') && !_isEscapedPipe(trimmed, trimmed.length - 1)) {
    trimmed = trimmed.substring(0, trimmed.length - 1);
  }
  if (trimmed.isEmpty) {
    return const <String>[];
  }

  final cells = <String>[];
  final buffer = StringBuffer();
  for (var i = 0; i < trimmed.length; i++) {
    final c = trimmed[i];
    if (c == r'\' && i + 1 < trimmed.length && trimmed[i + 1] == '|') {
      buffer.write('|');
      i++;
      continue;
    }
    if (c == '|') {
      cells.add(buffer.toString().trim());
      buffer.clear();
      continue;
    }
    buffer.write(c);
  }
  cells.add(buffer.toString().trim());
  return cells;
}

bool _isEscapedPipe(String text, int index) {
  var backslashes = 0;
  var i = index - 1;
  while (i >= 0 && text[i] == r'\') {
    backslashes++;
    i--;
  }
  return backslashes.isOdd;
}

final class _RawListItem {
  _RawListItem({
    required this.ordered,
    required this.orderNumber,
    required this.indent,
    required this.checked,
    required String initialText,
  }) : _buffer = StringBuffer(initialText);

  final bool ordered;
  final int orderNumber;
  final int indent;
  final bool? checked;
  final StringBuffer _buffer;

  String get text => _buffer.toString();

  void appendText(String more) {
    if (more.isEmpty) return;
    if (_buffer.isNotEmpty) {
      _buffer.write(' ');
    }
    _buffer.write(more);
  }
}

final RegExp _unorderedListRegex = RegExp(r'^([ \t]*)([-*+])[ \t]+(.*)$');
final RegExp _orderedListRegex = RegExp(r'^([ \t]*)(\d{1,9})[.)][ \t]+(.*)$');
final RegExp _taskPrefixRegex = RegExp(r'^\[([ xX])\][ \t]+(.*)$');

_RawListItem? _matchListItem(String line) {
  final unordered = _unorderedListRegex.firstMatch(line);
  if (unordered != null) {
    final spaces = _leadingSpaces(unordered.group(1) ?? '');
    var content = (unordered.group(3) ?? '').trim();
    bool? checked;
    final task = _taskPrefixRegex.firstMatch(content);
    if (task != null) {
      checked = task.group(1)!.toLowerCase() == 'x';
      content = (task.group(2) ?? '').trim();
    }
    return _RawListItem(
      ordered: false,
      orderNumber: 1,
      indent: spaces ~/ 2,
      checked: checked,
      initialText: content,
    );
  }

  final ordered = _orderedListRegex.firstMatch(line);
  if (ordered != null) {
    final spaces = _leadingSpaces(ordered.group(1) ?? '');
    final number = int.tryParse(ordered.group(2) ?? '1') ?? 1;
    final content = (ordered.group(3) ?? '').trim();
    return _RawListItem(
      ordered: true,
      orderNumber: number,
      indent: spaces ~/ 2,
      checked: null,
      initialText: content,
    );
  }

  return null;
}

bool _isPotentialListItemPrefix(String line, {required bool ordered}) {
  final spaces = _leadingSpaces(line);
  if (spaces >= line.length) {
    return false;
  }
  final rest = line.substring(spaces);
  if (ordered) {
    return RegExp(r'^\d{1,9}[.)]?$').hasMatch(rest);
  }
  return rest == '-' || rest == '*' || rest == '+';
}

bool _startsHardBlock(
  List<_LineSlice> lines,
  int index, {
  required bool isFinal,
}) {
  final text = lines[index].text;
  if (_matchOpeningFence(text) != null) return true;
  if (_matchAtxHeading(text) != null) return true;
  if (_isDivider(text)) return true;
  if (_isBlockquoteLine(text)) return true;
  if (_matchListItem(text) != null) return true;
  if (index + 1 < lines.length && _containsPipe(text)) {
    final next = lines[index + 1];
    if (_parseTableDelimiter(next.text) != null) return true;
    if (!isFinal &&
        index + 1 == lines.length - 1 &&
        !next.hasNewline &&
        _isPartialTableDelimiter(next.text)) {
      return true;
    }
  }
  return false;
}

int _leadingSpaces(String line) {
  var count = 0;
  for (var i = 0; i < line.length; i++) {
    final c = line[i];
    if (c == ' ') {
      count++;
    } else if (c == '\t') {
      count += 2;
    } else {
      break;
    }
  }
  return count;
}
