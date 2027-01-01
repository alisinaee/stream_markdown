import 'dart:collection';
import 'dart:math';

import 'inline_parser.dart';
import 'models.dart';

const int _maxBlockDepth = 6;

/// Incremental Markdown parser that freezes completed blocks and only re-parses the open tail of
/// the text as new chunks arrive.
///
/// A block is frozen only when parsing it read nothing but complete lines, so later text cannot
/// change it. After [complete], the blocks are the same however the text was cut into chunks.
class IncrementalMarkdownParser {
  /// Creates an empty incremental parser.
  IncrementalMarkdownParser();

  final List<MarkdownBlock> _frozenBlocks = <MarkdownBlock>[];
  final StringBuffer _rawBuffer = StringBuffer();
  List<MarkdownBlock> _activeBlocks = const <MarkdownBlock>[];
  String _activeBuffer = '';

  /// A trailing `\r` or high surrogate, kept until the next chunk shows what follows it.
  int? _pending;
  bool _isCompleted = false;

  /// Completed blocks that are not parsed again. A read-only live view.
  late final List<MarkdownBlock> frozenBlocks = UnmodifiableListView<MarkdownBlock>(_frozenBlocks);

  /// Blocks of the open tail. They can still change.
  List<MarkdownBlock> get activeBlocks => UnmodifiableListView<MarkdownBlock>(_activeBlocks);

  /// A copy of [frozenBlocks] followed by [activeBlocks].
  List<MarkdownBlock> get blocks =>
      List<MarkdownBlock>.unmodifiable(<MarkdownBlock>[..._frozenBlocks, ..._activeBlocks]);

  /// Number of frozen blocks.
  int get frozenCount => _frozenBlocks.length;

  /// Markdown source of the open tail, which is parsed again on each [append].
  String get activeBuffer => _activeBuffer;

  /// Whether [complete] has been called and nothing was appended since.
  bool get isCompleted => _isCompleted;

  /// All the text received so far, with `\r\n` and `\r` turned into `\n`.
  String get rawText => _rawBuffer.toString();

  /// Adds [chunk] to the text and updates the blocks.
  ///
  /// Frozen blocks keep their object identity and [MarkdownBlock.id].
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

  /// Replaces the whole content with [text]. With [isComplete] all blocks are frozen at once.
  void setText(String text, {bool isComplete = false}) {
    clear();
    append(text);
    if (isComplete) {
      complete();
    }
  }

  /// Marks the text as finished and freezes all remaining blocks.
  void complete() {
    final pending = _pending;
    if (pending != null) {
      _pending = null;
      final last = pending == 0x0D ? '\n' : '\uFFFD';
      _rawBuffer.write(last);
      _activeBuffer += last;
    }
    _reparseActive(isFinal: true);
    _isCompleted = true;
  }

  /// Removes all text and blocks.
  void clear() {
    _frozenBlocks.clear();
    _rawBuffer.clear();
    _activeBlocks = const <MarkdownBlock>[];
    _activeBuffer = '';
    _pending = null;
    _isCompleted = false;
  }

  /// Turns line endings into `\n` and replaces unpaired surrogates, which Flutter cannot draw.
  String _normalizeChunk(String chunk) {
    final units = <int>[if (_pending != null) _pending!, ...chunk.codeUnits];
    _pending = null;
    final out = <int>[];
    for (var i = 0; i < units.length; i++) {
      final unit = units[i];
      final next = i + 1 < units.length ? units[i + 1] : null;
      if (unit == 0x0D) {
        if (next == null) {
          _pending = unit;
        } else if (next != 0x0A) {
          out.add(0x0A);
        }
      } else if (unit >= 0xD800 && unit <= 0xDBFF) {
        if (next == null) {
          _pending = unit;
        } else if (next >= 0xDC00 && next <= 0xDFFF) {
          out
            ..add(unit)
            ..add(next);
          i++;
        } else {
          out.add(0xFFFD);
        }
      } else if (unit >= 0xDC00 && unit <= 0xDFFF) {
        out.add(0xFFFD);
      } else {
        out.add(unit);
      }
    }
    return String.fromCharCodes(out);
  }

