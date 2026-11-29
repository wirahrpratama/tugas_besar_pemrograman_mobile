import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sifasilitas/models/report_models.dart';
import 'package:sifasilitas/screens/home/admin_dashboard.dart';
import 'package:sifasilitas/services/report_repository.dart';

void main() {
  testWidgets('admin dashboard shows ticket summary and queue filters', (
    tester,
  ) async {
    final repository = _FakeReportRepository([
      _report('TKT-URGENT', 'darurat'),
      _report('TKT-NORMAL', 'sedang'),
    ]);

    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: repository,
        child: MaterialApp(home: AdminDashboard(user: _admin)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Halo, Admin Uji'), findsOneWidget);
    expect(find.text('Tiket tampil'), findsOneWidget);
    expect(find.text('Darurat'), findsOneWidget);
    expect(find.text('Filter antrean'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Antrean tiket'), 200);
    await tester.pumpAndSettle();

    expect(find.text('Antrean tiket'), findsOneWidget);
    expect(find.text('TKT-URGENT'), findsOneWidget);
    expect(find.text('TKT-NORMAL'), findsOneWidget);
  });

  testWidgets('admin dapat membuka percakapan dan mengirim balasan', (
    tester,
  ) async {
    final repository = _FakeReportRepository([_report('TKT-CHAT', 'sedang')]);

    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: repository,
        child: MaterialApp(home: AdminDashboard(user: _admin)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('TKT-CHAT'), 200);
    await tester.tap(find.text('TKT-CHAT'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Chat Pelapor'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chat Pelapor'));
    await tester.pumpAndSettle();

    expect(find.text('Chat Pelapor'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Laporan sedang diperiksa.');
    await tester.tap(find.byTooltip('Kirim pesan'));
    await tester.pumpAndSettle();

    expect(repository.sentMessages, ['Laporan sedang diperiksa.']);
  });

  testWidgets('admin dapat meninjau rating dan komentar laporan selesai', (
    tester,
  ) async {
    final report = _report(
      'TKT-FEEDBACK',
      'sedang',
      status: ReportStatus.resolved,
      confirmed: true,
    );
    final repository = _FakeReportRepository([report])
      ..feedbacks[report.id] = const ReportFeedback(
        reporterUid: 'reporter-1',
        rating: 4,
        comment: 'Perbaikan dilakukan dengan baik.',
      );

    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: repository,
        child: MaterialApp(home: AdminDashboard(user: _admin)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('TKT-FEEDBACK'), 200);
    await tester.tap(find.text('TKT-FEEDBACK'));
    await tester.pumpAndSettle();

    expect(find.text('Umpan balik Pelapor'), findsOneWidget);
    expect(find.text('4/5'), findsOneWidget);
    expect(find.text('Perbaikan dilakukan dengan baik.'), findsOneWidget);
  });
}

const _admin = AppUser(
  uid: 'admin-1',
  nama: 'Admin Uji',
  identityNumber: '0001',
  email: 'admin@example.com',
  subRole: 'admin',
  role: UserRole.admin,
);

Report _report(
  String ticketNumber,
  String priority, {
  ReportStatus status = ReportStatus.reported,
  bool confirmed = false,
}) => Report(
  id: ticketNumber,
  ticketNumber: ticketNumber,
  reporterUid: 'reporter-1',
  reporterName: 'Pelapor',
  reporterSubRole: 'mahasiswa',
  locationId: 'location-1',
  kodeRuangan: 'QR-101',
  namaGedung: 'Gedung A',
  namaRuangan: 'Ruang 101',
  categoryId: 'cat-ac',
  namaObjek: 'AC',
  prioritas: priority,
  prioritasRank: Report.priorityRankFor(priority),
  targetSlaJam: 6,
  deskripsi: 'AC tidak dingin.',
  fotoSebelumUrl: '',
  status: status,
  upvotesCount: 1,
  supporterUids: const ['reporter-1'],
  confirmedByReporter: confirmed,
);

class _FakeReportRepository implements ReportRepository {
  _FakeReportRepository(this.reports);

  final List<Report> reports;
  final List<String> sentMessages = [];
  final Map<String, ReportFeedback> feedbacks = {};

  @override
  Stream<List<Report>> watchReportsForAdmin({
    ReportStatus? status,
    String? prioritas,
  }) {
    return Stream.value(
      reports
          .where(
            (report) =>
                (status == null || report.status == status) &&
                (prioritas == null || report.prioritas == prioritas),
          )
          .toList(),
    );
  }

  @override
  Stream<List<ReportChatMessage>> watchChatMessages(String reportId) =>
      Stream.value(const <ReportChatMessage>[]);

  @override
  Stream<ReportFeedback?> watchReportFeedback(
    String reportId,
    String reporterUid,
  ) => Stream.value(feedbacks[reportId]);

  @override
  Future<void> markChatRead({
    required String reportId,
    required String readerUid,
  }) async {}

  @override
  Future<void> sendChatMessage({
    required String reportId,
    required AppUser sender,
    required String text,
    String? photoRef,
  }) async {
    sentMessages.add(text);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
