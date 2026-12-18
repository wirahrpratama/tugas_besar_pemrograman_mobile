import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../models/report_models.dart';
import '../../services/ai_classifier_service.dart';
import '../../services/offline_report_queue.dart';
import '../../services/photo_store.dart';
import '../../services/report_repository.dart';
import '../../services/report_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/loading_button.dart';
import '../../widgets/section_header.dart';
import 'category_section.dart';
import 'create_report_widgets.dart';
import 'photo_picker_field.dart';
import 'report_draft_storage.dart';
import 'report_form_logic.dart';
import 'report_submitted_screen.dart';

export 'report_draft_storage.dart' show DraftPhotoFileSystem;

/// Layar form laporan: lokasi, foto, deskripsi, fasilitas + saran AI, lalu
/// kirim (upload foto → `submitReport`).
class CreateReportScreen extends StatefulWidget {
  const CreateReportScreen({
    super.key,
    required this.user,
    required this.location,
    this.initialCategoryId,
    this.draftDirectoryProvider,
    this.draftPhotoFileSystem,
  });

  final AppUser user;
  final CampusLocation location;
  final String? initialCategoryId;
  final Future<Directory> Function()? draftDirectoryProvider;
  final DraftPhotoFileSystem? draftPhotoFileSystem;

  @override
  State<CreateReportScreen> createState() => _CreateReportScreenState();
}

class _CreateReportScreenState extends State<CreateReportScreen> {
  final _formKey = GlobalKey<FormState>();

  /// Isi deskripsi tersimpan di controller milik State, jadi tidak hilang
  /// saat layar di-rebuild (rotasi, keyboard muncul, app ke background).
  final _deskripsi = TextEditingController();

  /// Pola pertemuan 09: error belum tampil sebelum submit pertama; setelah
  /// submit gagal, error diperbarui setiap kali pengguna mengetik.
  AutovalidateMode _autovalidateMode = AutovalidateMode.disabled;

  /// Bukan service tim, jadi tidak ada di `main.dart`: di app asli selalu
  /// `ImagePicker()`. Lookup nullable ke Provider hanya agar test bisa
  /// memasang picker palsu (lihat test/report/fake_image_picker.dart).
  late final ImagePicker _picker;

  /// Foto draf disalin ke direktori dokumen aplikasi agar tetap tersedia
  /// setelah aplikasi ditutup; diunggah saat kirim lewat PhotoStore.
  XFile? _foto;
  int _photoRevision = 0;

  /// True selama kamera/galeri terbuka; mencegah picker dibuka dua kali.
  bool _sedangMemilihFoto = false;
  bool _menganalisisFoto = false;
  bool? _fotoSesuai;
  String? _catatanAnalisisFoto;
  int _nomorAnalisisFoto = 0;
  Timer? _draftSaveTimer;
  bool _draftReady = false;
  bool _draftSaveErrorShown = false;

  /// Kunci ke FormField foto, untuk memberi tahu Form bahwa nilainya berubah
  /// (didChange) sehingga error foto ikut diperbarui seperti field teks.
  final _fotoFieldKey = GlobalKey<FormFieldState<XFile>>();

  // --- Kirim (langkah 8) ---

  /// Batas tunggu upload dan submit. Penting: saat offline, `set()` Firestore
  /// tidak gagal melainkan menunggu sampai online, jadi tanpa batas ini
  /// tombol bisa loading selamanya.
  static const _batasWaktu = Duration(seconds: 30);

  /// Submission state (slide 13): idle (false) / loading (true). Sukses =
  /// pindah layar; gagal = kembali false + SnackBar.
  bool _mengirim = false;
  bool _menyimpanAntrean = false;
  bool _kirimGagal = false;

  /// Teks tahap di bawah tombol: "Mengunggah foto…" / "Mengirim laporan…".
  String? _tahapKirim;

  /// Referensi `"photo:{id}"` hasil upload yang berhasil. Bila hanya
  /// `submitReport` yang gagal, percobaan berikutnya memakai ref ini (tidak
  /// upload ulang). Dikosongkan saat pelapor mengganti foto.
  String? _fotoRef;

  // --- Deskripsi & saran AI (langkah 7) ---

  /// Saat field deskripsi kehilangan fokus, saran kategori diminta otomatis.
  final _deskripsiFocus = FocusNode();
  final _deskripsiFieldKey = GlobalKey<FormFieldState<String>>();
  final _kategoriFieldKey = GlobalKey<FormFieldState<String>>();

  /// Master kategori. Didengarkan lewat StreamSubscription (bukan
  /// StreamBuilder) karena daftar ini juga dibutuhkan saat tombol Kirim
  /// ditekan, di luar builder. Subscription wajib di-cancel di dispose.
  StreamSubscription<List<FacilityCategory>>? _kategoriSub;
  List<FacilityCategory>? _kategoriList;
  bool _gagalMemuatKategori = false;

  DamageClassificationResult? _saran;
  String? _kategoriId;

  /// True setelah pelapor memilih kategori sendiri. Saran otomatis (saat
  /// fokus lepas) tidak lagi menimpa pilihannya; tombol "Minta saran" tetap
  /// menerapkan saran karena itu permintaan eksplisit.
  bool _kategoriDipilihManual = false;
  int _kategoriChangeNumber = 0;
  bool _initialDuplicateChecked = false;
  Report? _activeDuplicate;
  bool _checkingDuplicate = false;
  bool _supportingDuplicate = false;
  int _duplicateLookupNumber = 0;

