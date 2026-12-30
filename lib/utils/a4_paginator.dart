import 'package:flutter/material.dart';

/// Pure layout-based A4 pagination helper that measures real rendered text height
/// using [TextPainter] so overflow works accurately for headings, short lines,
/// RTL Arabic wrapping, and phone vs tablet page dimensions.
class A4Paginator {
  static int? findOverflowSplitIndex({
    required String text,
    required TextStyle style,
    required double maxWidth,
    required double maxHeight,
    TextDirection textDirection = TextDirection.rtl,
  }) {
    if (text.isEmpty || maxWidth <= 20 || maxHeight <= 40) return null;

    final fullPainter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: textDirection,
      maxLines: null,
    )..layout(maxWidth: maxWidth);

    if (fullPainter.height <= maxHeight - 8) {
      return null;
    }

    int low = 0;
    int high = text.length;
    int bestFit = 0;

    while (low <= high) {
      final mid = (low + high) ~/ 2;
      final testPainter = TextPainter(
        text: TextSpan(text: text.substring(0, mid), style: style),
        textDirection: textDirection,
        maxLines: null,
      )..layout(maxWidth: maxWidth);

      if (testPainter.height <= maxHeight - 8) {
        bestFit = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }

    if (bestFit <= 0 || bestFit >= text.length) return null;

    // Prefer splitting cleanly at a newline or space so words are never cut.
    final lastNewline = text.lastIndexOf('\n', bestFit);
    if (lastNewline > (bestFit * 0.65)) {
      return lastNewline;
    }
    final lastSpace = text.lastIndexOf(' ', bestFit);
    if (lastSpace > (bestFit * 0.65)) {
      return lastSpace;
    }
    return bestFit;
  }
}
