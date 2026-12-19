import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:sifasilitas/models/report_models.dart';
import 'package:sifasilitas/services/photo_store.dart';
import 'package:sifasilitas/services/report_repository.dart';
import 'package:sifasilitas/services/report_service.dart';

const trackingPelaporUser = AppUser(
  uid: 'pelapor-1',
  nama: 'Rafi Andara',
  identityNumber: '241402095',
  email: 'rafi@students.usu.ac.id',
  subRole: 'mahasiswa',
  role: UserRole.pelapor,
);

const trackingSupporterUser = AppUser(
  uid: 'pelapor-2',
  nama: 'Pendukung Dua',
  identityNumber: '241402099',
  email: 'pendukung@students.usu.ac.id',
  subRole: 'mahasiswa',
  role: UserRole.pelapor,
);

const trackingAdminUser = AppUser(
  uid: 'admin-1',
  nama: 'Admin Fasilitas',
  identityNumber: '198001012010011001',
  email: 'admin@usu.ac.id',
  subRole: 'admin',
  role: UserRole.admin,
);

const trackingTeknisiUser = AppUser(
  uid: 'tek-1',
  nama: 'Teknisi Lapangan',
  identityNumber: '198801012010011002',
  email: 'teknisi@usu.ac.id',
  subRole: 'teknisi',
  role: UserRole.teknisi,
);