  bool _memintaSaran = false;
  String? _pesanSaranGagal;

  /// Deskripsi terakhir yang dikirim ke classifier, agar fokus lepas tanpa
  /// perubahan teks tidak memanggil AI lagi.
  String? _teksTerakhirDiklasifikasi;

  /// Nomor permintaan terbaru; hasil permintaan lama yang datang terlambat
  /// diabaikan supaya tidak menimpa hasil yang lebih baru.
  int _nomorPermintaan = 0;

  late final ReportDraftStorage _draftStorage;

  @override
  void initState() {
    super.initState();
    _picker = context.read<ImagePicker?>() ?? ImagePicker();
    _draftStorage = ReportDraftStorage(
      userUid: widget.user.uid,
      locationId: widget.location.id,
      draftDirectoryProvider: widget.draftDirectoryProvider,
      fileSystem: widget.draftPhotoFileSystem,
    );
    _kategoriId = widget.initialCategoryId;
    _kategoriDipilihManual = widget.initialCategoryId != null;
    _deskripsiFocus.addListener(_onFokusDeskripsiBerubah);
    _deskripsi.addListener(_scheduleDraftSave);
    _muatKategori();
    unawaited(_restoreDraft());
  }

  @override
  void dispose() {
    _kategoriSub?.cancel();
    _draftSaveTimer?.cancel();
    _deskripsiFocus.dispose();
    _deskripsi.dispose();
    super.dispose();
  }