  void _reparseActive({required bool isFinal}) {
    if (_activeBuffer.isEmpty) {
      _activeBlocks = const <MarkdownBlock>[];
      return;
    }
    final result = _parseSegment(_activeBuffer, isFinal: isFinal, startId: _frozenBlocks.length);
    _frozenBlocks.addAll(result.frozen);
    _activeBuffer = _activeBuffer.substring(min(result.consumed, _activeBuffer.length));
    _activeBlocks = result.active;
  }
}

final class _Line {
  const _Line(this.text, this.start, this.end, {required this.complete});

  final String text;
  final int start;
  final int end;

  /// Whether the line ends in `\n`, so no later chunk can change it.
  final bool complete;

  bool get isBlank => text.trim().isEmpty;
}

/// The lines of one segment. It remembers whether a parse looked at a line that can still change.
final class _Lines {
  _Lines(this.source, {required this.isFinal}) {
    var start = 0;
    while (start < source.length) {
      final newline = source.indexOf('\n', start);
      final end = newline == -1 ? source.length : newline + 1;
      _lines.add(
        _Line(
          source.substring(start, newline == -1 ? end : newline),
          start,
          end,
          complete: newline != -1,
        ),
      );
      start = end;
    }
    // A last line that is only the start of a marker is not shown while streaming.
    if (!isFinal && _lines.isNotEmpty && !_lines.last.complete) {
      final text = _lines.last.text;
      final tableStart = _lines.length > 1 && _lines[_lines.length - 2].text.contains('|');
      if (_partialMarker.hasMatch(text) || (!tableStart && _partialRule.hasMatch(text))) {
        _lines.removeLast();
        _hidden = true;
      }
    }
  }

  static final RegExp _partialMarker =
      RegExp(r'^\s*([-*+]|\d{1,9}[.)]|#{1,6}|`{1,2}|~{1,2}|>)\s*$');
  static final RegExp _partialRule = RegExp(r'^\s*(=+|-{2}|\|[-:| ]*)\s*$');

  final String source;
  final bool isFinal;
  final List<_Line> _lines = <_Line>[];
  bool _hidden = false;

  /// Set when a lookup reached the end of the text or an incomplete line.
  bool open = false;

  _Line? at(int index) {
    if (index >= _lines.length) {
      open = true;
      return null;
    }
    final line = _lines[index];
    if (!line.complete) {
      open = true;
    }
    return line;
  }

  int get length => _lines.length;

  /// Whether the line at [index] is the last text there is, not counting a hidden marker.
  bool isLast(int index) => index == _lines.length - 1 && !_hidden;
}

final class _SegmentResult {
  const _SegmentResult(this.frozen, this.active, this.consumed);

  final List<MarkdownBlock> frozen;
  final List<MarkdownBlock> active;
  final int consumed;
}

_SegmentResult _parseSegment(
  String source, {
  required bool isFinal,
  int startId = 0,
  int depth = 0,
}) {
  final lines = _Lines(source, isFinal: isFinal);
  final frozen = <MarkdownBlock>[];
  final active = <MarkdownBlock>[];
  var consumed = 0;
  var i = 0;

  while (i < lines.length) {
    lines.open = false;
    final line = lines.at(i)!;
    if (line.isBlank) {
      if (active.isEmpty && (line.complete || isFinal)) {
        consumed = line.end;
      }
      i++;
      continue;
    }
    final id = startId + frozen.length + active.length;
    final (end: next, :build) = _parseBlock(lines, i, depth);
    final complete = !lines.open || isFinal;
    final block = build(id, complete);
    if (complete && active.isEmpty) {
      frozen.add(block);
      consumed = lines.at(next - 1)!.end;
    } else {
      active.add(block);
    }
    i = next;
  }
  return _SegmentResult(frozen, active, consumed);
}

/// A parsed block: the index of the line after it, and a function that creates it once it is known
/// whether it is complete.
typedef _Parsed = ({int end, MarkdownBlock Function(int id, bool complete) build});

/// The source of lines [from] up to [to]. Does not count as a lookup.
String _raw(_Lines lines, int from, int to) =>
    lines.source.substring(lines._lines[from].start, lines._lines[to - 1].end);

