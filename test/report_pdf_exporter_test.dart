import 'package:flutter_test/flutter_test.dart';
import 'package:sifasilitas/models/report_models.dart';
import 'package:sifasilitas/services/report_pdf_exporter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Report makeSampleReport(String id, {String deskripsi = 'AC tidak dingin'}) {
    return Report(
      id: id,
      ticketNumber: 'TKT-20261210-$id',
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
      deskripsi: deskripsi,
      fotoSebelumUrl: 'photo:p1',
      status: ReportStatus.resolved,
      upvotesCount: 1,
      supporterUids: const ['u1'],
      confirmedByReporter: true,
      assignedTeknisiNama: 'Budi',
      createdAt: DateTime(2026, 12, 10, 8),
      resolvedAt: DateTime(2026, 12, 10, 10),
      slaDeadline: DateTime(2026, 12, 10, 14),
    );
  }

  test('buildReportSummaryPdf menghasilkan byte PDF valid', () async {
    final reports = [makeSampleReport('001')];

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

  test('buildReportSummaryPdf menangani daftar laporan kosong', () async {
    final bytes = await ReportPdfExporter.buildReportSummaryPdf(
      reports: const <Report>[],
      adminName: 'Admin Kosong',
      filterDescription: 'Semua status',
      generatedAt: DateTime(2026, 12, 10, 12),
    );

    expect(bytes, isNotEmpty);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  test(
    'buildReportSummaryPdf aman terhadap karakter Unicode/non-ASCII',
    () async {
      final reports = [
        makeSampleReport(
          'UNI',
          deskripsi: 'Suhu AC ±28°C — kipas berbunyi • butuh cek 🔧🔥',
        ),
      ];

      final bytes = await ReportPdfExporter.buildReportSummaryPdf(
        reports: reports,
        adminName: 'Admin — Sarpras',
        filterDescription: 'Filter: Prioritas Tinggi • 2026',
        generatedAt: DateTime(2026, 12, 10, 12),
      );

      expect(bytes, isNotEmpty);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    },
  );

  test('buildReportSummaryPdf mendukung dataset besar multi-halaman', () async {
    final largeReports = List<Report>.generate(
      55,
      (i) => makeSampleReport(i.toString().padLeft(3, '0')),
    );

    final bytes = await ReportPdfExporter.buildReportSummaryPdf(
      reports: largeReports,
      adminName: 'Admin Utama',
      filterDescription: '55 laporan aktif & selesai',
      generatedAt: DateTime(2026, 12, 10, 12),
    );

    expect(bytes, isNotEmpty);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });
}
