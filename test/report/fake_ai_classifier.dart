import 'dart:async';
import 'dart:typed_data';

import 'package:sifasilitas/models/report_models.dart';
import 'package:sifasilitas/services/ai_classifier_service.dart';

/// Pengganti [AiClassifierService] untuk widget test (tanpa Gemini/HTTP).
///
/// Pasang lewat `Provider<AiClassifierService>.value(value: fake, ...)`.
class FakeAiClassifier implements AiClassifierService {
  /// Hasil default untuk setiap permintaan.
  DamageClassificationResult hasil = const DamageClassificationResult(
    categoryId: 'cat_proyektor',
    prioritas: 'tinggi',
    alasanSingkat: 'Proyektor dibutuhkan langsung untuk perkuliahan.',
  );

  /// Bila diisi, menggantikan [hasil] (mis. Completer untuk respons lambat,
  /// atau melempar exception).
  Future<DamageClassificationResult> Function(String deskripsi)? handler;
  Future<DamageClassificationResult> Function(
    Uint8List imageBytes,
    String? currentDescription,
  )?
  photoHandler;

  DamageClassificationResult? photoAnalysisResult;

  /// Semua deskripsi yang diklasifikasi, sesuai urutan.
  final List<String> permintaan = [];
  final List<String?> deskripsiFoto = [];

  @override
  Future<DamageClassificationResult> classifyComplaint(
    String deskripsi, {
    List<FacilityCategory>? availableCategories,
  }) {
    permintaan.add(deskripsi);
    final h = handler;
    if (h != null) return h(deskripsi);
    return Future.value(hasil);
  }

  @override
  Future<DamageClassificationResult> analyzePhoto(
    Uint8List imageBytes, {
    String? currentDescription,
    List<FacilityCategory>? availableCategories,
  }) async {
    deskripsiFoto.add(currentDescription);
    final custom = photoHandler;
    if (custom != null) {
      return custom(imageBytes, currentDescription);
    }
    return photoAnalysisResult ??
        DamageClassificationResult(
          categoryId: hasil.categoryId,
          prioritas: hasil.prioritas,
          alasanSingkat: hasil.alasanSingkat,
          draftDescription: hasil.draftDescription,
          photoSuitable: true,
          photoAssessment: 'Foto terlihat jelas.',
        );
  }

  @override
  Future<RepairPhotoVerificationResult> verifyRepairPhotos({
    required Uint8List before,
    required Uint8List after,
  }) async {
    final assessment = await compareRepairPhotos(before: before, after: after);
    return RepairPhotoVerificationResult(assessment: assessment);
  }

  @override
  Future<RepairPhotoAssessment?> compareRepairPhotos({
    required Uint8List before,
    required Uint8List after,
  }) async => const RepairPhotoAssessment(
    sameFacility: true,
    repaired: true,
    summary: 'Bukti perbaikan terlihat sesuai.',
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
