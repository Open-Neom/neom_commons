// Copyright (c) 2026 Open Neom & Intarmex. All rights reserved.

import 'package:flutter/material.dart';

/// Palabra individual estilizada (sin asteriscos ni marcas crudas de Markdown)
/// para subtítulos karaoke y Bitácora Viva en Modo SAIA.
class AssistantStyledWord {
  const AssistantStyledWord({
    required this.text,
    this.isBold = false,
    this.isItalic = false,
    this.isCode = false,
  });

  final String text;
  final bool isBold;
  final bool isItalic;
  final bool isCode;
}

/// Convierte marcas ligeras de Markdown (`**negrita**`, `*cursiva*`, `__negrita__`,
/// `` `código` ``, `[enlace](url)`, encabezados `#`) en palabras estilizadas
/// listas para renderizado enriquecido en subtítulos karaoke y Bitácora Viva,
/// garantizando que jamás se muestren asteriscos crudos como `**puente**`.
abstract final class AssistantStyledText {
  static final RegExp _markdownLinkRx = RegExp(r'\[([^\]]+)\]\([^)]+\)');
  static final RegExp _headingOrBulletRx = RegExp(
    r'^\s*(?:#{1,6}\s+|[-•]\s+)',
    multiLine: true,
  );
  static final RegExp _inlineSpanRx = RegExp(
    r'(\*\*\*([^\n*]+?)\*\*\*|'
    r'\*\*([^\n*]+?)\*\*|'
    r'__([^\n_]+?)__|'
    r'`([^\n`]+?)`|'
    r'(?<!\*)\*([^\n*]+?)\*(?!\*)|'
    r'(?<!\w)_([^\n_]+?)_(?!\w))',
  );

