import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sifasilitas/services/ai_classifier_service.dart';

http.Response _geminiResponse(String text, {int statusCode = 200}) {
  return http.Response(
    jsonEncode({
      'candidates': [
        {
          'content': {
            'parts': [
              {'text': text},
            ],
          },
        },
      ],
    }),
    statusCode,
    headers: {'content-type': 'application/json'},
  );
}

void main() {
  test(
    'analisis foto mengirim gambar base64 dan mengembalikan draf visual',
    () async {
      Map<String, dynamic>? requestBody;
      final client = MockClient((request) async {
        requestBody = jsonDecode(request.body) as Map<String, dynamic>;
        return _geminiResponse(
          jsonEncode({
            'category_id': 'cat_lampu',
            'prioritas': 'darurat',
            'alasan': 'Kabel terbuka berisiko.',
            'deskripsi_draft': 'Kabel lampu terkelupas di dekat saklar.',
            'foto_sesuai': true,
            'catatan_foto': 'Foto jelas dan menunjukkan kelistrikan ruangan.',
          }),
        );
      });

      final result = await AiClassifierService(
        geminiApiKey: 'key',
        client: client,
      ).analyzePhoto(Uint8List.fromList([1, 2, 3]), currentDescription: '');

      final parts =
          ((requestBody!['contents'] as List).single as Map)['parts'] as List;
      final imagePart =
          parts.singleWhere((part) => (part as Map).containsKey('inline_data'))
              as Map;
      expect(
        (imagePart['inline_data'] as Map)['data'],
        base64Encode([1, 2, 3]),
      );
      expect(result.categoryId, 'cat_lampu');
      expect(result.prioritas, 'darurat');
      expect(
        result.draftDescription,
        'Kabel lampu terkelupas di dekat saklar.',
      );
      expect(result.photoSuitable, isTrue);
      expect(result.photoAssessment, contains('Foto jelas'));
    },
  );

  test(
    'alasan visual menjadi draf bila deskripsi_draft tidak dikirim',
    () async {
      final client = MockClient((_) async {
        return _geminiResponse(
          jsonEncode({
            'category_id': 'cat_lampu',
            'prioritas': 'tinggi',
            'alasan': 'Lampu ruang kelas tampak pecah.',
            'foto_sesuai': true,
          }),
        );
      });

      final result = await AiClassifierService(
        geminiApiKey: 'key',
        client: client,
      ).analyzePhoto(Uint8List.fromList([1, 2, 3]));

      expect(result.draftDescription, 'Lampu ruang kelas tampak pecah.');
    },
  );

  test('foto yang dinilai tidak sesuai tidak menjadi draf deskripsi', () async {
    final client = MockClient((_) async {
      return _geminiResponse(
        jsonEncode({
          'category_id': 'cat_lampu',
          'prioritas': 'rendah',
          'alasan': 'Foto tidak menunjukkan kerusakan fasilitas.',
          'foto_sesuai': false,
          'catatan_foto': 'Foto tidak relevan.',
        }),
      );
    });

    final result = await AiClassifierService(
      geminiApiKey: 'key',
      client: client,
    ).analyzePhoto(Uint8List.fromList([1, 2, 3]));

    expect(result.draftDescription, isNull);
  });

  test(
    'perbandingan foto mengembalikan indikator kesesuaian perbaikan',
    () async {
      final client = MockClient((_) async {
        return _geminiResponse(
          jsonEncode({
            'objek_sama': true,
            'tampak_diperbaiki': true,
            'ringkasan': 'Objek sama dan kondisi tampak sudah diperbaiki.',
          }),
        );
      });

      final result =
          await AiClassifierService(
            geminiApiKey: 'key',
            client: client,
          ).compareRepairPhotos(
            before: Uint8List.fromList([1]),
            after: Uint8List.fromList([2]),
          );

      expect(result?.sameFacility, isTrue);
      expect(result?.repaired, isTrue);
      expect(result?.summary, contains('sudah diperbaiki'));
    },
  );

  group('AiClassifierService - Jalur Gemini API', () {
    test(
      'mengirim header & payload yang benar serta mengembalikan JSON valid',
      () async {
        Uri? capturedUri;
        Map<String, String>? capturedHeaders;
        Map<String, dynamic>? capturedBody;

        final client = MockClient((request) async {
          capturedUri = request.url;
          capturedHeaders = request.headers;
          capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
          return _geminiResponse(
            jsonEncode({
              'category_id': 'cat_proyektor',
              'prioritas': 'tinggi',
              'alasan': 'Proyektor mati menghambat kegiatan perkuliahan.',
            }),
          );
        });

        final service = AiClassifierService(
          geminiApiKey: 'test-key-123',
          client: client,
        );

        final result = await service.classifyComplaint(
          'Proyektor di ruang A-101 tidak mau menyala.',
        );

        expect(
          capturedUri.toString(),
          'https://generativelanguage.googleapis.com/v1beta/models/${AiClassifierService.defaultModel}:generateContent',
        );
        expect(capturedHeaders?['x-goog-api-key'], 'test-key-123');
        expect(capturedHeaders?['content-type'], contains('application/json'));
        expect(capturedBody?['generationConfig'], {
          'responseMimeType': 'application/json',
        });

        expect(result.categoryId, 'cat_proyektor');
        expect(result.prioritas, 'tinggi');
        expect(
          result.alasanSingkat,
          'Proyektor mati menghambat kegiatan perkuliahan.',
        );
      },
    );

    test(
      'menormalisasi markdown code fence, spasi/kapital, dan prioritas Inggris',
      () async {
        final client = MockClient((_) async {
          return _geminiResponse(
            '```json\n'
            '{"category_id": " CAT_JARINGAN ", "prioritas": "HIGH", "alasan": "  Wi-Fi putus total.  "}\n'
            '```',
          );
        });

        final service = AiClassifierService(
          geminiApiKey: 'key',
          client: client,
        );
        final result = await service.classifyComplaint('Wi-Fi kelas mati');

        expect(result.categoryId, 'cat_jaringan');
        expect(result.prioritas, 'tinggi');
        expect(result.alasanSingkat, 'Wi-Fi putus total.');
      },
    );

    test(
      'menggunakan prioritas default kategori jika prioritas Gemini tidak dikenal',
      () async {
        final client = MockClient((_) async {
          return _geminiResponse(
            jsonEncode({
              'category_id': 'cat_toilet',
              'prioritas': 'tidak_valid',
              'alasan': '',
            }),
          );
        });

        final service = AiClassifierService(
          geminiApiKey: 'key',
          client: client,
        );
        final result = await service.classifyComplaint('Keran toilet rusak');

        expect(result.categoryId, 'cat_toilet');
        expect(result.prioritas, 'sedang');
        expect(result.alasanSingkat, isNotEmpty);
      },
    );

    test(
      'fallback ke heuristik lokal jika category_id dari Gemini tidak valid',
      () async {
        final client = MockClient((_) async {
          return _geminiResponse(
            jsonEncode({
              'category_id': 'cat_tidak_dikenal',
              'prioritas': 'rendah',
              'alasan': 'Ngawur',
            }),
          );
        });

        final service = AiClassifierService(
          geminiApiKey: 'key',
          client: client,
        );
        final result = await service.classifyComplaint(
          'AC ruang A-102 tidak dingin sama sekali',
        );

        expect(result.categoryId, 'cat_ac');
        expect(result.prioritas, 'tinggi');
      },
    );

    test(
      'fallback ke heuristik lokal jika HTTP 500, JSON rusak, candidates kosong, atau timeout',
      () async {
        final httpErrorClient = MockClient(
          (_) async => http.Response('Internal Server Error', 500),
        );
        final malformedClient = MockClient(
          (_) async => _geminiResponse('bukan json valid'),
        );
        final emptyCandidatesClient = MockClient(
          (_) async => http.Response(jsonEncode({'candidates': []}), 200),
        );
        final timeoutClient = MockClient((_) async {
          throw TimeoutException('request timed out');
        });

        for (final client in [
          httpErrorClient,
          malformedClient,
          emptyCandidatesClient,
          timeoutClient,
        ]) {
          final service = AiClassifierService(
            geminiApiKey: 'key',
            client: client,
          );
          final result = await service.classifyComplaint(
            'Stop kontak di lab mengeluarkan percikan api',
          );
          expect(result.categoryId, 'cat_lampu');
          expect(result.prioritas, 'darurat');
        }
      },
    );

    test(
      'tidak memanggil HTTP jika deskripsi kosong atau hanya spasi',
      () async {
        var requestCount = 0;
        final client = MockClient((_) async {
          requestCount++;
          return _geminiResponse('{}');
        });

        final service = AiClassifierService(
          geminiApiKey: 'key',
          client: client,
        );
        final result = await service.classifyComplaint('   \n\t  ');

        expect(requestCount, 0);
        expect(result.categoryId, 'cat_ruang_kelas');
        expect(result.prioritas, 'rendah');
      },
    );
  });

  group('AiClassifierService - Heuristik Lokal & Regresi Bug', () {
    const offlineService = AiClassifierService(geminiApiKey: '');

    test('mengklasifikasikan ke-6 kategori resmi secara akurat', () async {
      final cases = <String, ({String cat, String prio})>{
        'Lampu kelas kedip-kedip dan saklar panas': (
          cat: 'cat_lampu',
          prio: 'darurat',
        ),
        'AC tidak dingin, udara ruang kuliah sangat gerah': (
          cat: 'cat_ac',
          prio: 'tinggi',
        ),
        'Kabel HDMI proyektor tidak terdeteksi no signal': (
          cat: 'cat_proyektor',
          prio: 'tinggi',
        ),
        'Wi-Fi dan jaringan LAN di lab putus-putus': (
          cat: 'cat_jaringan',
          prio: 'tinggi',
        ),
        'Wastafel dan kloset toilet lantai 2 mampet': (
          cat: 'cat_toilet',
          prio: 'sedang',
        ),
        'Kursi patah dan papan tulis retak di kelas': (
          cat: 'cat_ruang_kelas',
          prio: 'rendah',
        ),
      };

      for (final entry in cases.entries) {
        final result = await offlineService.classifyComplaint(entry.key);
        expect(
          result.categoryId,
          entry.value.cat,
          reason: 'Gagal pada deskripsi: "${entry.key}"',
        );
        expect(
          result.prioritas,
          entry.value.prio,
          reason: 'Prioritas salah pada deskripsi: "${entry.key}"',
        );
        expect(result.alasanSingkat, isNotEmpty);
      }
    });

    test(
      'regresi bug contains("ac"): "kaca" dan "macet" tidak boleh masuk cat_ac',
      () async {
        final kaca = await offlineService.classifyComplaint(
          'Kaca jendela kelas pecah di lantai 2',
        );
        expect(kaca.categoryId, 'cat_ruang_kelas');
        expect(kaca.prioritas, 'rendah');

        final macet = await offlineService.classifyComplaint(
          'Pintu ruang kuliah macet susah dibuka',
        );
        expect(macet.categoryId, 'cat_ruang_kelas');
        expect(macet.prioritas, 'rendah');
      },
    );

    test(
      'regresi bug "bocor": "keran toilet bocor" masuk cat_toilet, "AC bocor" masuk cat_ac',
      () async {
        final toiletLeak = await offlineService.classifyComplaint(
          'Keran toilet bocor dan air terbuang terus',
        );
        expect(toiletLeak.categoryId, 'cat_toilet');

        final acLeak = await offlineService.classifyComplaint(
          'AC bocor menetes air ke meja dosen',
        );
        expect(acLeak.categoryId, 'cat_ac');
      },
    );

    test(
      'menaikkan prioritas menjadi darurat bila ada indikasi bahaya',
      () async {
        final acSmoke = await offlineService.classifyComplaint(
          'AC ruang A-101 keluar asap dan bau hangus',
        );
        expect(acSmoke.categoryId, 'cat_ac');
        expect(acSmoke.prioritas, 'darurat');

        final toiletFlood = await offlineService.classifyComplaint(
          'Toilet lantai 2 banjir meluap ke koridor kelas',
        );
        expect(toiletFlood.categoryId, 'cat_toilet');
        expect(toiletFlood.prioritas, 'darurat');
      },
    );

    test(
      'keluhan umum tanpa kata kunci jatuh aman ke cat_ruang_kelas',
      () async {
        final generic = await offlineService.classifyComplaint(
          'Mohon segera diperiksa kondisi ruangan',
        );
        expect(generic.categoryId, 'cat_ruang_kelas');
        expect(generic.prioritas, 'rendah');
      },
    );
  });
}
