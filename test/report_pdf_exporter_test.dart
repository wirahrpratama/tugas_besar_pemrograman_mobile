import 'package:flutter_test/flutter_test.dart';
import 'package:sifasilitas/models/report_models.dart';
import 'package:sifasilitas/services/report_pdf_exporter.dart';

void main() {
  test('buildReportSummaryPdf menghasilkan byte PDF valid', () async {
    final reports = [
      Report(
        id: 'rep-1',
        ticketNumber: 'TKT-20261210-001',
        reporterUid: 'u1',
        reporterName: 'Andi',
        reporterSubRole: 'mahasiswa',
        locationId: 'loc_1',
        kodeRuangan: 'QR-GDA-101',
        namaGedung: 'Gedung A',
        namaRuangan: 'R.101',
        categoryId: 'cat_ac',
        namaObjek: 'AC & Pendingin',
        prioritas: 'tinggi',
        prioritasRank: 2,
        targetSlaJam: 6,
        deskripsi: 'AC tidak dingin',
        fotoSebelumUrl: 'photo:p1',
        status: ReportStatus.resolved,
        upvotesCount: 1,
        supporterUids: const ['u1'],
        confirmedByReporter: true,
        assignedTeknisiNama: 'Budi',
        createdAt: DateTime(2026, 12, 10, 8),
        resolvedAt: DateTime(2026, 12, 10, 10),
        slaDeadline: DateTime(2026, 12, 10, 14),
      ),
    ];

    final bytes = await ReportPdfExporter.buildReportSummaryPdf(
      reports: reports,
      adminName: 'Admin Utama',
      filterDescription: 'Status: Resolved',
      generatedAt: DateTime(2026, 12, 10, 12),
    );

    expect(bytes, isNotEmpty);
    // Header PDF standar selalu diawali "%PDF-"
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });
}
