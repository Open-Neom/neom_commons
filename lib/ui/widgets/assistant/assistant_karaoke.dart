// Copyright (c) 2026 Open Neom & Intarmex. All rights reserved.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'assistant_styled_text.dart';

/// A voice-following, scrollable subtitle viewport. The host owns the card,
/// speech engine and playback clock. A paused answer stays where the user left it.
class AssistantKaraoke extends StatelessWidget {
  const AssistantKaraoke({
    super.key,
    required this.text,
    required this.speaking,
    required this.accent,
    this.progress = 0,
    this.activeWordIndex,
    this.compact = false,
    this.borderless = false,
    this.scrollKey = const ValueKey('assistant-karaoke-scroll'),
    this.parseWords = AssistantStyledText.parseWords,
  });

  final String text;
  final bool speaking;
  final Color accent;

  /// Fraction of the reply played. Ignored if [activeWordIndex] is available.
  final double progress;

  /// Optional zero-based word timing from TTS. -1 pauses the highlight.
  final int? activeWordIndex;
  final bool compact;
  final bool borderless;
  final Key scrollKey;
  final List<AssistantStyledWord> Function(String) parseWords;

  /// Use the same line metrics when reserving room for the avatar above the text.
  static double lineHeight(TextScaler scale, bool wide, bool compact) {
    if (wide) {
      if (compact) return (scale.scale(25) * 1.34).clamp(32.0, 52.0);
      return (scale.scale(34) * 1.38).clamp(46.0, 76.0);
    }
    if (compact) return 28;
    return (scale.scale(20) * 1.36).clamp(30.0, 58.0);
  }

  int _currentWord(int count) {
    if (!speaking || count == 0) return -1;
    final index = activeWordIndex;
    if (index != null) return index.clamp(-1, count - 1);
    final fraction = progress.isNaN ? 0.0 : progress.clamp(0.0, 1.0);
    // A host publishing wordIndex / count can land just below the integer.
    return math.min((fraction * count + 1e-9).floor(), count - 1);
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final font = DefaultTextStyle.of(context).style.fontFamily;
    return LayoutBuilder(
      builder: (context, bounds) {
        if (bounds.maxHeight == 0 || bounds.maxWidth == 0) {
          return const SizedBox.shrink();
        }
        // Itzli's dialogue stack is height-unbounded. A dedicated full-screen
        // speech card has room for larger text, or fewer rows with a keyboard.
        final size = borderless
            ? (compact ? 23.0 : 30.0)
            : (bounds.hasBoundedHeight && !compact
                  ? (bounds.maxHeight / 6.4).clamp(18.0, 24.0)
                  : 18.0);
        final ideal = !borderless && size > 18
            ? (scaler.scale(size + 2) * 1.36).clamp(30.0, 58.0)
            : lineHeight(scaler, borderless, compact);
        final height = math.min(ideal, bounds.maxHeight);
        final rows = borderless ? 3 : 4;
        final viewport = bounds.constrainHeight(rows * height);
        return _Viewport(
          caption: this,
          availableWidth: bounds.maxWidth,
          scaler: scaler,
          fontFamily: font,
          fontSize: size,
          lineHeight: height,
          viewportHeight: viewport,
        );
      },
    );
  }
}

class _Viewport extends StatefulWidget {
  const _Viewport({
    required this.caption,
    required this.availableWidth,
    required this.scaler,
    required this.fontFamily,
    required this.fontSize,
    required this.lineHeight,
    required this.viewportHeight,
  });
  final AssistantKaraoke caption;
  final double availableWidth;
  final String? fontFamily;
  final TextScaler scaler;
  final double fontSize;
  final double lineHeight;
  final double viewportHeight;
  bool get compact => caption.compact;
  bool get borderless => caption.borderless;
  Color get accent => caption.accent;
  String get text => caption.text;

  @override
  State<_Viewport> createState() => _ViewportState();
}

class _KaraokeLine {
  const _KaraokeLine({
    required this.words,
    required this.startWordIndex,
    required this.endWordIndex,
  });

  final List<AssistantStyledWord> words;
  final int startWordIndex;
  final int endWordIndex;
}