_Parsed _parseBlock(_Lines lines, int i, int depth) {
  final text = lines.at(i)!.text;

  final fence = _matchFence(text);
  if (fence != null) {
    return _parseFence(lines, i, fence);
  }

  final heading = _matchHeading(text);
  if (heading != null) {
    final raw = _raw(lines, i, i + 1);
    return (
      end: i + 1,
      build: (id, complete) => HeadingBlock(
            id: id,
            level: heading.level,
            spans: parseInlineSpans(heading.text, streaming: !complete),
            raw: raw,
            isComplete: complete,
          ),
    );
  }

  if (_isDivider(text)) {
    final raw = _raw(lines, i, i + 1);
    return (
      end: i + 1,
      build: (id, complete) => DividerBlock(id: id, raw: raw, isComplete: complete),
    );
  }

  if (_isQuote(text) && depth < _maxBlockDepth) {
    return _parseQuote(lines, i, depth);
  }

  final table = _parseTable(lines, i);
  if (table != null) {
    return table;
  }

  final item = _matchItem(text);
  if (item != null && depth < _maxBlockDepth) {
    return _parseList(lines, i, item, depth);
  }

  return _parseParagraph(lines, i);
}

_Parsed _parseFence(_Lines lines, int i, _Fence fence) {
  final code = <String>[];
  var j = i + 1;
  var closed = false;
  while (true) {
    final line = lines.at(j);
    if (line == null) {
      break;
    }
    if (_closes(line.text, fence)) {
      closed = true;
      j++;
      break;
    }
    // A partly received closing fence is not code.
    final partialClose = !lines.isFinal &&
        !line.complete &&
        line.text.trim().isNotEmpty &&
        line.text.trim().split('').every((c) => c == fence.marker[0]);
    if (!partialClose) {
      code.add(_dedent(line.text, fence.indent));
    }
    j++;
  }
  final end = closed ? j : lines.length;
  final raw = _raw(lines, i, end);
  return (
    end: end,
    build: (id, complete) => CodeBlock(
          id: id,
          language: fence.language,
          infoString: fence.infoString,
          code: code.join('\n'),
          fence: fence.marker,
          raw: raw,
          isComplete: complete,
        ),
  );
}

_Parsed _parseQuote(_Lines lines, int i, int depth) {
  final content = <String>[];
  var j = i;
  _Fence? fence;
  while (true) {
    final line = lines.at(j);
    if (line == null) {
      break;
    }
    final String inner;
    if (_isQuote(line.text)) {
      inner = _stripQuote(line.text);
    } else if (!line.isBlank &&
        fence == null &&
        content.isNotEmpty &&
        _isText(content.last) &&
        !_setextLine.hasMatch(line.text) &&
        !_interrupts(lines, j)) {
      inner = line.text; // Lazy continuation.
    } else {
      break;
    }
    final open = fence;
    if (open == null) {
      fence = _matchFence(inner);
    } else if (_closes(inner, open)) {
      fence = null;
    }
    content.add(inner);
    j++;
  }
  final raw = _raw(lines, i, j);
  final source = content.join('\n');
  return (
    end: j,
    build: (id, complete) => BlockquoteBlock(
          id: id,
          children: _parseNested(source, isFinal: complete, depth: depth + 1),
          raw: raw,
          isComplete: complete,
        ),
  );
}

List<MarkdownBlock> _parseNested(String source, {required bool isFinal, required int depth}) {
  final result = _parseSegment(source, isFinal: isFinal, depth: depth);
  return <MarkdownBlock>[...result.frozen, ...result.active];
}

