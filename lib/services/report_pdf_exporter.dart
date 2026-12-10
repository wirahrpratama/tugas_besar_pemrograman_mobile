import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/report_models.dart';

/// Pembuat dan pencetak dokumen PDF rekap laporan untuk Dashboard Admin.
abstract final class ReportPdfExporter {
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
        .where(
          (r) => !(r.resolvedAt ?? r.updatedAt)!.isAfter(r.slaDeadline!),
        )
        .length;
    final slaText = slaEvaluated.isEmpty
        ? 'Belum ada data'
        : '${(onTime * 100 / slaEvaluated.length).toStringAsFixed(0)}% '
              '($onTime/${slaEvaluated.length} tepat waktu)';
    final repairHours = resolved
        .map(
          (r) =>
              (r.resolvedAt ?? r.updatedAt)!.difference(r.createdAt!).inMinutes /
              60,
        )
        .where((h) => h >= 0)
        .toList();
    final avgHoursText = repairHours.isEmpty
        ? 'Belum ada data'
        : '${(repairHours.reduce((a, b) => a + b) / repairHours.length).toStringAsFixed(1)} jam';

    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          pw.Text(
            'SiFasilitas - Rekap Laporan Fasilitas Kampus',
            style: pw.TextStyle(
              fontSize: 16,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromInt(0xFF0B6330),
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            'Dicetak oleh: $adminName | ${_formatDateTime(now)}',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
          if (filterDescription != null && filterDescription.isNotEmpty) ...[
            pw.SizedBox(height: 2),
            pw.Text(
              'Filter: $filterDescription',
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
            ),
          ],
          pw.SizedBox(height: 14),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFF0FDF4),
              border: pw.Border.all(color: PdfColor.fromInt(0xFFBBF7D0)),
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
          pw.SizedBox(height: 16),
          if (reports.isEmpty)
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
                color: PdfColor.fromInt(0xFF108A43),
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
                for (final r in reports)
                  [
                    r.ticketNumber.isEmpty ? r.id : r.ticketNumber,
                    r.namaObjek,
                    '${r.namaRuangan}, ${r.namaGedung}',
                    r.prioritas,
                    r.status.label,
                    (r.assignedTeknisiNama ?? '').trim().isEmpty
                        ? '-'
                        : r.assignedTeknisiNama!,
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

  static String _formatDateTime(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$d/$m/${dt.year} $h:$min';
  }
}