class _ViewportState extends State<_Viewport> {
  static const List<Shadow> _floatingShadows = <Shadow>[
    Shadow(color: Color(0xE0000000), blurRadius: 16, offset: Offset(0, 2)),
    Shadow(color: Color(0xC4000000), blurRadius: 5, offset: Offset(0, 1)),
  ];

  final ScrollController _scrollController = ScrollController(
    keepScrollOffset: false,
  );
  List<_KaraokeLine> _lines = const <_KaraokeLine>[];
  String _cachedText = '';
  double _cachedWidth = 0;
  double _cachedFontSize = 0;
  bool _cachedBorderless = false;
  TextScaler? _cachedScaler;
  String? _cachedFont;
  DateTime _lastUserScrollAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _lastScrolledLine = -1;

  int get _activeWordIndex => widget.caption._currentWord(
    _lines.isEmpty ? 0 : _lines.last.endWordIndex + 1,
  );

  double get _rowHeight => widget.lineHeight;
  double get _activeBoost => widget.borderless ? 4.0 : 2.2;

  @override
  void initState() {
    super.initState();
    _rebuildLinesIfNeeded();
    final activeLine = _activeLineIndex();
    if (activeLine >= 0) {
      _lastScrolledLine = activeLine;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _scrollToLine(activeLine, jump: true),
      );
    }
  }

  @override
  void didUpdateWidget(covariant _Viewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Streaming appends text to the same answer. Only a replacement or a
    // replay from word zero should reset the reader's place.
    final previous = oldWidget.text.trim();
    final next = widget.text.trim();
    final replacement =
        next != previous && (previous.isEmpty || !next.startsWith(previous));
    final previousWord = oldWidget.caption._currentWord(
      _lines.isEmpty ? 0 : _lines.last.endWordIndex + 1,
    );
    if (widget.caption.parseWords != oldWidget.caption.parseWords) {
      _cachedWidth = -1;
    }
    _rebuildLinesIfNeeded();
    final replay = previousWord < 0 && _activeWordIndex == 0;
    final resized = oldWidget.lineHeight != widget.lineHeight;
    if (replacement || replay) {
      _lastScrolledLine = -1;
      _lastUserScrollAt = DateTime.fromMillisecondsSinceEpoch(0);
    }
    final activeLine = _activeLineIndex();
    if (activeLine >= 0 && (resized || activeLine != _lastScrolledLine)) {
      _lastScrolledLine = activeLine;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) =>
            _scrollToLine(activeLine, jump: replacement || replay || resized),
      );
    } else if (replacement && activeLine < 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _lastScrolledLine < 0 && _scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
      });
    }
  }

  void _rebuildLinesIfNeeded() {
    final trimmed = widget.text.trim();
    if (trimmed == _cachedText &&
        widget.availableWidth == _cachedWidth &&
        widget.fontSize == _cachedFontSize &&
        widget.borderless == _cachedBorderless &&
        widget.fontFamily == _cachedFont &&
        widget.scaler == _cachedScaler) {
      return;
    }
    _cachedText = trimmed;
    _cachedWidth = widget.availableWidth;
    _cachedFontSize = widget.fontSize;
    _cachedBorderless = widget.borderless;
    _cachedScaler = widget.scaler;
    _cachedFont = widget.fontFamily;
    _lines = _splitIntoKaraokeLines(trimmed);
  }

  // Fit the highlighted line, including its padding. Keep the same word
  // indices when the highlight disappears or advances during playback.
  List<_KaraokeLine> _splitIntoKaraokeLines(String text) {
    if (text.isEmpty) return const <_KaraokeLine>[];
    final words = widget.caption.parseWords(text);
    if (words.isEmpty) return const <_KaraokeLine>[];
    final out = <_KaraokeLine>[];
    final maxWidth = math.max(1.0, widget.availableWidth - 12);
    final style = TextStyle(
      fontFamily: widget.fontFamily,
      fontSize: widget.fontSize + _activeBoost,
      fontWeight: FontWeight.w800,
    );
    final painter = TextPainter(
      text: TextSpan(text: words.map((w) => w.text).join(' '), style: style),
      textDirection: TextDirection.ltr,
      textScaler: widget.scaler,
    );
    try {
      painter.layout(maxWidth: maxWidth);
      var start = 0;
      var offset = 0;
      var lineEnd = 0;
      for (var i = 0; i < words.length; ++i) {
        if (offset >= lineEnd) {
          if (i > start) {
            out.add(
              _KaraokeLine(
                words: words.sublist(start, i),
                startWordIndex: start,
                endWordIndex: i - 1,
              ),
            );
          }
          start = i;
          lineEnd = painter.getLineBoundary(TextPosition(offset: offset)).end;
        }
        offset += words[i].text.length + 1;
      }
      out.add(
        _KaraokeLine(
          words: words.sublist(start),
          startWordIndex: start,
          endWordIndex: words.length - 1,
        ),
      );
    } finally {
      painter.dispose();
    }
    return out;
  }

  int _activeLineIndex() {
    final activeWord = _activeWordIndex;
    if (activeWord < 0 || _lines.isEmpty) return -1;
    for (var i = 0; i < _lines.length; i++) {
      if (activeWord >= _lines[i].startWordIndex &&
          activeWord <= _lines[i].endWordIndex) {
        return i;
      }
    }
    return _lines.length - 1;
  }

  void _scrollToLine(int lineIndex, {bool jump = false}) {
    if (!mounted ||
        !_scrollController.hasClients ||
        lineIndex < 0 ||
        lineIndex != _lastScrolledLine) {
      return;
    }
    if (!jump &&
        DateTime.now().difference(_lastUserScrollAt).inMilliseconds < 2400) {
      return;
    }
    final maxExtent = _scrollController.position.maxScrollExtent;
    final targetOffset = (lineIndex * _rowHeight).clamp(0.0, maxExtent);
    if (jump || MediaQuery.disableAnimationsOf(context)) {
      _scrollController.jumpTo(targetOffset);
    } else {
      unawaited(
        _scrollController.animateTo(
          targetOffset,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_lines.isEmpty) return const SizedBox.shrink();
    final active = _activeWordIndex >= 0;
    final lineIndex = _activeLineIndex();
    final mobile = !widget.borderless;
    final row = _rowHeight;
    final height = widget.viewportHeight;
    // Keep the current line centered through pauses and interruptions.
    final follow =
        active || (_lastScrolledLine >= 0 && _lines.length * row > height);
    final inset = follow ? (height - row) * .5 : 4.0;
    final stops = !follow
        ? const [0.0, 0.06, 0.92, 1.0]
        : mobile
        ? const [0.0, 0.14, 0.86, 1.0]
        : const [0.0, 0.20, 0.80, 1.0];
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: follow ? height : 0,
        maxHeight: height,
      ),
      child: ClipRect(
        child: NotificationListener<UserScrollNotification>(
          onNotification: (_) {
            _lastUserScrollAt = DateTime.now();
            return false;
          },
          child: ShaderMask(
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: const [
                Colors.transparent,
                Colors.white,
                Colors.white,
                Colors.transparent,
              ],
              stops: stops,
            ).createShader(bounds),
            blendMode: BlendMode.dstIn,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context)
                  .copyWith(scrollbars: false),
              child: SingleChildScrollView(
                key: widget.caption.scrollKey,
                controller: _scrollController,
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.symmetric(vertical: inset),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < _lines.length; i++)
                      if (follow)
                        SizedBox(
                          height: row,
                          child: Center(
                            child: _buildKaraokeLineRow(
                              context,
                              lineIdx: i,
                              line: _lines[i],
                              isKaraokeActive: active,
                              activeLineIdx: lineIndex,
                            ),
                          ),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: _buildKaraokeLineRow(
                            context,
                            lineIdx: i,
                            line: _lines[i],
                            isKaraokeActive: false,
                            activeLineIdx: -1,
                          ),
                        ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKaraokeLineRow(
    BuildContext context, {
    required int lineIdx,
    required _KaraokeLine line,
    required bool isKaraokeActive,
    required int activeLineIdx,
  }) {
    final isActiveLine = isKaraokeActive && lineIdx == activeLineIdx;
    final isPastLine = isKaraokeActive && lineIdx < activeLineIdx;

    List<InlineSpan> buildStyledSpans(
      TextStyle baseStyle, {
      Color? emphasisColor,
    }) {
      final spans = <InlineSpan>[];
      for (var wIdx = 0; wIdx < line.words.length; wIdx++) {
        final word = line.words[wIdx];
        if (wIdx > 0) {
          spans.add(TextSpan(text: ' ', style: baseStyle));
        }
        spans.add(
          TextSpan(
            text: word.text,
            style: (!word.isBold && !word.isItalic && !word.isCode)
                ? baseStyle
                : baseStyle.copyWith(
                    fontWeight: word.isBold
                        ? FontWeight.w800
                        : baseStyle.fontWeight,
                    fontStyle: word.isItalic
                        ? FontStyle.italic
                        : baseStyle.fontStyle,
                    color: word.isBold || word.isCode
                        ? (emphasisColor ?? Colors.white)
                        : baseStyle.color,
                    fontFamily: word.isCode
                        ? 'monospace'
                        : baseStyle.fontFamily,
                  ),
          ),
        );
      }
      return spans;
    }

    if (!isKaraokeActive) {
      final restStyle = TextStyle(
        fontFamily: widget.fontFamily,
        color: Colors.white.withValues(alpha: widget.borderless ? 0.95 : 0.90),
        fontSize: widget.fontSize,
        height: 1.32,
        fontWeight: widget.borderless ? FontWeight.w600 : FontWeight.w500,
        shadows: widget.borderless ? _floatingShadows : null,
      );
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Text.rich(
          TextSpan(
            style: restStyle,
            children: buildStyledSpans(
              restStyle,
              emphasisColor: widget.accent.withValues(alpha: 0.95),
            ),
          ),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
    }

    if (!isActiveLine) {
      final dimStyle = TextStyle(
        fontFamily: widget.fontFamily,
        color: Colors.white.withValues(
          alpha: isPastLine
              ? (widget.borderless ? 0.50 : 0.53)
              : (widget.borderless ? 0.66 : 0.68),
        ),
        fontSize: widget.fontSize - (widget.borderless ? 3.5 : 1.8),
        height: 1.25,
        fontWeight: widget.borderless ? FontWeight.w500 : FontWeight.w400,
        shadows: widget.borderless ? _floatingShadows : null,
      );
      return Text.rich(
        TextSpan(
          style: dimStyle,
          children: buildStyledSpans(
            dimStyle,
            emphasisColor: Colors.white.withValues(
              alpha: isPastLine ? 0.72 : 0.88,
            ),
          ),
        ),
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    // Active spotlight karaoke line: centered bold phrase + glowing word sweep!
    final activeWord = _activeWordIndex;
    final activeFontSize = widget.fontSize + _activeBoost;
    final spans = <InlineSpan>[];
    for (var wIdx = 0; wIdx < line.words.length; wIdx++) {
      final word = line.words[wIdx];
      final globalWordIdx = line.startWordIndex + wIdx;
      final isCurrentWord = globalWordIdx == activeWord;
      final isSpokenWord = globalWordIdx < activeWord;
      if (wIdx > 0) {
        spans.add(const TextSpan(text: ' '));
      }
      spans.add(
        TextSpan(
          text: word.text,
          style: TextStyle(
            color: isCurrentWord
                ? widget.accent
                : (isSpokenWord
                      ? Colors.white
                      : Colors.white.withValues(
                          alpha: word.isBold
                              ? 0.82
                              : (widget.borderless ? 0.68 : 0.56),
                        )),
            fontSize: activeFontSize,
            height: 1.25,
            fontStyle: word.isItalic ? FontStyle.italic : FontStyle.normal,
            fontFamily: word.isCode ? 'monospace' : widget.fontFamily,
            fontWeight: isCurrentWord || word.isBold
                ? FontWeight.w800
                : (isSpokenWord ? FontWeight.w700 : FontWeight.w600),
            shadows: isCurrentWord
                ? [
                    if (widget.borderless) ..._floatingShadows,
                    Shadow(
                      color: widget.accent.withValues(alpha: 0.78),
                      blurRadius: widget.borderless ? 16 : 10,
                    ),
                  ]
                : (widget.borderless ? _floatingShadows : null),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: RichText(
          textScaler: MediaQuery.textScalerOf(context),
          textAlign: TextAlign.center,
          maxLines: 1,
          text: TextSpan(
            style: TextStyle(
              fontFamily: widget.fontFamily,
              fontSize: activeFontSize,
            ),
            children: spans,
          ),
        ),
      ),
    );
  }
}