  static String _preprocess(String raw) {
    if (raw.trim().isEmpty) return '';
    return raw
        .replaceAll(RegExp(r'```[\s\S]*?```'), ' ')
        .replaceAllMapped(_markdownLinkRx, (m) => m.group(1) ?? '')
        .replaceAll(_headingOrBulletRx, '')
        .replaceAll(RegExp(r'[\r\n]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _stripResidualMarkers(String token) {
    return token
        .replaceAll('**', '')
        .replaceAll('__', '')
        .replaceAll('`', '')
        .replaceAll(RegExp(r'^\*+|\*+$'), '')
        .replaceAll(RegExp(r'^_+|_+$'), '')
        .trim();
  }

  /// Parsea [raw] en una lista de palabras estilizadas listas para karaoke.
  /// Conserva signos de puntuación pegados a una palabra enfatizada
  /// (p. ej. `**puente**,` -> palabra `"puente,"` con `isBold: true`).
  static List<AssistantStyledWord> parseWords(String raw) {
    final cleaned = _preprocess(raw);
    if (cleaned.isEmpty) return const <AssistantStyledWord>[];

    final out = <AssistantStyledWord>[];
    var cursor = 0;

    void pushSegment(
      String segment, {
      required bool bold,
      required bool italic,
      required bool code,
      required bool attachLeadingPunctToPrev,
    }) {
      if (segment.isEmpty) return;
      final startsWithSpace = RegExp(r'^\s').hasMatch(segment);
      final tokens = segment.trim().split(RegExp(r'\s+'));
      for (var i = 0; i < tokens.length; i++) {
        final cleanTok = _stripResidualMarkers(tokens[i]);
        if (cleanTok.isEmpty) continue;
        // Si justo después de `**puente**` viene `,` o `.` sin espacio, pégalo a la palabra anterior.
        if (i == 0 &&
            attachLeadingPunctToPrev &&
            !startsWithSpace &&
            out.isNotEmpty &&
            RegExp(r'^[.,!?;:)\]}»”]+$').hasMatch(cleanTok)) {
          final prev = out.removeLast();
          out.add(
            AssistantStyledWord(
              text: '${prev.text}$cleanTok',
              isBold: prev.isBold,
              isItalic: prev.isItalic,
              isCode: prev.isCode,
            ),
          );
          continue;
        }
        // Si justo antes de `**puente**` quedó un signo de apertura (`«`, `¿`, `¡`, `(`) sin espacio, fúsionalo.
        if (i == 0 &&
            !startsWithSpace &&
            out.isNotEmpty &&
            RegExp(r'^[¿¡(\[{«“"]+$').hasMatch(out.last.text)) {
          final opener = out.removeLast();
          out.add(
            AssistantStyledWord(
              text: '${opener.text}$cleanTok',
              isBold: bold,
              isItalic: italic,
              isCode: code,
            ),
          );
          continue;
        }
        out.add(
          AssistantStyledWord(
            text: cleanTok,
            isBold: bold,
            isItalic: italic,
            isCode: code,
          ),
        );
      }
    }

    for (final match in _inlineSpanRx.allMatches(cleaned)) {
      if (match.start > cursor) {
        pushSegment(
          cleaned.substring(cursor, match.start),
          bold: false,
          italic: false,
          code: false,
          attachLeadingPunctToPrev: cursor > 0,
        );
      }
      final boldItalic = match.group(2);
      final boldA = match.group(3);
      final boldB = match.group(4);
      final code = match.group(5);
      final italicA = match.group(6);
      final italicB = match.group(7);

      if (boldItalic != null) {
        pushSegment(
          boldItalic,
          bold: true,
          italic: true,
          code: false,
          attachLeadingPunctToPrev: false,
        );
      } else if (boldA != null || boldB != null) {
        pushSegment(
          boldA ?? boldB!,
          bold: true,
          italic: false,
          code: false,
          attachLeadingPunctToPrev: false,
        );
      } else if (code != null) {
        pushSegment(
          code,
          bold: false,
          italic: false,
          code: true,
          attachLeadingPunctToPrev: false,
        );
      } else if (italicA != null || italicB != null) {
        pushSegment(
          italicA ?? italicB!,
          bold: false,
          italic: true,
          code: false,
          attachLeadingPunctToPrev: false,
        );
      }
      cursor = match.end;
    }

    if (cursor < cleaned.length) {
      pushSegment(
        cleaned.substring(cursor),
        bold: false,
        italic: false,
        code: false,
        attachLeadingPunctToPrev: cursor > 0,
      );
    }

    return out;
  }

  /// Texto plano limpio sin asteriscos ni marcas crudas de Markdown.
  static String toPlainDisplay(String raw) =>
      parseWords(raw).map((w) => w.text).join(' ');

  /// Construye [TextSpan] enriquecidos (negrita, cursiva, código) sin asteriscos.
  static List<InlineSpan> toSpans(
    String raw, {
    required TextStyle baseStyle,
    Color? emphasisColor,
    Color? codeColor,
  }) {
    final words = parseWords(raw);
    if (words.isEmpty) return const <InlineSpan>[];

    final spans = <InlineSpan>[];
    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      if (i > 0) {
        spans.add(TextSpan(text: ' ', style: baseStyle));
      }
      if (!w.isBold && !w.isItalic && !w.isCode) {
        spans.add(TextSpan(text: w.text, style: baseStyle));
      } else {
        spans.add(
          TextSpan(
            text: w.text,
            style: baseStyle.copyWith(
              fontWeight: w.isBold ? FontWeight.w800 : baseStyle.fontWeight,
              fontStyle: w.isItalic ? FontStyle.italic : baseStyle.fontStyle,
              color: w.isCode
                  ? (codeColor ?? emphasisColor ?? baseStyle.color)
                  : (w.isBold
                        ? (emphasisColor ?? baseStyle.color)
                        : baseStyle.color),
              fontFamily: w.isCode ? 'monospace' : baseStyle.fontFamily,
            ),
          ),
        );
      }
    }
    return spans;
  }
}
