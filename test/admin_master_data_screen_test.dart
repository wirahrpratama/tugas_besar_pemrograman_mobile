import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sifasilitas/models/report_models.dart';
import 'package:sifasilitas/screens/home/admin_master_data_screen.dart';
import 'package:sifasilitas/services/report_repository.dart';

class _FakeMasterDataRepository implements ReportRepository {
  _FakeMasterDataRepository({
    this.locations = const [],
    this.categories = const [],
    this.locationsError,
    this.categoriesError,
  });

  final List<CampusLocation> locations;
  final List<FacilityCategory> categories;
  final Object? locationsError;
  final Object? categoriesError;

  final List<
    ({String kodeRuangan, String namaGedung, String namaRuangan, int lantai})
  >
  createdLocations = [];
  final List<({String namaObjek, String prioritasDefault, int targetSlaJam})>
  createdCategories = [];

  @override
  Stream<List<CampusLocation>> watchLocations() {
    if (locationsError != null) return Stream.error(locationsError!);
    return Stream.value(locations);
  }

  @override
  Stream<List<FacilityCategory>> watchCategories() {
    if (categoriesError != null) return Stream.error(categoriesError!);
    return Stream.value(categories);
  }

  @override
  Future<CampusLocation?> getLocationByQr(String kodeRuangan) async => null;

  @override
  Future<String> createLocation({
    required String kodeRuangan,
    required String namaGedung,
    required String namaRuangan,
    required int lantai,
  }) async {
    createdLocations.add((
      kodeRuangan: kodeRuangan,
      namaGedung: namaGedung,
      namaRuangan: namaRuangan,
      lantai: lantai,
    ));
    return 'loc-new-${createdLocations.length}';
  }

  @override
  Future<String> createCategory({
    required String namaObjek,
    required String prioritasDefault,
    required int targetSlaJam,
  }) async {
    createdCategories.add((
      namaObjek: namaObjek,
      prioritasDefault: prioritasDefault,
      targetSlaJam: targetSlaJam,
    ));
    return 'cat-new-${createdCategories.length}';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const admin = AppUser(
    uid: 'admin-1',
    nama: 'Admin Master',
    identityNumber: '0001',
    email: 'admin@usu.ac.id',
    subRole: 'admin',
    role: UserRole.admin,
  );

  testWidgets(
    'menampilkan tab Ruangan & Kategori serta memvalidasi form tambah',
    (tester) async {
      final repo = _FakeMasterDataRepository(
        locations: const [
          CampusLocation(
            id: 'loc_1',
            kodeRuangan: 'QR-GDA-101',
            namaGedung: 'Gedung A',
            namaRuangan: 'Ruang 101',
            lantai: 1,
          ),
        ],
        categories: const [
          FacilityCategory(
            id: 'cat_ac',
            namaObjek: 'AC & Pendingin',
            prioritasDefault: 'tinggi',
            targetSlaJam: 6,
          ),
        ],
      );

      await tester.pumpWidget(
        Provider<ReportRepository>.value(
          value: repo,
          child: const MaterialApp(home: AdminMasterDataScreen(user: admin)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ruang 101'), findsOneWidget);

      await tester.tap(find.text('Tambah ruangan'));
      await tester.pumpAndSettle();

      // Simpan dengan input kosong harus menampilkan pesan validasi.
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Wajib diisi.'), findsNWidgets(3));
      expect(repo.createdLocations, isEmpty);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Kode QR'),
        'qr-gdb-202',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama gedung'),
        'Gedung B',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama ruangan'),
        'Lab Jaringan 202',
      );
      await tester.enterText(find.widgetWithText(TextFormField, 'Lantai'), '2');
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();

      expect(repo.createdLocations, hasLength(1));
      expect(repo.createdLocations.first.kodeRuangan, 'QR-GDB-202');

      // Pindah ke tab Kategori dan uji validasi SLA serta simpan kategori baru.
      await tester.tap(find.text('Kategori'));
      await tester.pumpAndSettle();
      expect(find.text('AC & Pendingin'), findsOneWidget);

      await tester.tap(find.text('Tambah kategori'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Target SLA (jam)'),
        '0',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('SLA minimal 1 jam.'), findsOneWidget);
      expect(repo.createdCategories, isEmpty);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama fasilitas'),
        'Proyektor',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Target SLA (jam)'),
        '4',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();

      expect(repo.createdCategories, hasLength(1));
      expect(repo.createdCategories.first.namaObjek, 'Proyektor');
      expect(repo.createdCategories.first.targetSlaJam, 4);
    },
  );

  testWidgets(
    'menampilkan pesan error ramah saat stream ruangan atau kategori gagal',
    (tester) async {
      final repo = _FakeMasterDataRepository(
        locationsError: StateError('network'),
        categoriesError: StateError('network'),
      );

      await tester.pumpWidget(
        Provider<ReportRepository>.value(
          value: repo,
          child: const MaterialApp(home: AdminMasterDataScreen(user: admin)),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Daftar ruangan gagal dimuat. Periksa koneksi.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Kategori'));
      await tester.pumpAndSettle();

      expect(
        find.text('Daftar kategori gagal dimuat. Periksa koneksi.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'menolak lantai > 200 dan SLA > 720 serta menormalisasi prioritas kategori tak dikenal',
    (tester) async {
      final repo = _FakeMasterDataRepository(
        categories: const [
          FacilityCategory(
            id: 'cat_upper',
            namaObjek: 'Panel Listrik',
            prioritasDefault: 'TINGGI',
            targetSlaJam: 6,
          ),
          FacilityCategory(
            id: 'cat_bad',
            namaObjek: 'Mesin Fotokopi',
            prioritasDefault: 'unknown',
            targetSlaJam: 12,
          ),
        ],
      );

      await tester.pumpWidget(
        Provider<ReportRepository>.value(
          value: repo,
          child: const MaterialApp(home: AdminMasterDataScreen(user: admin)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tambah ruangan'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Kode QR'),
        'QR-LIMIT',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama gedung'),
        'Gedung Z',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama ruangan'),
        'Atap',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Lantai'),
        '201',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
      expect(
        find.text('Masukkan nomor lantai 0 sampai 200.'),
        findsOneWidget,
      );
      expect(repo.createdLocations, isEmpty);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Kategori'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tambah kategori'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama fasilitas'),
        'Lift',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Target SLA (jam)'),
        '721',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('SLA maksimal 720 jam.'), findsOneWidget);
      expect(repo.createdCategories, isEmpty);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Edit kategori').first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Tinggi'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Edit kategori').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Sedang'), findsOneWidget);
    },
  );
}
