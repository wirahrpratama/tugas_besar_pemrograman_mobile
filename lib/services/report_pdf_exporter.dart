import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/report_models.dart';
import '../theme/app_colors.dart';
import '../utils/date_formatting.dart';

/// Pembuat dan pencetak dokumen PDF rekap laporan untuk Dashboard Admin.
abstract final class ReportPdfExporter {
  static const int maxExportRows = 1000;
  static const int maxPdfPages = 100;

  static Future<(pw.Font, pw.Font)>? _loadedFontsFuture;

  static Future<(pw.Font, pw.Font)?> _loadBundledFonts() async {
    try {
      final existing = _loadedFontsFuture;
      if (existing != null) {
        return await existing;
      }
      final loader = () async {
        final regularData = await rootBundle.load(
          'assets/fonts/Roboto-Regular.ttf',
        );
        final boldData = await rootBundle.load('assets/fonts/Roboto-Bold.ttf');
        return (pw.Font.ttf(regularData), pw.Font.ttf(boldData));
      }();
      _loadedFontsFuture = loader;
      return await loader;
    } catch (_) {
      _loadedFontsFuture = null;
      return null;
    }
  }

  /// Menyiapkan teks agar aman pada font Roboto Unicode ataupun fallback Helvetica WinAnsi.
  static String _sanitizeForPdf(String input, {required bool unicodeFont}) {
    var normalized = input
        .replaceAll('—', '-')
        .replaceAll('–', '-')
        .replaceAll('•', '*')
        .replaceAll('…', '...')
        .replaceAll('“', '"')
        .replaceAll('”', '"')
        .replaceAll('‘', "'")
        .replaceAll('’', "'");
    if (unicodeFont) {
      // Hapus rune non-BMP (seperti emoji penuh) yang tidak ada di Roboto TTF.
      final buffer = StringBuffer();
      for (final rune in normalized.runes) {
        if (rune <= 0xFFFF && (rune >= 0x20 || rune == 0x0A || rune == 0x09)) {
          buffer.writeCharCode(rune);
        }
      }
      return buffer.toString().trim();
    }
    final winAnsiSafe = StringBuffer();
    for (final rune in normalized.runes) {
      if (rune == 0x0A || rune == 0x09 || (rune >= 0x20 && rune <= 0xFF)) {
        winAnsiSafe.writeCharCode(rune);
      } else {
        winAnsiSafe.write('?');
      }
    }
    return winAnsiSafe.toString().trim();
  }

