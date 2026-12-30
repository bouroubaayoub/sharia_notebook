import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sharia_notebook/utils/a4_paginator.dart';

void main() {
  const bodyStyle = TextStyle(fontSize: 16.5, height: 1.9);
  const headingStyle = TextStyle(fontSize: 21, fontWeight: FontWeight.bold, height: 1.65);

  test('returns null when text is empty or fits inside the A4 area', () {
    expect(
      A4Paginator.findOverflowSplitIndex(
        text: '',
        style: bodyStyle,
        maxWidth: 320,
        maxHeight: 460,
      ),
      isNull,
    );

    expect(
      A4Paginator.findOverflowSplitIndex(
        text: 'سطر قصير داخل صفحة A4.',
        style: bodyStyle,
        maxWidth: 320,
        maxHeight: 460,
      ),
      isNull,
    );
  });

  test('splits overflowing text cleanly without cutting words', () {
    final longText = List.generate(40, (i) => 'السطر رقم $i من الدرس الشرعي المبارك').join(' ');
    final splitAt = A4Paginator.findOverflowSplitIndex(
      text: longText,
      style: bodyStyle,
      maxWidth: 260,
      maxHeight: 220,
    );

    expect(splitAt, isNotNull);
    expect(splitAt!, greaterThan(0));
    expect(splitAt, lessThan(longText.length));
    // Clean boundary: split character should be whitespace (space or newline).
    expect(longText[splitAt] == ' ' || longText[splitAt] == '\n', isTrue);
  });

  test('heading style overflows earlier than smaller body text in the same area', () {
    final text = List.generate(20, (i) => 'عنوان الدرس رقم $i').join(' ');
    final bodySplit = A4Paginator.findOverflowSplitIndex(
      text: text,
      style: bodyStyle,
      maxWidth: 240,
      maxHeight: 200,
    );
    final headingSplit = A4Paginator.findOverflowSplitIndex(
      text: text,
      style: headingStyle,
      maxWidth: 240,
      maxHeight: 200,
    );

    expect(headingSplit, isNotNull);
    if (bodySplit != null) {
      expect(headingSplit!, lessThan(bodySplit));
    }
  });
}
