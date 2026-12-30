import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/models.dart';

class PdfExporter {
  static Future<void> exportLesson(LessonItem lesson) async {
    final fontData = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    final arabicFont = pw.Font.ttf(fontData);

    final doc = pw.Document();
    for (int i = 0; i < lesson.pages.length; i++) {
      final p = lesson.pages[i];
      final pageBg = p.highlightColor == 0
          ? PdfColors.white
          : PdfColor.fromInt(p.highlightColor);

      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(28),
          theme: pw.ThemeData.withFont(base: arabicFont, bold: arabicFont),
          build: (_) => pw.Directionality(
            textDirection: pw.TextDirection.rtl,
            child: pw.Container(
              color: pageBg,
              padding: const pw.EdgeInsets.all(14),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        lesson.title,
                        style: pw.TextStyle(font: arabicFont, fontSize: 16),
                      ),
                      pw.Text(
                        'صفحة ${i + 1} / ${lesson.pages.length}',
                        style: pw.TextStyle(
                          font: arabicFont,
                          fontSize: 11,
                          color: PdfColors.grey700,
                        ),
                      ),
                    ],
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    'الشيخ: ${lesson.sheikh.isEmpty ? "—" : lesson.sheikh}  |  التاريخ: ${lesson.date}',
                    style: pw.TextStyle(
                      font: arabicFont,
                      fontSize: 10,
                      color: PdfColors.grey700,
                    ),
                  ),
                  pw.Divider(color: PdfColors.grey400),
                  pw.Expanded(
                    child: pw.Stack(
                      children: [
                        if (p.content.isNotEmpty)
                          pw.Text(
                            p.content,
                            style: pw.TextStyle(
                              font: arabicFont,
                              fontSize: p.isHeading ? 18 : 13.5,
                              color: PdfColor.fromInt(p.textColor),
                              lineSpacing: 6,
                            ),
                          ),
                        if (p.strokes.isNotEmpty)
                          pw.Positioned.fill(
                            child: pw.CustomPaint(
                              painter: (canvas, size) {
                                for (final stroke in p.strokes) {
                                  if (stroke.isEraser || stroke.points.length < 2) {
                                    continue;
                                  }
                                  canvas.setStrokeColor(PdfColor.fromInt(stroke.color));
                                  canvas.setLineWidth(stroke.strokeWidth * 0.7);
                                  final first = stroke.points.first;
                                  canvas.moveTo(first.x * 0.85, size.y - (first.y * 0.85));
                                  for (int j = 1; j < stroke.points.length; j++) {
                                    final pt = stroke.points[j];
                                    canvas.lineTo(pt.x * 0.85, size.y - (pt.y * 0.85));
                                  }
                                  canvas.strokePath();
                                }
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (p.audioRecordings.isNotEmpty) ...[
                    pw.Divider(color: PdfColors.grey300),
                    pw.Text(
                      'مرفقات صوتية: ${p.audioRecordings.length} تسجيل (محفوظة محلياً وداخل النسخة الاحتياطية)',
                      style: pw.TextStyle(
                        font: arabicFont,
                        fontSize: 9.5,
                        color: PdfColors.grey700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    await Printing.layoutPdf(
      name: '${lesson.title}.pdf',
      onLayout: (_) async => doc.save(),
    );
  }
}
