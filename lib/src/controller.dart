import 'package:flutter/foundation.dart';

import 'incremental_parser.dart';
import 'models.dart';

/// Holds the Markdown of one message and tells a [StreamingMarkdownView] when it changes.
///
/// After [dispose], calls that would change the text do nothing, so a stream that is still running
/// cannot throw.
class StreamingMarkdownController extends ChangeNotifier {
  /// Creates a controller optionally pre-populated with [initialText].
  ///
  /// When [isComplete] is `true`, [initialText] is finalized immediately and
  /// [isStreaming] starts as `false`.
  StreamingMarkdownController({
    String initialText = '',
    bool isComplete = false,
  }) : _parser = IncrementalMarkdownParser() {
    if (initialText.isNotEmpty) {
      _parser.setText(initialText, isComplete: isComplete);
      _isStreaming = !isComplete;
    }
  }

  final IncrementalMarkdownParser _parser;
  bool _isStreaming = false;
  bool _disposed = false;

  /// All parsed blocks ([frozenBlocks] followed by [activeBlocks]).
  List<MarkdownBlock> get blocks => _parser.blocks;

  /// Permanently frozen completed blocks.
  List<MarkdownBlock> get frozenBlocks => _parser.frozenBlocks;

  /// Active trailing blocks still open to further appended chunks.
  List<MarkdownBlock> get activeBlocks => _parser.activeBlocks;

  /// Number of blocks currently frozen by the incremental parser.
  int get frozenCount => _parser.frozenCount;

  /// Whether the stream is currently active (not yet finalized or cleared).
  bool get isStreaming => _isStreaming;

  /// Full normalized raw Markdown text accumulated so far.
  String get rawText => _parser.rawText;

  /// Appends [chunk] to the Markdown stream and notifies listeners.
  void append(String chunk) {
    if (_disposed || chunk.isEmpty) {
      return;
    }
    _isStreaming = true;
    _parser.append(chunk);
    notifyListeners();
  }

  /// Replaces the entire Markdown content with [text] and notifies listeners.
  ///
  /// Set [isComplete] to `true` to finalize all blocks immediately.
  void setText(String text, {bool isComplete = false}) {
    if (_disposed) {
      return;
    }
    _parser.setText(text, isComplete: isComplete);
    _isStreaming = text.isNotEmpty && !isComplete;
    notifyListeners();
  }

  /// Marks the stream as finished, freezing all remaining active blocks.
  void complete() {
    if (_disposed || (!_isStreaming && _parser.isCompleted)) {
      return;
    }
    _parser.complete();
    _isStreaming = false;
    notifyListeners();
  }

  /// Clears all parsed blocks and raw text, resetting the stream state.
  void clear() {
    if (_disposed) {
      return;
    }
    _parser.clear();
    _isStreaming = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
