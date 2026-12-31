/// Incremental streaming Markdown renderer for Flutter.
///
/// Designed for LLM token streams and generative UI (GenUI) surfaces, this
/// library parses Markdown incrementally, freezes completed blocks for stable
/// performance, handles incomplete streaming syntax gracefully, and supports
/// custom widget builders keyed by fenced code block tags.
library;

export 'src/code_block_widget.dart';
export 'src/controller.dart';
export 'src/incremental_parser.dart';
export 'src/inline_parser.dart';
export 'src/models.dart';
export 'src/registry.dart';
export 'src/streaming_markdown_view.dart';
export 'src/theme.dart';