_Parsed? _parseTable(_Lines lines, int i) {
  final header = lines.at(i)!.text;
  if (!header.contains('|')) {
    return null;
  }
  final cells = _splitRow(header);
  if (cells.isEmpty) {
    return null;
  }
  final wasOpen = lines.open;
  final delimiter = lines.at(i + 1);
  var alignments = delimiter == null ? null : _matchDelimiter(delimiter.text);
  if (alignments != null && alignments.length != cells.length) {
    alignments = null;
  }
  // While streaming, a row that starts with a pipe is shown as a table before the delimiter row
  // has arrived, so that raw pipes do not flash.
  final preview = alignments == null &&
      !lines.isFinal &&
      (delimiter == null
          ? header.trimLeft().startsWith('|')
          : !delimiter.complete && _partialDelimiter.hasMatch(delimiter.text));
  if (alignments == null && !preview) {
    // Reading the next line matters only if it could still become a delimiter row.
    if (delimiter != null && delimiter.complete) {
      lines.open = wasOpen;
    }
    return null;
  }

  final rows = <List<String>>[];
  var j = preview ? (delimiter == null ? i + 1 : i + 2) : i + 2;
  while (!preview) {
    final line = lines.at(j);
    if (line == null ||
        line.isBlank ||
        !line.text.contains('|') ||
        _startsBlock(line.text) ||
        _matchItem(line.text) != null) {
      break;
    }
    rows.add(_splitRow(line.text));
    j++;
  }
  if (preview) {
    lines.open = true;
  }
  final raw = _raw(lines, i, j);
  final count = cells.length;
  return (
    end: j,
    build: (id, complete) {
      List<InlineSpanToken> cell(String text, {required bool last}) =>
          parseInlineSpans(text, streaming: !complete && last);
      return TableBlock(
        id: id,
        headers: [
          for (var c = 0; c < count; c++) cell(cells[c], last: rows.isEmpty && c == count - 1),
        ],
        alignments: alignments ?? List<TableAlignment>.filled(count, TableAlignment.left),
        rows: [
          for (var r = 0; r < rows.length; r++)
            [
              for (var c = 0; c < count; c++)
                c < rows[r].length
                    ? cell(rows[r][c], last: r == rows.length - 1 && c == rows[r].length - 1)
                    : const <InlineSpanToken>[],
            ],
        ],
        raw: raw,
        isComplete: complete,
      );
    },
  );
}

/// The collected source of one list item.
final class _Item {
  _Item(this.marker, this.level) : body = <String>[marker.content];

  final _Marker marker;
  final int level;
  final List<String> body;
  int? number;
}

_Parsed _parseList(_Lines lines, int i, _Marker first, int depth) {
  final items = <_Item>[];
  // Columns of the markers that are open, one per nesting level.
  final columns = <int>[first.column];
  final counters = <int?>[];

  var marker = first;
  var j = i;
  var end = i;
  while (true) {
    while (columns.length > 1 && marker.column < columns.last) {
      columns.removeLast();
    }
    if (marker.column >= columns.last + 2) {
      columns.add(marker.column);
    }
    final level = columns.length - 1;
    final item = _Item(marker, level);
    if (counters.length > level + 1) {
      counters.length = level + 1;
    }
    while (counters.length <= level) {
      counters.add(null);
    }
    if (marker.number != null) {
      item.number =
          counters[level] = counters[level] == null ? marker.number : counters[level]! + 1;
    } else {
      counters[level] = null;
    }
    items.add(item);

    var fence = _matchFence(marker.content);
    var blanks = 0;
    end = ++j;
    _Marker? next;
    while (true) {
      final line = lines.at(j);
      if (line == null) {
        break;
      }
      if (line.isBlank) {
        blanks++;
        j++;
        continue;
      }
      final indented = _column(line.text) >= marker.column + 2;
      if (fence == null || !indented) {
        next = _isDivider(line.text) ? null : _matchItem(line.text);
        if (next != null) {
          break;
        }
      }
      if (indented) {
        final inner = _dedent(line.text, marker.contentColumn);
        item.body.addAll(List<String>.filled(blanks, ''));
        item.body.add(inner);
        final open = fence;
        if (open == null) {
          fence = _matchFence(inner);
        } else if (_closes(inner, open)) {
          fence = null;
        }
      } else if (fence == null &&
          blanks == 0 &&
          _isText(item.body.last) &&
          !_interrupts(lines, j)) {
        item.body.add(line.text.trimLeft()); // Lazy continuation.
      } else {
        break;
      }
      blanks = 0;
      end = ++j;
    }
    if (next == null ||
        (next.column < first.column + 2 && (next.number == null) != (first.number == null))) {
      break;
    }
    marker = next;
  }

  final raw = _raw(lines, i, end);
  return (
    end: end,
    build: (id, complete) => ListBlock(
          id: id,
          ordered: first.number != null,
          startIndex: first.number ?? 1,
          items: [
            for (var k = 0; k < items.length; k++)
              _buildItem(items[k], complete: complete || k < items.length - 1, depth: depth),
          ],
          raw: raw,
          isComplete: complete,
        ),
  );
}