  static Future<Uint8List> buildReportSummaryPdf({
    required List<Report> reports,
    required String adminName,
    String? filterDescription,
    DateTime? generatedAt,
  }) async {
    final now = (generatedAt ?? DateTime.now()).toLocal();
    final resolved = reports
        .where(
          (r) =>
              r.status == ReportStatus.resolved &&
              r.createdAt != null &&
              (r.resolvedAt ?? r.updatedAt) != null,
        )
        .toList();
    final slaEvaluated = resolved.where((r) => r.slaDeadline != null).toList();
    final onTime = slaEvaluated
        .where((r) => !(r.resolvedAt ?? r.updatedAt)!.isAfter(r.slaDeadline!))
        .length;
    final slaText = slaEvaluated.isEmpty
        ? 'Belum ada data'
        : '${(onTime * 100 / slaEvaluated.length).toStringAsFixed(0)}% '
              '($onTime/${slaEvaluated.length} tepat waktu)';
    final repairHours = resolved
        .map(
          (r) =>
              (r.resolvedAt ?? r.updatedAt)!
                  .difference(r.createdAt!)
                  .inMinutes /
              60,
        )
        .where((h) => h >= 0)
        .toList();
    final avgHoursText = repairHours.isEmpty
        ? 'Belum ada data'
        : '${(repairHours.reduce((a, b) => a + b) / repairHours.length).toStringAsFixed(1)} jam';

    final bundledFonts = await _loadBundledFonts();
    final hasUnicodeFont = bundledFonts != null;
    final theme = bundledFonts != null
        ? pw.ThemeData.withFont(base: bundledFonts.$1, bold: bundledFonts.$2)
        : pw.ThemeData.base();

    final truncated = reports.length > maxExportRows;
    final displayedReports = truncated
        ? reports.take(maxExportRows).toList()
        : reports;
    final safeAdminName = _sanitizeForPdf(
      adminName,
      unicodeFont: hasUnicodeFont,
    );
    final safeFilter = filterDescription == null
        ? null
        : _sanitizeForPdf(filterDescription, unicodeFont: hasUnicodeFont);

    final doc = pw.Document(theme: theme);
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        maxPages: maxPdfPages,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          pw.Text(
            'SiFasilitas - Rekap Laporan Fasilitas Kampus',
            style: pw.TextStyle(
              fontSize: 16,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromInt(AppColors.primaryDark.toARGB32()),
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            'Dicetak oleh: ${safeAdminName.isEmpty ? 'Admin' : safeAdminName} | '
            '${formatDateTimeShort(now)}',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
          if (safeFilter != null && safeFilter.isNotEmpty) ...[
            pw.SizedBox(height: 2),
            pw.Text(
              'Filter: $safeFilter',
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
            ),
          ],
          pw.SizedBox(height: 14),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromInt(AppColors.highlight.toARGB32()),
              border: pw.Border.all(
                color: PdfColor.fromInt(AppColors.highlightBorder.toARGB32()),
              ),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                _summaryCell('Total Tiket', '${reports.length}'),
                _summaryCell('Selesai', '${resolved.length}'),
                _summaryCell('Kepatuhan SLA', slaText),
                _summaryCell('Rata-rata Perbaikan', avgHoursText),
              ],
            ),
          ),
          if (truncated) ...[
            pw.SizedBox(height: 8),
            pw.Text(
              'Catatan: Menampilkan $maxExportRows dari ${reports.length} '
              'tiket pertama agar dokumen tetap ringkas.',
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
            ),
          ],
          pw.SizedBox(height: 16),
          if (displayedReports.isEmpty)
            pw.Text(
              'Tidak ada tiket pada filter saat ini.',
              style: const pw.TextStyle(fontSize: 11),
            )
          else
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
              headerDecoration: pw.BoxDecoration(
                color: PdfColor.fromInt(AppColors.primary.toARGB32()),
              ),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 5,
              ),
              headers: const [
                'Tiket',
                'Fasilitas',
                'Lokasi',
                'Prioritas',
                'Status',
                'Teknisi',
              ],
              data: [
                for (final r in displayedReports)
                  [
                    _sanitizeForPdf(
                      r.ticketNumber.isEmpty ? r.id : r.ticketNumber,
                      unicodeFont: hasUnicodeFont,
                    ),
                    _sanitizeForPdf(r.namaObjek, unicodeFont: hasUnicodeFont),
                    _sanitizeForPdf(
                      '${r.namaRuangan}, ${r.namaGedung}',
                      unicodeFont: hasUnicodeFont,
                    ),
                    _sanitizeForPdf(r.prioritas, unicodeFont: hasUnicodeFont),
                    _sanitizeForPdf(
                      r.status.label,
                      unicodeFont: hasUnicodeFont,
                    ),
                    _sanitizeForPdf(
                      (r.assignedTeknisiNama ?? '').trim().isEmpty
                          ? '-'
                          : r.assignedTeknisiNama!,
                      unicodeFont: hasUnicodeFont,
                    ),
                  ],
              ],
            ),
        ],
      ),
    );
    return doc.save();
  }

  static Future<void> printReportSummary({
    required List<Report> reports,
    required String adminName,
    String? filterDescription,
  }) async {
    final bytes = await buildReportSummaryPdf(
      reports: reports,
      adminName: adminName,
      filterDescription: filterDescription,
    );
    await Printing.layoutPdf(
      name: 'Rekap_Laporan_SiFasilitas.pdf',
      onLayout: (_) async => bytes,
    );
  }

  /// Membuat dokumen PDF A4 berisi grid stiker QR 2 kolom untuk seluruh [locations].
  static Future<Uint8List> buildQrStickersPdf({
    required List<CampusLocation> locations,
    DateTime? generatedAt,
  }) async {
    final now = (generatedAt ?? DateTime.now()).toLocal();
    final bundledFonts = await _loadBundledFonts();
    final hasUnicodeFont = bundledFonts != null;
    final theme = bundledFonts != null
        ? pw.ThemeData.withFont(base: bundledFonts.$1, bold: bundledFonts.$2)
        : pw.ThemeData.base();

    final rows = <pw.Widget>[];
    for (var i = 0; i < locations.length; i += 2) {
      final left = locations[i];
      final right = i + 1 < locations.length ? locations[i + 1] : null;
      rows.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 12),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: _qrStickerCard(left, unicodeFont: hasUnicodeFont),
              ),
              pw.SizedBox(width: 12),
              pw.Expanded(
                child: right == null
                    ? pw.SizedBox.shrink()
                    : _qrStickerCard(right, unicodeFont: hasUnicodeFont),
              ),
            ],
          ),
        ),
      );
    }

    final doc = pw.Document(theme: theme);
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        maxPages: maxPdfPages,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          pw.Text(
            'SiFasilitas - Stiker QR Ruangan Kampus',
            style: pw.TextStyle(
              fontSize: 15,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromInt(AppColors.primaryDark.toARGB32()),
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            'Total ruangan: ${locations.length} | Dicetak: ${formatDateTimeShort(now)}',
            style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 14),
          if (rows.isEmpty)
            pw.Text(
              'Belum ada data ruangan untuk dicetak.',
              style: const pw.TextStyle(fontSize: 11),
            )
          else
            ...rows,
        ],
      ),
    );
    return doc.save();
  }

  static Future<void> printQrStickers({
    required List<CampusLocation> locations,
  }) async {
    final bytes = await buildQrStickersPdf(locations: locations);
    await Printing.layoutPdf(
      name: 'Stiker_QR_Ruangan_SiFasilitas.pdf',
      onLayout: (_) async => bytes,
    );
  }

  static pw.Widget _qrStickerCard(
    CampusLocation location, {
    required bool unicodeFont,
  }) {
    final building = _sanitizeForPdf(
      location.namaGedung,
      unicodeFont: unicodeFont,
    );
    final room = _sanitizeForPdf(
      location.namaRuangan,
      unicodeFont: unicodeFont,
    );
    final code = _sanitizeForPdf(
      location.kodeRuangan,
      unicodeFont: unicodeFont,
    );

    return pw.Container(
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        border: pw.Border.all(
          color: PdfColor.fromInt(AppColors.border.toARGB32()),
        ),
        borderRadius: pw.BorderRadius.circular(10),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text(
            'SiFasilitas',
            style: pw.TextStyle(
              fontSize: 12,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromInt(AppColors.primaryDark.toARGB32()),
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            '$building | Lt. ${location.lantai}',
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
          pw.Text(
            room,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 10),
          pw.BarcodeWidget(
            barcode: pw.Barcode.qrCode(),
            data: location.kodeRuangan,
            width: 108,
            height: 108,
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            code,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            'Pindai untuk melaporkan fasilitas',
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
        ],
      ),
    );
  }

  static pw.Widget _summaryCell(String label, String value) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          label,
          style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          value,
          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
        ),
      ],
    );
  }
}