  void _muatKategori() {
    _kategoriSub?.cancel();
    _kategoriSub = context.read<ReportRepository>().watchCategories().listen(
      (list) {
        if (!mounted) return;
        setState(() {
          _kategoriList = list;
          _gagalMemuatKategori = false;
        });
        final initialCategoryId = widget.initialCategoryId;
        if (!_initialDuplicateChecked &&
            initialCategoryId != null &&
            _kategoriId == initialCategoryId &&
            list.any((category) => category.id == initialCategoryId)) {
          _initialDuplicateChecked = true;
          unawaited(_checkActiveDuplicate(initialCategoryId));
        }
        if (initialCategoryId == null ||
            !list.any((category) => category.id == initialCategoryId)) {
          return;
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final fieldState = _kategoriFieldKey.currentState;
          if (!mounted ||
              _kategoriId != initialCategoryId ||
              fieldState == null ||
              fieldState.value == initialCategoryId) {
            return;
          }
          fieldState.didChange(initialCategoryId);
        });
      },
      onError: (Object _) {
        if (!mounted) return;
        setState(() => _gagalMemuatKategori = true);
      },
    );
  }

  void _muatUlangKategori() {
    setState(() {
      _kategoriList = null;
      _gagalMemuatKategori = false;
    });
    _muatKategori();
  }

  /// Kategori terpilih yang benar-benar ada di master (null bila belum ada,
  /// masih memuat, atau id saran tidak ditemukan).
  FacilityCategory? get _kategoriTerpilih =>
      _kategoriList?.where((c) => c.id == _kategoriId).firstOrNull;

  void _onFokusDeskripsiBerubah() {
    if (_deskripsiFocus.hasFocus) return;
    final teks = _deskripsi.text.trim();
    if (validasiDeskripsi(teks) != null) return;
    if (teks == _teksTerakhirDiklasifikasi) return;
    unawaited(_mintaSaran(terapkan: !_kategoriDipilihManual));
  }

  void _tekanMintaSaran() {
    final foto = _foto;
    if (foto != null) {
      _nomorPermintaan++;
      _teksTerakhirDiklasifikasi = _deskripsi.text.trim();
      unawaited(_analisisFoto(foto, applySuggestions: true));
      return;
    }
    // Validasi field deskripsi saja: error tampil inline di field itu.
    if (!(_deskripsiFieldKey.currentState?.validate() ?? false)) return;
    unawaited(_mintaSaran(terapkan: true));
  }

  Future<void> _mintaSaran({required bool terapkan}) async {
    // Ambil service SEBELUM await (context belum tentu masih terpasang).
    final ai = context.read<AiClassifierService>();
    final teks = _deskripsi.text.trim();
    final nomor = ++_nomorPermintaan;
    _teksTerakhirDiklasifikasi = teks;
    setState(() {
      _memintaSaran = true;
      _pesanSaranGagal = null;
    });

    DamageClassificationResult? hasil;
    try {
      // Service sudah jatuh ke heuristik offline bila Gemini gagal, jadi
      // exception di sini seharusnya jarang; tetap ditangani.
      hasil = await ai.classifyComplaint(
        teks,
        availableCategories: _kategoriList,
      );
    } catch (_) {
      hasil = null;
    }
    if (!mounted || nomor != _nomorPermintaan) return;

    setState(() {
      _memintaSaran = false;
      if (hasil == null) {
        _pesanSaranGagal =
            'Saran AI tidak tersedia. Pilih fasilitas secara manual.';
        _teksTerakhirDiklasifikasi = null;
        return;
      }
      _saran = hasil;
      if (terapkan) {
        _kategoriId = hasil.categoryId;
        _kategoriDipilihManual = false;
      }
    });
    if (hasil != null && terapkan) {
      final validSuggested =
          _kategoriList?.any((c) => c.id == hasil!.categoryId) ?? false;
      unawaited(
        _checkActiveDuplicate(validSuggested ? hasil.categoryId : null),
      );
      _scheduleDraftSave();
    }
    // Bila error "Pilih kategori" sudah tampil (submit gagal sebelumnya),
    // perbarui setelah frame ini, saat dropdown sudah memakai nilai saran.
    if (terapkan && _autovalidateMode != AutovalidateMode.disabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _kategoriFieldKey.currentState?.validate();
      });
    }
  }

  void _onKategoriChanged(String? id) {
    _kategoriChangeNumber++;
    setState(() {
      _kategoriId = id;
      _kategoriDipilihManual = true;
      _kirimGagal = false;
    });
    unawaited(_checkActiveDuplicate(id));
    _scheduleDraftSave();
  }

  Future<void> _checkActiveDuplicate(String? categoryId) async {
    final request = ++_duplicateLookupNumber;
    if (categoryId == null) {
      if (mounted) {
        setState(() {
          _activeDuplicate = null;
          _checkingDuplicate = false;
        });
      }
      return;
    }
    final repository = context.read<ReportRepository>();
    setState(() {
      _checkingDuplicate = true;
      _activeDuplicate = null;
    });
    try {
      final report = await repository
          .getActiveReport(widget.location.id, categoryId)
          .timeout(const Duration(seconds: 20));
      if (!mounted || request != _duplicateLookupNumber) return;
      setState(() {
        _activeDuplicate = report;
        _checkingDuplicate = false;
      });
    } catch (_) {
      if (!mounted || request != _duplicateLookupNumber) return;
      setState(() {
        _checkingDuplicate = false;
        _activeDuplicate = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Tiket aktif belum dapat diperiksa. Anda tetap bisa mengirim laporan.',
          ),
        ),
      );
    }
  }

  Future<void> _supportActiveDuplicate() async {
    final report = _activeDuplicate;
    final category = _kategoriTerpilih;
    if (report == null || category == null || _supportingDuplicate) return;
    final service = context.read<ReportService>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _supportingDuplicate = true);
    try {
      final result = await service
          .addSupport(reportId: report.id, reporter: widget.user)
          .timeout(_batasWaktu);
      if (!mounted) return;
      unawaited(
        navigator.pushReplacement(
          MaterialPageRoute(
            builder: (_) => ReportSubmittedScreen(
              result: result,
              user: widget.user,
              location: widget.location,
              category: category,
              prioritas: report.prioritas,
            ),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _supportingDuplicate = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(
              error,
              fallback: 'Dukungan gagal ditambahkan.',
            ),
          ),
        ),
      );
    }
  }

  bool get _adaIsian =>
      _foto != null ||
      _deskripsi.text.trim().isNotEmpty ||
      (_kategoriId != null && _kategoriId != widget.initialCategoryId);

  Future<void> _restoreDraft() async {
    try {
      final restored = await _draftStorage.restoreDraft();
      if (restored == null) {
        _draftReady = true;
        return;
      }
      if (!mounted) return;

      setState(() {
        _deskripsi.text = restored.description;
        _foto = restored.photo;
        if (restored.photo != null) _photoRevision++;
        _kategoriId = widget.initialCategoryId ?? restored.categoryId;
      });
      _draftReady = true;
      final restoredCategoryId = _kategoriId;
      if (restoredCategoryId != null &&
          restoredCategoryId != widget.initialCategoryId) {
        unawaited(_checkActiveDuplicate(restoredCategoryId));
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (restored.photo != null) {
          _fotoFieldKey.currentState?.didChange(restored.photo);
        }
        if (_kategoriId != null) {
          _kategoriFieldKey.currentState?.didChange(_kategoriId);
        }
      });
      if (restored.description.isNotEmpty ||
          restored.photo != null ||
          restored.categoryId != null) {
        final message = restored.missingPhoto
            ? 'Draf dipulihkan. Tambahkan kembali foto yang tersimpan di draf.'
            : 'Draf laporan sebelumnya berhasil dipulihkan.';
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(message)));
          }
        });
      }
    } catch (_) {
      _draftReady = true;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Draf sebelumnya tidak dapat dipulihkan. Isian baru tetap bisa disimpan.',
            ),
          ),
        );
      }
    }
  }

  void _scheduleDraftSave() {
    if (!_draftReady || _mengirim) return;
    _draftSaveTimer?.cancel();
    _draftSaveTimer = Timer(
      const Duration(milliseconds: 450),
      () => unawaited(_saveDraftNow().then<void>((_) {})),
    );
  }

  Future<({bool saved, String? photoPath})> _saveDraftNow({
    bool ignoreBusy = false,
  }) async {
    if (!_draftReady || (!ignoreBusy && (_mengirim || _menyimpanAntrean))) {
      return (saved: false, photoPath: _foto?.path);
    }
    try {
      if (!_adaIsian) {
        await _draftStorage.clearDraftPrefs();
        await _draftStorage.deleteDraftPhoto(currentPhotoPath: _foto?.path);
        return (saved: true, photoPath: null);
      }
      final photoPath = _foto == null
          ? null
          : (await _draftStorage.persistDraftPhoto(
              _foto!,
              previousPhotoPath: _foto?.path,
              photoRevision: _photoRevision,
            )).path;
      await _draftStorage.saveDraftJson(
        description: _deskripsi.text,
        categoryId: _kategoriId,
        photoPath: photoPath,
      );
      _draftSaveErrorShown = false;
      return (saved: true, photoPath: photoPath);
    } catch (_) {
      if (mounted && !_draftSaveErrorShown) {
        _draftSaveErrorShown = true;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Draf gagal disimpan di perangkat ini.'),
          ),
        );
      }
      return (saved: false, photoPath: _foto?.path);
    }
  }

  Future<void> _pilihFoto(ImageSource source) async {
    if (_sedangMemilihFoto) return;
    setState(() => _sedangMemilihFoto = true);

    XFile? hasil;
    String? pesanError;
    try {
      // Tanpa imageQuality/maxWidth: layar tidak mengompres, PhotoStore yang
      // mengompres saat upload. requestFullMetadata: false menghindari izin
      // Photo Library tambahan di iOS (metadata EXIF tidak kita pakai).
      hasil = await _picker.pickImage(
        source: source,
        requestFullMetadata: false,
      );
    } on PlatformException catch (e) {
      pesanError = pesanGagalAmbilFoto(e.code, source);
    } catch (_) {
      pesanError = pesanGagalAmbilFoto('', source);
    }
    if (!mounted) return;
    if (hasil != null) {
      try {
        final persisted = await _draftStorage.persistDraftPhoto(
          hasil,
          forceNewFile: true,
          previousPhotoPath: _foto?.path,
          photoRevision: _photoRevision,
        );
        hasil = XFile(persisted.path);
        await FileImage(File(hasil.path)).evict();
      } catch (_) {
        pesanError =
            'Foto dipilih, tetapi salinan draf tidak dapat disimpan. '
            'Foto tetap bisa dikirim selama form ini terbuka.';
      }
    }
    if (!mounted) return;

    // hasil null = pengguna membatalkan: foto lama tetap dipakai.
    setState(() {
      _sedangMemilihFoto = false;
      if (hasil != null) {
        _foto = hasil;
        _photoRevision++;
        _fotoRef = null; // foto baru harus diunggah ulang
        _kirimGagal = false;
        _nomorPermintaan++;
        _memintaSaran = false;
      }
    });
    if (hasil != null) {
      _fotoFieldKey.currentState?.didChange(hasil);
      _scheduleDraftSave();
      unawaited(_analisisFoto(hasil));
    }
    if (pesanError != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(pesanError)));
    }
  }

  Future<void> _analisisFoto(
    XFile foto, {
    bool applySuggestions = false,
  }) async {
    final request = ++_nomorAnalisisFoto;
    final ai = context.read<AiClassifierService>();
    final photoStore = context.read<PhotoStore>();
    final descriptionAtRequest = _deskripsi.text.trim();
    final categoryChangeAtRequest = _kategoriChangeNumber;
    setState(() {
      _menganalisisFoto = true;
      _fotoSesuai = null;
      _catatanAnalisisFoto = null;
      if (applySuggestions) {
        _memintaSaran = true;
        _pesanSaranGagal = null;
      }
    });

    DamageClassificationResult? result;
    String? analysisError;
    try {
      final bytes = await photoStore.compressForAnalysis(File(foto.path));
      result = await ai.analyzePhoto(
        bytes,
        currentDescription: descriptionAtRequest,
        availableCategories: _kategoriList,
      );
    } catch (_) {
      analysisError =
          'Foto belum tervalidasi AI. Pastikan gambar jelas dan menunjukkan fasilitas kampus.';
    }
    if (!mounted || request != _nomorAnalisisFoto || _foto?.path != foto.path) {
      return;
    }

    final analyzedResult = result;
    String? categoryToCheck;
    setState(() {
      _menganalisisFoto = false;
      _memintaSaran = false;
      _fotoSesuai = analyzedResult?.photoSuitable;
      _catatanAnalisisFoto =
          analyzedResult?.photoAssessment ??
          analysisError ??
          analyzedResult?.visionError ??
          (analyzedResult?.photoSuitable == true
              ? 'Foto terlihat sesuai.'
              : 'AI vision tidak tersedia. Pastikan gambar jelas dan menunjukkan fasilitas kampus.');
      if (analyzedResult != null) {
        _saran = analyzedResult;
        final hasVisionResult =
            analyzedResult.draftDescription?.trim().isNotEmpty == true ||
            analyzedResult.photoSuitable != null ||
            analyzedResult.photoAssessment != null;
        if (applySuggestions && !hasVisionResult) {
          _pesanSaranGagal =
              analyzedResult.visionError ??
              'Analisis foto tidak tersedia. Periksa koneksi dan API key Gemini.';
        } else if (analyzedResult.photoSuitable == false) {
          if (applySuggestions) {
            _pesanSaranGagal =
                'Foto dinilai tidak sesuai. Ambil foto fasilitas yang rusak.';
          }
        } else {
          final draft = analyzedResult.draftDescription?.trim();
          final descriptionUnchanged =
              _deskripsi.text.trim() == descriptionAtRequest;
          if (draft != null &&
              draft.isNotEmpty &&
              (applySuggestions
                  ? descriptionUnchanged
                  : _deskripsi.text.trim().isEmpty)) {
            _deskripsi.text = draft;
          } else if (applySuggestions &&
              draft != null &&
              draft.isNotEmpty &&
              !descriptionUnchanged) {
            _pesanSaranGagal =
                'Deskripsi berubah saat analisis; teks terbaru dipertahankan.';
          }

          final canApplyCategory =
              categoryChangeAtRequest == _kategoriChangeNumber &&
              (applySuggestions || !_kategoriDipilihManual);
          if (canApplyCategory &&
              (_kategoriList?.any(
                    (category) => category.id == analyzedResult.categoryId,
                  ) ??
                  false)) {
            _kategoriId = analyzedResult.categoryId;
            _kategoriFieldKey.currentState?.didChange(
              analyzedResult.categoryId,
            );
            _kategoriDipilihManual = false;
            categoryToCheck = analyzedResult.categoryId;
          } else if (applySuggestions &&
              categoryChangeAtRequest != _kategoriChangeNumber) {
            _pesanSaranGagal =
                'Pilihan fasilitas berubah saat analisis; pilihan terbaru dipertahankan.';
          }
        }
        _teksTerakhirDiklasifikasi = _deskripsi.text.trim();
      } else if (applySuggestions) {
        _pesanSaranGagal =
            'Saran dari foto tidak tersedia. Coba lagi atau pilih manual.';
      }
    });
    if (categoryToCheck != null) {
      unawaited(_checkActiveDuplicate(categoryToCheck));
    }
    _scheduleDraftSave();
  }

  Future<void> _kirim() async {
    if (_mengirim || _menyimpanAntrean) return; // cegah submit ganda (slide 26)
    // Tutup keyboard supaya pesan error dan tombol tidak tertutup.
    FocusScope.of(context).unfocus();
    final kategori = _kategoriTerpilih;
    final foto = _foto;
    if (!_formKey.currentState!.validate() ||
        kategori == null ||
        foto == null) {
      setState(() => _autovalidateMode = AutovalidateMode.onUserInteraction);
      return;
    }
    if (_fotoSesuai == false) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _catatanAnalisisFoto ??
                'Foto tidak terlihat relevan atau cukup jelas. Ambil ulang foto fasilitas yang rusak.',
          ),
        ),
      );
      return;
    }

    // Ambil semua yang butuh context SEBELUM await pertama.
    final photoStore = context.read<PhotoStore>();
    final reportService = context.read<ReportService>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    setState(() {
      _mengirim = true;
      _kirimGagal = false;
      _tahapKirim = 'Mengunggah foto…';
    });

    var saatUpload = true;
    var draftTersimpan = false;
    try {
      _draftSaveTimer?.cancel();
      final draftResult = await _saveDraftNow(ignoreBusy: true);
      draftTersimpan = draftResult.saved;
      if (!mounted) return;

      var ref = _fotoRef;
      if (ref == null) {
        // Kompresi otomatis di dalam uploadPhoto; layar tidak mengompres.
        ref = await photoStore
            .uploadPhoto(File(draftResult.photoPath ?? foto.path))
            .timeout(_batasWaktu);
        _fotoRef = ref;
      }
      saatUpload = false;
      if (!mounted) return;
      setState(() => _tahapKirim = 'Mengirim laporan…');

      final hasil = await reportService
          .submitReport(
            reporter: widget.user,
            location: widget.location,
            category: kategori,
            deskripsi: _deskripsi.text.trim(),
            fotoSebelumUrl: ref,
            aiSuggestedPriority: prioritasUntukDikirim(_saran, kategori.id),
          )
          .timeout(_batasWaktu);
      if (!mounted) return;

      _draftSaveTimer?.cancel();
      try {
        await _draftStorage.clearDraftPrefs();
        await _draftStorage.deleteDraftPhoto(currentPhotoPath: _foto?.path);
      } catch (_) {
        if (mounted) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text(
                'Laporan terkirim, tetapi draf lokal belum dapat dihapus.',
              ),
            ),
          );
        }
      }
      if (!mounted) return;

      // pushReplacement: form dikeluarkan dari tumpukan, jadi back dari layar
      // hasil tidak kembali ke form yang sudah terkirim.
      unawaited(
        navigator.pushReplacement(
          MaterialPageRoute(
            builder: (_) => ReportSubmittedScreen(
              result: hasil,
              user: widget.user,
              location: widget.location,
              category: kategori,
              prioritas: prioritasTampil(_saran, kategori).prioritas,
            ),
          ),
        ),
      );
    } catch (e) {
      // Sengaja menangkap semua (bukan hanya Exception): uploadPhoto juga
      // melempar StateError/ArgumentError. Detail teknis tidak ditampilkan.
      if (!mounted) return;
      setState(() {
        _mengirim = false;
        _kirimGagal = true;
        _tahapKirim = null;
      });
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              pesanGagalKirim(
                e,
                saatUpload: saatUpload,
                draftTersimpan: draftTersimpan,
              ),
            ),
            // SnackBar muncul di bawah dan menutupi tombol Kirim selama
            // beberapa detik, jadi aksi coba lagi disediakan di sini.
            action: SnackBarAction(label: 'Coba lagi', onPressed: _kirim),
          ),
        );
    }
  }

  Future<void> _simpanKeAntreanOffline() async {
    if (_mengirim || _menyimpanAntrean) return;
    FocusScope.of(context).unfocus();
    final foto = _foto;
    final kategori = _kategoriTerpilih;
    if (!_formKey.currentState!.validate() ||
        foto == null ||
        kategori == null) {
      setState(() => _autovalidateMode = AutovalidateMode.onUserInteraction);
      return;
    }
    if (_fotoSesuai == false) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _catatanAnalisisFoto ??
                'Foto tidak terlihat relevan atau cukup jelas. Ambil ulang foto fasilitas yang rusak.',
          ),
        ),
      );
      return;
    }
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _menyimpanAntrean = true);
    try {
      _draftSaveTimer?.cancel();
      final draftResult = await _saveDraftNow(ignoreBusy: true);
      final item = QueuedReport(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        location: widget.location,
        category: kategori,
        deskripsi: _deskripsi.text.trim(),
        fotoPath: draftResult.photoPath ?? foto.path,
        aiSuggestedPriority: prioritasUntukDikirim(_saran, kategori.id),
        uploadedPhotoRef: _fotoRef,
        createdAt: DateTime.now(),
      );
      await const OfflineReportQueue().enqueue(widget.user.uid, item);
      try {
        await _draftStorage.clearDraftPrefs();
      } catch (_) {
        // Draf tetap aman jika gagal dihapus.
      }
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Laporan disimpan ke antrean offline. Akan dikirim saat koneksi tersedia.',
            ),
          ),
        );
      navigator.pop(false);
    } catch (e) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                e,
                fallback: 'Gagal menyimpan ke antrean offline. Coba lagi.',
              ),
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _menyimpanAntrean = false);
    }
  }

  /// Dipanggil [PopScope] setiap kali layar akan ditutup: tombol back
  /// sistem, [AppBackButton], atau tombol "Ubah" lokasi.
  Future<void> _onPop(bool didPop, Object? result) async {
    // Selama mengirim, back diabaikan: bila layar ditutup, laporan tetap
    // terkirim di belakang tanpa pelapor melihat hasilnya.
    if (didPop || _mengirim || _menyimpanAntrean) return;
    final keluar = !_adaIsian || await _konfirmasiBuang();
    if (!keluar || !mounted) return;
    if (_adaIsian) await _saveDraftNow();
    if (!mounted) return;
    // pop(true) menandakan pengguna keluar lewat Back/Ubah lokasi (bukan
    // submit), agar pemanggil jalur manual bisa membuka ulang pemilih lokasi.
    Navigator.of(context).pop(true);
  }

  Future<bool> _konfirmasiBuang() async {
    final buang = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Simpan draf dan keluar?'),
        content: const Text(
          'Isian laporan akan disimpan di perangkat ini agar bisa dilanjutkan nanti.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Lanjut mengisi'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Simpan & keluar'),
          ),
        ],
      ),
    );
    return buang ?? false;
  }

  @override
  Widget build(BuildContext context) {
    // canPop: false = setiap upaya menutup layar lewat _onPop dulu, yang
    // memutuskan perlu konfirmasi atau tidak. Konsekuensi: gesture geser
    // kembali iOS dan animasi predictive back Android tidak aktif di sini.
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: _onPop,
      child: Scaffold(
        appBar: AppTopBar(
          title: 'Buat laporan',
          profileUid: widget.user.uid,
          userName: widget.user.nama,
          photoUrl: widget.user.photoUrl,
        ),
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AppBackHeader(),
              Expanded(
                // SingleChildScrollView + Column, BUKAN ListView: ListView
                // hanya membangun item yang terlihat, jadi field yang belum
                // di-scroll tidak terdaftar di Form dan lolos dari validate().
                child: SingleChildScrollView(
                  padding: AppSpacing.paddingAllLg,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: Form(
                    key: _formKey,
                    autovalidateMode: _autovalidateMode,
                    // Selama mengirim, seluruh form dikunci dari sentuhan.
                    // Bukan dengan menonaktifkan tiap field: dropdown yang
                    // nonaktif menyembunyikan nilainya (menampilkan
                    // disabledHint), padahal pelapor perlu tetap melihatnya.
                    child: AbsorbPointer(
                      absorbing: _mengirim || _menyimpanAntrean,
                      child: _CreateReportFormBody(
                        location: widget.location,
                        userUid: widget.user.uid,
                        foto: _foto,
                        fotoFieldKey: _fotoFieldKey,
                        photoRevision: _photoRevision,
                        sedangMemilihFoto: _sedangMemilihFoto,
                        validateFoto: () => validasiFoto(_foto),
                        onPilihFoto: _pilihFoto,
                        menganalisisFoto: _menganalisisFoto,
                        fotoSesuai: _fotoSesuai,
                        catatanAnalisisFoto: _catatanAnalisisFoto,
                        deskripsiFieldKey: _deskripsiFieldKey,
                        deskripsiController: _deskripsi,
                        deskripsiFocus: _deskripsiFocus,
                        mengirim: _mengirim,
                        kirimGagal: _kirimGagal,
                        onDeskripsiChanged: () {
                          if (_kirimGagal) {
                            setState(() => _kirimGagal = false);
                          }
                        },
                        kategoriFieldKey: _kategoriFieldKey,
                        kategoriList: _kategoriList,
                        gagalMemuatKategori: _gagalMemuatKategori,
                        onMuatUlangKategori: _muatUlangKategori,
                        kategoriTerpilihId: _kategoriTerpilih?.id,
                        onKategoriChanged: _onKategoriChanged,
                        saran: _saran,
                        memintaSaran: _memintaSaran,
                        pesanSaranGagal: _pesanSaranGagal,
                        onMintaSaran: _tekanMintaSaran,
                        checkingDuplicate: _checkingDuplicate,
                        activeDuplicate: _activeDuplicate,
                        supportingDuplicate: _supportingDuplicate,
                        onSupportDuplicate: _supportActiveDuplicate,
                        tahapKirim: _tahapKirim,
                        menyimpanAntrean: _menyimpanAntrean,
                        onKirim: _kirim,
                        onSimpanAntrean: _simpanKeAntreanOffline,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreateReportFormBody extends StatelessWidget {
  const _CreateReportFormBody({
    required this.location,
    required this.userUid,
    required this.foto,
    required this.fotoFieldKey,
    required this.photoRevision,
    required this.sedangMemilihFoto,
    required this.validateFoto,
    required this.onPilihFoto,
    required this.menganalisisFoto,
    required this.fotoSesuai,
    required this.catatanAnalisisFoto,
    required this.deskripsiFieldKey,
    required this.deskripsiController,
    required this.deskripsiFocus,
    required this.mengirim,
    required this.kirimGagal,
    required this.onDeskripsiChanged,
    required this.kategoriFieldKey,
    required this.kategoriList,
    required this.gagalMemuatKategori,
    required this.onMuatUlangKategori,
    required this.kategoriTerpilihId,
    required this.onKategoriChanged,
    required this.saran,
    required this.memintaSaran,
    required this.pesanSaranGagal,
    required this.onMintaSaran,
    required this.checkingDuplicate,
    required this.activeDuplicate,
    required this.supportingDuplicate,
    required this.onSupportDuplicate,
    required this.tahapKirim,
    required this.menyimpanAntrean,
    required this.onKirim,
    required this.onSimpanAntrean,
  });

  final CampusLocation location;
  final String userUid;
  final XFile? foto;
  final GlobalKey<FormFieldState<XFile>> fotoFieldKey;
  final int photoRevision;
  final bool sedangMemilihFoto;
  final String? Function() validateFoto;
  final ValueChanged<ImageSource> onPilihFoto;
  final bool menganalisisFoto;
  final bool? fotoSesuai;
  final String? catatanAnalisisFoto;
  final GlobalKey<FormFieldState<String>> deskripsiFieldKey;
  final TextEditingController deskripsiController;
  final FocusNode deskripsiFocus;
  final bool mengirim;
  final bool kirimGagal;
  final VoidCallback onDeskripsiChanged;
  final GlobalKey<FormFieldState<String>> kategoriFieldKey;
  final List<FacilityCategory>? kategoriList;
  final bool gagalMemuatKategori;
  final VoidCallback onMuatUlangKategori;
  final String? kategoriTerpilihId;
  final ValueChanged<String?> onKategoriChanged;
  final DamageClassificationResult? saran;
  final bool memintaSaran;
  final String? pesanSaranGagal;
  final VoidCallback onMintaSaran;
  final bool checkingDuplicate;
  final Report? activeDuplicate;
  final bool supportingDuplicate;
  final VoidCallback onSupportDuplicate;
  final String? tahapKirim;
  final bool menyimpanAntrean;
  final VoidCallback onKirim;
  final VoidCallback onSimpanAntrean;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader.compact(
          icon: Icons.place_outlined,
          title: 'Lokasi',
        ),
        CreateReportLocationCard(
          location: location,
          // maybePop agar tetap lewat konfirmasi di _onPop.
          onChange: () => Navigator.of(context).maybePop(),
        ),
        const SizedBox(height: AppSpacing.xl),
        _CreateReportPhotoSection(
          foto: foto,
          fotoFieldKey: fotoFieldKey,
          photoRevision: photoRevision,
          sedangMemilihFoto: sedangMemilihFoto,
          validateFoto: validateFoto,
          onPilihFoto: onPilihFoto,
          menganalisisFoto: menganalisisFoto,
          fotoSesuai: fotoSesuai,
          catatanAnalisisFoto: catatanAnalisisFoto,
        ),
        const SizedBox(height: AppSpacing.xl),
        _CreateReportDescriptionSection(
          deskripsiFieldKey: deskripsiFieldKey,
          controller: deskripsiController,
          focusNode: deskripsiFocus,
          mengirim: mengirim,
          onChanged: onDeskripsiChanged,
        ),
        const SizedBox(height: AppSpacing.xl),
        const SectionHeader.compact(
          icon: Icons.category_outlined,
          title: 'Fasilitas & prioritas',
        ),
        CategorySection(
          fieldKey: kategoriFieldKey,
          hasPhoto: foto != null,
          kategoriList: kategoriList,
          gagalMemuatKategori: gagalMemuatKategori,
          onMuatUlangKategori: onMuatUlangKategori,
          kategoriId: kategoriTerpilihId,
          onKategoriChanged: onKategoriChanged,
          saran: saran,
          memintaSaran: memintaSaran,
          pesanSaranGagal: pesanSaranGagal,
          onMintaSaran: onMintaSaran,
        ),
        _CreateReportSubmitSection(
          userUid: userUid,
          checkingDuplicate: checkingDuplicate,
          activeDuplicate: activeDuplicate,
          supportingDuplicate: supportingDuplicate,
          onSupportDuplicate: onSupportDuplicate,
          mengirim: mengirim,
          kirimGagal: kirimGagal,
          tahapKirim: tahapKirim,
          menyimpanAntrean: menyimpanAntrean,
          onKirim: onKirim,
          onSimpanAntrean: onSimpanAntrean,
        ),
      ],
    );
  }
}

class _CreateReportPhotoSection extends StatelessWidget {
  const _CreateReportPhotoSection({
    required this.foto,
    required this.fotoFieldKey,
    required this.photoRevision,
    required this.sedangMemilihFoto,
    required this.validateFoto,
    required this.onPilihFoto,
    required this.menganalisisFoto,
    required this.fotoSesuai,
    required this.catatanAnalisisFoto,
  });

  final XFile? foto;
  final GlobalKey<FormFieldState<XFile>> fotoFieldKey;
  final int photoRevision;
  final bool sedangMemilihFoto;
  final String? Function() validateFoto;
  final ValueChanged<ImageSource> onPilihFoto;
  final bool menganalisisFoto;
  final bool? fotoSesuai;
  final String? catatanAnalisisFoto;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader.compact(
          icon: Icons.photo_camera_outlined,
          title: 'Foto kerusakan',
        ),
        // FormField agar foto ikut validate() dan AutovalidateMode yang sama
        // dengan deskripsi. Nilai sebenarnya tetap _foto di State.
        FormField<XFile>(
          key: fotoFieldKey,
          validator: (_) => validateFoto(),
          builder: (field) => PhotoPickerField(
            foto: foto,
            previewRevision: photoRevision,
            busy: sedangMemilihFoto,
            errorText: field.errorText,
            onPick: onPilihFoto,
          ),
        ),
        if (menganalisisFoto ||
            catatanAnalisisFoto != null ||
            fotoSesuai == false) ...[
          const SizedBox(height: AppSpacing.sm),
          PhotoAnalysisNotice(
            analyzing: menganalisisFoto,
            photoSuitable: fotoSesuai,
            note: catatanAnalisisFoto,
          ),
        ],
      ],
    );
  }
}

class _CreateReportDescriptionSection extends StatelessWidget {
  const _CreateReportDescriptionSection({
    required this.deskripsiFieldKey,
    required this.controller,
    required this.focusNode,
    required this.mengirim,
    required this.onChanged,
  });

  final GlobalKey<FormFieldState<String>> deskripsiFieldKey;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool mengirim;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader.compact(
          icon: Icons.notes_outlined,
          title: 'Deskripsi kerusakan',
        ),
        TextFormField(
          key: deskripsiFieldKey,
          controller: controller,
          focusNode: focusNode,
          readOnly: mengirim,
          onChanged: (_) => onChanged(),
          validator: validasiDeskripsi,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.sentences,
          minLines: 3,
          maxLines: 5,
          maxLength: deskripsiMaksimal,
          decoration: const InputDecoration(
            labelText: 'Deskripsi',
            alignLabelWithHint: true,
            hintText: 'Contoh: Proyektor tidak menyala sejak Senin pagi.',
            // Privasi (checklist slide 26): bila kunci Gemini aktif, deskripsi
            // dikirim ke layanan AI.
            helperText:
                'Jelaskan apa yang rusak dan sejak kapan. Jangan tulis data '
                'pribadi (nama, NIM, nomor HP).',
            helperMaxLines: 3,
            errorMaxLines: 2,
          ),
        ),
      ],
    );
  }
}