ListItem _buildItem(_Item item, {required bool complete, required int depth}) {
  final blocks = _parseNested(item.body.join('\n'), isFinal: complete, depth: depth + 1);
  var spans = const <InlineSpanToken>[];
  var children = blocks;
  if (item.body.first.isNotEmpty && blocks.isNotEmpty && blocks.first is ParagraphBlock) {
    spans = (blocks.first as ParagraphBlock).spans;
    children = blocks.sublist(1);
  }
  return ListItem(
    spans: spans,
    checked: item.marker.checked,
    indent: item.level,
    number: item.number,
    children: children,
  );
}

_Parsed _parseParagraph(_Lines lines, int i) {
  final text = <String>[lines.at(i)!.text.trim()];
  var j = i + 1;
  var setext = 0;
  while (true) {
    final line = lines.at(j);
    if (line == null || line.isBlank) {
      break;
    }
    if (_setextLine.hasMatch(line.text) && (line.complete || lines.isFinal)) {
      setext = line.text.trimLeft().startsWith('=') ? 1 : 2;
      j++;
      break;
    }
    if (_interrupts(lines, j)) {
      break;
    }
    text.add(line.text.trim());
    j++;
  }
  final raw = _raw(lines, i, j);
  final joined = text.join('\n');
  return (
    end: j,
    build: (id, complete) {
      final spans = parseInlineSpans(joined, streaming: !complete && setext == 0);
      return setext > 0
          ? HeadingBlock(id: id, level: setext, spans: spans, raw: raw, isComplete: complete)
          : ParagraphBlock(id: id, spans: spans, raw: raw, isComplete: complete);
    },
  );
}

/// Whether the line at [index] starts a new block although no blank line is before it.
bool _interrupts(_Lines lines, int index) {
  final text = lines.at(index)!.text;
  if (_startsBlock(text)) {
    return true;
  }
  final item = _matchItem(text);
  if (item != null && item.content.isNotEmpty && (item.number == null || item.number == 1)) {
    return true;
  }
  if (!text.contains('|')) {
    return false;
  }
  final open = lines.open;
  final next = lines.at(index + 1);
  final table = next != null &&
      (_matchDelimiter(next.text)?.length == _splitRow(text).length ||
          (!lines.isFinal && !next.complete && _partialDelimiter.hasMatch(next.text)));
  if (!table && next != null && next.complete) {
    lines.open = open;
  }
  return table;
}

bool _startsBlock(String line) =>
    _matchFence(line) != null || _matchHeading(line) != null || _isDivider(line) || _isQuote(line);

/// Whether a lazy line can continue the block that ends with [line].
bool _isText(String line) => line.trim().isNotEmpty && !_startsBlock(line);

/// Number of leading space and tab characters.
int _whitespace(String line) {
  var i = 0;
  while (i < line.length && (line[i] == ' ' || line[i] == '\t')) {
    i++;
  }
  return i;
}

/// Width of the leading whitespace, with a tab up to the next multiple of four.
int _column(String line) {
  var column = 0;
  for (var i = 0; i < line.length; i++) {
    if (line[i] == ' ') {
      column++;
    } else if (line[i] == '\t') {
      column += 4 - column % 4;
    } else {
      break;
    }
  }
  return column;
}

/// [line] without up to [columns] columns of leading whitespace.
String _dedent(String line, int columns) {
  var i = 0;
  var column = 0;
  while (i < line.length && column < columns && (line[i] == ' ' || line[i] == '\t')) {
    column += line[i] == ' ' ? 1 : 4 - column % 4;
    i++;
  }
  return line.substring(i);
}

final class _Fence {
  const _Fence(this.marker, this.indent, this.infoString, this.language);

  final String marker;
  final int indent;
  final String infoString;
  final String language;
}

final RegExp _fenceLine = RegExp(r'^[ \t]*(`{3,}|~{3,})(.*)$');
final RegExp _spaces = RegExp(r'\s+');

_Fence? _matchFence(String line) {
  final indent = _column(line);
  final match = indent > 3 ? null : _fenceLine.firstMatch(line);
  if (match == null) {
    return null;
  }
  final marker = match[1]!;
  final info = match[2]!.trim();
  if (marker.startsWith('`') && info.contains('`')) {
    return null;
  }
  final language = info.isEmpty ? '' : info.split(_spaces).first.toLowerCase();
  return _Fence(marker, indent, info, language);
}