/// Valid 1x1 transparent PNG so `Image.memory` inside [ReportPhoto] decodes cleanly.
final Uint8List sampleTrackingPngBytes = Uint8List.fromList(const <int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

Report makeTrackingReport({
  String id = 'rep-1',
  String ticketNumber = 'TKT-20261204-AB12CD',
  String reporterUid = 'pelapor-1',
  String reporterName = 'Rafi Andara',
  ReportStatus status = ReportStatus.reported,
  String fotoSebelumUrl = '',
  String? fotoSesudahUrl,
  String? assignedTeknisiUid,
  String? assignedTeknisiNama,
  int upvotesCount = 1,
  List<String> supporterUids = const ['pelapor-1'],
  bool confirmedByReporter = false,
  DateTime? createdAt,
  DateTime? slaDeadline,
  DateTime? cancelledAt,
  DateTime? updatedAt,
}) {
  return Report(
    id: id,
    ticketNumber: ticketNumber,
    reporterUid: reporterUid,
    reporterName: reporterName,
    reporterSubRole: 'mahasiswa',
    locationId: 'loc-r101',
    kodeRuangan: 'QR-GDA-101',
    namaGedung: 'Gedung A',
    namaRuangan: 'Ruang 101',
    categoryId: 'cat_ac',
    namaObjek: 'AC & Pendingin Ruangan',
    prioritas: 'tinggi',
    prioritasRank: 2,
    targetSlaJam: 6,
    deskripsi: 'AC ruang kelas mati total dan meneteskan air.',
    fotoSebelumUrl: fotoSebelumUrl,
    fotoSesudahUrl: fotoSesudahUrl,
    status: status,
    assignedTeknisiUid: assignedTeknisiUid,
    assignedTeknisiNama: assignedTeknisiNama,
    upvotesCount: upvotesCount,
    supporterUids: supporterUids,
    confirmedByReporter: confirmedByReporter,
    createdAt: createdAt ?? DateTime(2026, 12, 4, 8, 30),
    slaDeadline: slaDeadline ?? DateTime(2026, 12, 4, 14, 30),
    cancelledAt: cancelledAt,
    updatedAt: updatedAt ?? DateTime(2026, 12, 4, 9, 15),
  );
}

class FakeTrackingRepository implements ReportRepository {
  FakeTrackingRepository({
    Report? initialReport,
    List<ReportLog> initialLogs = const [],
    ReportFeedback? initialFeedback,
    List<ReportChatMessage> initialMessages = const [],
    List<AppUser> initialTechnicians = const [],
    CampusLocation? initialLocation,
    this.reporterNameOverride,
  }) : report = initialReport,
       logs = initialLogs,
       feedback = initialFeedback,
       messages = initialMessages,
       technicians = initialTechnicians,
       location = initialLocation;

  Report? report;
  List<ReportLog> logs;
  ReportFeedback? feedback;
  List<ReportChatMessage> messages;
  List<AppUser> technicians;
  CampusLocation? location;
  String? reporterNameOverride;

  Stream<Report?>? reportStreamOverride;
  Stream<List<ReportLog>>? logsStreamOverride;
  Stream<ReportFeedback?>? feedbackStreamOverride;
  Stream<List<ReportChatMessage>>? chatStreamOverride;

  int watchReportCalls = 0;
  int watchLogsCalls = 0;
  int watchFeedbackCalls = 0;
  int watchChatCalls = 0;
  int getLocationByIdCalls = 0;

  final List<String> watchedReportIds = [];
  final List<String> watchedChatReportIds = [];
  final List<Map<String, dynamic>> submittedFeedbacks = [];
  final List<Map<String, dynamic>> sentMessages = [];
  final List<Map<String, String>> markedReadCalls = [];

  Object? submitFeedbackError;
  Completer<void>? submitFeedbackPending;

  Object? sendMessageError;
  Completer<void>? sendMessagePending;

  Object? markChatReadError;

  @override
  Stream<Report?> watchReport(String id) {
    watchReportCalls++;
    watchedReportIds.add(id);
    return reportStreamOverride ?? Stream.value(report);
  }

  @override
  Stream<List<ReportLog>> watchLogs(String reportId) {
    watchLogsCalls++;
    return logsStreamOverride ?? Stream.value(logs);
  }

  @override
  Stream<ReportFeedback?> watchReportFeedback(
    String reportId,
    String reporterUid,
  ) {
    watchFeedbackCalls++;
    return feedbackStreamOverride ?? Stream.value(feedback);
  }

  @override
  Future<void> submitReportFeedback({
    required String reportId,
    required String reporterUid,
    required int rating,
    String comment = '',
  }) async {
    if (submitFeedbackPending != null) {
      await submitFeedbackPending!.future;
    }
    if (submitFeedbackError != null) {
      throw submitFeedbackError!;
    }
    submittedFeedbacks.add({
      'reportId': reportId,
      'reporterUid': reporterUid,
      'rating': rating,
      'comment': comment,
    });
  }

  @override
  Stream<List<ReportChatMessage>> watchChatMessages(String reportId) {
    watchChatCalls++;
    watchedChatReportIds.add(reportId);
    return chatStreamOverride ?? Stream.value(messages);
  }

  @override
  Future<void> markChatRead({
    required String reportId,
    required String readerUid,
  }) async {
    if (markChatReadError != null) {
      throw markChatReadError!;
    }
    markedReadCalls.add({'reportId': reportId, 'readerUid': readerUid});
  }

  @override
  Future<void> sendChatMessage({
    required String reportId,
    required AppUser sender,
    required String text,
    String? photoRef,
  }) async {
    if (sendMessagePending != null) {
      await sendMessagePending!.future;
    }
    if (sendMessageError != null) {
      throw sendMessageError!;
    }
    sentMessages.add({
      'reportId': reportId,
      'senderUid': sender.uid,
      'text': text,
      'photoRef': photoRef,
    });
  }

  @override
  Future<CampusLocation?> getLocationById(String locationId) async {
    getLocationByIdCalls++;
    return location;
  }

  @override
  Future<String?> getReporterName(Report report) async {
    final inline = report.reporterName.trim();
    if (inline.isNotEmpty) return inline;
    return reporterNameOverride;
  }

  @override
  Future<List<AppUser>> listTeknisi() async => technicians;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeTrackingService implements ReportService {
  final List<Map<String, dynamic>> confirmCalls = [];
  final List<Map<String, dynamic>> cancelCalls = [];
  final List<
    ({
      String reportId,
      String actorUid,
      ReportStatus newStatus,
      String catatan,
      String? assignedTeknisiUid,
    })
  >
  statusUpdateCalls = [];

  Object? confirmError;
  Completer<void>? confirmPending;

  Object? cancelError;
  Completer<void>? cancelPending;

  @override
  Future<void> updateReportStatus({
    required String reportId,
    required String actorUid,
    required ReportStatus newStatus,
    required String catatan,
    String? assignedTeknisiUid,
    String? fotoSesudahUrl,
  }) async {
    statusUpdateCalls.add((
      reportId: reportId,
      actorUid: actorUid,
      newStatus: newStatus,
      catatan: catatan,
      assignedTeknisiUid: assignedTeknisiUid,
    ));
  }

  @override
  Future<void> confirmResolution(
    String reportId,
    String actorUid, {
    required bool diterima,
    String? catatan,
  }) async {
    if (confirmPending != null) {
      await confirmPending!.future;
    }
    if (confirmError != null) {
      throw confirmError!;
    }
    confirmCalls.add({
      'reportId': reportId,
      'actorUid': actorUid,
      'diterima': diterima,
      'catatan': catatan,
    });
  }

  @override
  Future<void> cancelUnverifiedReport({
    required String reportId,
    required String reporterUid,
    String? reason,
  }) async {
    if (cancelPending != null) {
      await cancelPending!.future;
    }
    if (cancelError != null) {
      throw cancelError!;
    }
    cancelCalls.add({
      'reportId': reportId,
      'reporterUid': reporterUid,
      'reason': reason,
    });
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeTrackingPhotoStore implements PhotoStore {
  String uploadResult = 'photo:chat-1';
  Object? uploadError;
  Completer<String>? uploadPending;
  final List<String> uploadedPaths = [];
  final List<String> loadedRefs = [];

  @override
  Future<String> uploadPhoto(
    File file, {
    String scope = 'report',
    String? reportId,
  }) async {
    uploadedPaths.add(file.path);
    if (uploadError != null) {
      throw uploadError!;
    }
    if (uploadPending != null) {
      return uploadPending!.future;
    }
    return uploadResult;
  }

  @override
  Future<String> uploadCompressedBytes(
    Uint8List bytes, {
    String scope = 'report',
    String? reportId,
  }) async {
    uploadedPaths.add('bytes:${bytes.length}');
    if (uploadError != null) {
      throw uploadError!;
    }
    if (uploadPending != null) {
      return uploadPending!.future;
    }
    return uploadResult;
  }

  @override
  void clearCache() {}

  @override
  Future<Uint8List> loadPhoto(String ref) async {
    loadedRefs.add(ref);
    return sampleTrackingPngBytes;
  }

  @override
  Future<Uint8List> compressForAnalysis(File file) => file.readAsBytes();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