class _CreateReportSubmitSection extends StatelessWidget {
  const _CreateReportSubmitSection({
    required this.userUid,
    required this.checkingDuplicate,
    required this.activeDuplicate,
    required this.supportingDuplicate,
    required this.onSupportDuplicate,
    required this.mengirim,
    required this.kirimGagal,
    required this.tahapKirim,
    required this.menyimpanAntrean,
    required this.onKirim,
    required this.onSimpanAntrean,
  });

  final String userUid;
  final bool checkingDuplicate;
  final Report? activeDuplicate;
  final bool supportingDuplicate;
  final VoidCallback onSupportDuplicate;
  final bool mengirim;
  final bool kirimGagal;
  final String? tahapKirim;
  final bool menyimpanAntrean;
  final VoidCallback onKirim;
  final VoidCallback onSimpanAntrean;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (checkingDuplicate)
          const Padding(
            padding: EdgeInsets.only(top: AppSpacing.md),
            child: LinearProgressIndicator(),
          ),
        if (activeDuplicate case final duplicate?) ...[
          const SizedBox(height: AppSpacing.md),
          ActiveDuplicateCard(
            duplicate: duplicate,
            currentUserUid: userUid,
            supporting: supportingDuplicate,
            onSupport: onSupportDuplicate,
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
        // LoadingButton = AppButton tim + spinner; saat loading tombol
        // nonaktif (cegah submit ganda).
        LoadingButton(
          label: 'Kirim laporan',
          loading: mengirim,
          onPressed: onKirim,
        ),
        if (tahapKirim case final tahap?)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              tahap,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
            ),
          ),
        if (kirimGagal && !mengirim) ...[
          const SizedBox(height: AppSpacing.sm),
          AppButton(
            variant: AppButtonVariant.outline,
            icon: Icons.cloud_upload_outlined,
            label: menyimpanAntrean
                ? 'Menyimpan ke antrean…'
                : 'Simpan ke antrean offline',
            onPressed: menyimpanAntrean ? null : onSimpanAntrean,
          ),
        ],
      ],
    );
  }
}