bool _closes(String line, _Fence fence) {
  final trimmed = line.trim();
  return _column(line) <= 3 &&
      trimmed.length >= fence.marker.length &&
      trimmed.split('').every((c) => c == fence.marker[0]);
}

final RegExp _headingLine = RegExp(r'^[ \t]*(#{1,6})(?:[ \t]+(.*))?$');
final RegExp _closingHashes = RegExp(r'(^|\s)#+\s*$');

({int level, String text})? _matchHeading(String line) {
  final match = _column(line) > 3 ? null : _headingLine.firstMatch(line);
  if (match == null) {
    return null;
  }
  final text = (match[2] ?? '').trim().replaceFirst(_closingHashes, '').trim();
  return (level: match[1]!.length, text: text);
}

final RegExp _setextLine = RegExp(r'^ {0,3}(=+|-{2,})\s*$');
final RegExp _dividerLine = RegExp(r'^([-*_])([ \t]*\1){2,}$');

bool _isDivider(String line) => _column(line) <= 3 && _dividerLine.hasMatch(line.trim());

bool _isQuote(String line) {
  final i = _whitespace(line);
  return _column(line) <= 3 && i < line.length && line[i] == '>';
}

String _stripQuote(String line) {
  final after = _whitespace(line) + 1;
  return line.substring(after < line.length && line[after] == ' ' ? after + 1 : after);
}

final RegExp _delimiterCell = RegExp(r'^:?-+:?$');
final RegExp _partialDelimiter = RegExp(r'^\s*\|[-:| \t]*$|^[-: \t]*\|[-:| \t]*$');

List<TableAlignment>? _matchDelimiter(String line) {
  final trimmed = line.trim();
  // A pipe is needed, or `---` would be a one-column table.
  if (!trimmed.contains('|') || !trimmed.contains('-')) {
    return null;
  }
  final alignments = <TableAlignment>[];
  for (final cell in _splitRow(trimmed)) {
    if (!_delimiterCell.hasMatch(cell)) {
      return null;
    }
    alignments.add(
      !cell.endsWith(':')
          ? TableAlignment.left
          : cell.startsWith(':')
              ? TableAlignment.center
              : TableAlignment.right,
    );
  }
  return alignments.isEmpty ? null : alignments;
}

List<String> _splitRow(String line) {
  var trimmed = line.trim();
  if (trimmed.startsWith('|')) {
    trimmed = trimmed.substring(1);
  }
  final cells = <String>[];
  final cell = StringBuffer();
  for (var i = 0; i < trimmed.length; i++) {
    final c = trimmed[i];
    if (c == r'\' && i + 1 < trimmed.length) {
      // `\|` is a pipe inside a cell. Other escapes are left for the inline parser.
      if (trimmed[i + 1] != '|') {
        cell.write(c);
      }
      cell.write(trimmed[i + 1]);
      i++;
    } else if (c == '|') {
      cells.add(cell.toString().trim());
      cell.clear();
    } else {
      cell.write(c);
    }
  }
  if (cell.isNotEmpty) {
    cells.add(cell.toString().trim());
  }
  return cells;
}

final class _Marker {
  const _Marker(this.column, this.contentColumn, this.number, this.checked, this.content);

  final int column;
  final int contentColumn;
  final int? number;
  final bool? checked;
  final String content;
}

final RegExp _itemLine = RegExp(r'^([ \t]*)([-*+]|(\d{1,9})[.)])(?:([ \t]+)(.*))?$');
final RegExp _taskPrefix = RegExp(r'^\[([ xX])\](?:[ \t]+(.*))?$');

_Marker? _matchItem(String line) {
  final match = _itemLine.firstMatch(line);
  if (match == null) {
    return null;
  }
  final column = _column(line);
  var content = (match[5] ?? '').trim();
  bool? checked;
  final task = match[3] == null ? _taskPrefix.firstMatch(content) : null;
  if (task != null) {
    checked = task[1] != ' ';
    content = (task[2] ?? '').trim();
  }
  return _Marker(
    column,
    column + match[2]!.length + min(match[4]?.length ?? 1, 4),
    match[3] == null ? null : int.parse(match[3]!),
    checked,
    content,
  );
}
