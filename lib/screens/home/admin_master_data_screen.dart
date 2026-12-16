import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/report_models.dart';
import '../../services/report_pdf_exporter.dart';
import '../../services/report_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_icon_size.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_top_bar.dart';

/// Menghasilkan kode QR unik untuk ruangan dari nama gedung, lantai, dan ruangan.
String generateRoomQrCode({
  required String building,
  required String room,
  required int floor,
  Set<String> existingCodes = const {},
  int? fallbackSeed,
}) {
  String slug(String raw, int maxLen) {
    final cleaned = raw
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (cleaned.length <= maxLen) return cleaned;
    return cleaned.substring(0, maxLen).replaceAll(RegExp(r'-+$'), '');
  }

  final buildingSlug = slug(building, 10);
  final roomSlug = slug(room, 14);
  final normalizedExisting = existingCodes
      .map((code) => code.trim().toUpperCase())
      .toSet();

  final base = (buildingSlug.isEmpty && roomSlug.isEmpty)
      ? 'QR-RUANG-${((fallbackSeed ?? DateTime.now().millisecondsSinceEpoch) % 100000).toString().padLeft(5, '0')}'
      : [
          'QR',
          if (buildingSlug.isNotEmpty) buildingSlug,
          'L$floor',
          if (roomSlug.isNotEmpty) roomSlug,
        ].join('-');

  if (!normalizedExisting.contains(base)) return base;
  var counter = 2;
  while (normalizedExisting.contains('$base-$counter')) {
    counter++;
  }
  return '$base-$counter';
}

class AdminMasterDataScreen extends StatelessWidget {
  const AdminMasterDataScreen({super.key, this.user});

  final AppUser? user;

  @override
  Widget build(BuildContext context) {
    final repository = context.read<ReportRepository>();
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.surfaceVariant,
        appBar: AppTopBar(
          title: 'Kelola Ruangan & Kategori',
          profileUid: user?.uid,
          userName: user?.nama,
          photoUrl: user?.photoUrl,
        ),
        body: SafeArea(
          child: Column(
            children: [
              const AppBackHeader(bottomPadding: AppSpacing.xs),
              const ColoredBox(
                color: AppColors.surface,
                child: TabBar(
                  labelColor: AppColors.primary,
                  unselectedLabelColor: AppColors.muted,
                  indicatorColor: AppColors.primary,
                  dividerColor: AppColors.border,
                  tabs: [
                    Tab(
                      icon: Icon(Icons.meeting_room_outlined),
                      text: 'Ruangan',
                    ),
                    Tab(icon: Icon(Icons.category_outlined), text: 'Kategori'),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _LocationManagement(repository: repository),
                    _CategoryManagement(repository: repository),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LocationManagement extends StatefulWidget {
  const _LocationManagement({required this.repository});

  final ReportRepository repository;

  @override
  State<_LocationManagement> createState() => _LocationManagementState();
}

class _LocationManagementState extends State<_LocationManagement> {
  late Stream<List<CampusLocation>> _locationsStream;
  bool _printingAll = false;

  @override
  void initState() {
    super.initState();
    _locationsStream = widget.repository.watchLocations();
  }

  @override
  void didUpdateWidget(covariant _LocationManagement oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.repository, widget.repository)) {
      _locationsStream = widget.repository.watchLocations();
    }
  }

  Future<void> _printAllQr(List<CampusLocation> locations) async {
    if (_printingAll || locations.isEmpty) return;
    setState(() => _printingAll = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ReportPdfExporter.printQrStickers(locations: locations);
    } catch (error) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                error,
                fallback: 'PDF stiker QR massal gagal dibuat.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _printingAll = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repository = widget.repository;
    return StreamBuilder<List<CampusLocation>>(
      stream: _locationsStream,
      builder: (context, snapshot) {
        final locations = snapshot.data ?? const <CampusLocation>[];
        final existingCodes = locations
            .map((loc) => loc.kodeRuangan.trim().toUpperCase())
            .toSet();
        return Column(
          children: [
            _LocationActionBar(
              hasLocations: locations.isNotEmpty,
              printingAll: _printingAll,
              onAdd: () => _editLocation(
                context,
                repository,
                existingCodes: existingCodes,
              ),
              onPrintAll: () => _printAllQr(locations),
            ),
            Expanded(
              child: _LocationListBody(
                snapshot: snapshot,
                repository: repository,
                existingCodes: existingCodes,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _LocationActionBar extends StatelessWidget {
  const _LocationActionBar({
    required this.hasLocations,
    required this.printingAll,
    required this.onAdd,
    required this.onPrintAll,
  });

  final bool hasLocations;
  final bool printingAll;
  final VoidCallback onAdd;
  final VoidCallback onPrintAll;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        children: [
          AppButton(label: 'Tambah ruangan', icon: Icons.add, onPressed: onAdd),
          if (hasLocations) ...[
            const SizedBox(height: AppSpacing.sm),
            AppButton(
              label: printingAll
                  ? 'Menyiapkan PDF QR…'
                  : 'Cetak Semua Stiker QR (PDF)',
              variant: AppButtonVariant.outline,
              icon: Icons.print_outlined,
              loading: printingAll,
              onPressed: onPrintAll,
            ),
          ],
        ],
      ),
    );
  }
}

class _LocationListBody extends StatelessWidget {
  const _LocationListBody({
    required this.snapshot,
    required this.repository,
    required this.existingCodes,
  });

  final AsyncSnapshot<List<CampusLocation>> snapshot;
  final ReportRepository repository;
  final Set<String> existingCodes;

  @override
  Widget build(BuildContext context) {
    if (snapshot.hasError) {
      return const Center(
        child: Text('Daftar ruangan gagal dimuat. Periksa koneksi.'),
      );
    }
    if (!snapshot.hasData) {
      return const Center(child: CircularProgressIndicator());
    }
    final locations = snapshot.data!;
    if (locations.isEmpty) {
      return const Center(child: Text('Belum ada data ruangan.'));
    }
    return ListView.builder(
      itemCount: locations.length,
      itemBuilder: (context, index) {
        final location = locations[index];
        return Card(
          margin: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: ListTile(
            leading: const Icon(
              Icons.meeting_room_outlined,
              color: AppColors.primary,
            ),
            title: Text(location.namaRuangan),
            subtitle: Text(
              '${location.namaGedung} · Lt. ${location.lantai} · ${location.kodeRuangan}',
            ),
            isThreeLine: true,
            trailing: PopupMenuButton<String>(
              onSelected: (action) {
                if (action == 'edit') {
                  _editLocation(
                    context,
                    repository,
                    location: location,
                    existingCodes: existingCodes,
                  );
                } else if (action == 'sticker') {
                  _showSticker(context, location);
                } else if (action == 'delete') {
                  _deleteLocation(context, repository, location);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit ruangan')),
                PopupMenuItem(value: 'sticker', child: Text('Buat stiker QR')),
                PopupMenuItem(
                  value: 'delete',
                  child: Text(
                    'Hapus ruangan',
                    style: TextStyle(color: AppColors.danger),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CategoryManagement extends StatefulWidget {
  const _CategoryManagement({required this.repository});

  final ReportRepository repository;

  @override
  State<_CategoryManagement> createState() => _CategoryManagementState();
}

class _CategoryManagementState extends State<_CategoryManagement> {
  late Stream<List<FacilityCategory>> _categoriesStream;

  @override
  void initState() {
    super.initState();
    _categoriesStream = widget.repository.watchCategories();
  }

  @override
  void didUpdateWidget(covariant _CategoryManagement oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.repository, widget.repository)) {
      _categoriesStream = widget.repository.watchCategories();
    }
  }

  @override
  Widget build(BuildContext context) {
    final repository = widget.repository;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: AppButton(
            label: 'Tambah kategori',
            icon: Icons.add,
            onPressed: () => _editCategory(context, repository),
          ),
        ),
        Expanded(
          child: StreamBuilder<List<FacilityCategory>>(
            stream: _categoriesStream,
            builder: (context, snapshot) =>
                _CategoryListBody(snapshot: snapshot, repository: repository),
          ),
        ),
      ],
    );
  }
}

class _CategoryListBody extends StatelessWidget {
  const _CategoryListBody({required this.snapshot, required this.repository});

  final AsyncSnapshot<List<FacilityCategory>> snapshot;
  final ReportRepository repository;

  @override
  Widget build(BuildContext context) {
    if (snapshot.hasError) {
      return const Center(
        child: Text('Daftar kategori gagal dimuat. Periksa koneksi.'),
      );
    }
    if (!snapshot.hasData) {
      return const Center(child: CircularProgressIndicator());
    }
    final categories = snapshot.data!;
    if (categories.isEmpty) {
      return const Center(child: Text('Belum ada kategori.'));
    }
    return ListView.builder(
      itemCount: categories.length,
      itemBuilder: (context, index) {
        final category = categories[index];
        return Card(
          margin: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: ListTile(
            leading: const Icon(
              Icons.category_outlined,
              color: AppColors.primary,
            ),
            title: Text(category.namaObjek),
            subtitle: Text(
              'SLA ${category.targetSlaJam} jam · prioritas ${category.prioritasDefault}',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Edit kategori',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _editCategory(context, repository, category),
                ),
                IconButton(
                  tooltip: 'Hapus kategori',
                  icon: const Icon(
                    Icons.delete_outline,
                    color: AppColors.danger,
                  ),
                  onPressed: () =>
                      _deleteCategory(context, repository, category),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

Future<void> _editLocation(
  BuildContext context,
  ReportRepository repository, {
  CampusLocation? location,
  Set<String> existingCodes = const {},
}) async {
  final otherCodes = existingCodes
      .where(
        (code) =>
            location == null ||
            code != location.kodeRuangan.trim().toUpperCase(),
      )
      .toSet();
  final result = await showDialog<CampusLocation>(
    context: context,
    builder: (_) =>
        _LocationEditor(location: location, existingCodes: otherCodes),
  );
  if (result == null || !context.mounted) return;
  const timeout = Duration(seconds: 30);
  try {
    final duplicate = await repository
        .getLocationByQr(result.kodeRuangan)
        .timeout(timeout);
    if (duplicate != null && duplicate.id != location?.id) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kode QR sudah digunakan ruangan lain.')),
      );
      return;
    }
    if (location == null) {
      await repository
          .createLocation(
            kodeRuangan: result.kodeRuangan,
            namaGedung: result.namaGedung,
            namaRuangan: result.namaRuangan,
            lantai: result.lantai,
          )
          .timeout(timeout);
    } else {
      await repository.updateLocation(result).timeout(timeout);
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          location == null ? 'Ruangan ditambahkan.' : 'Ruangan diperbarui.',
        ),
      ),
    );
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          friendlyErrorMessage(
            error,
            fallback: 'Ruangan gagal disimpan. Coba lagi.',
          ),
        ),
      ),
    );
  }
}

Future<void> _editCategory(
  BuildContext context,
  ReportRepository repository, [
  FacilityCategory? category,
]) async {
  final result = await showDialog<FacilityCategory>(
    context: context,
    builder: (_) => _CategoryEditor(category: category),
  );
  if (result == null || !context.mounted) return;
  const timeout = Duration(seconds: 30);
  try {
    if (category == null) {
      await repository
          .createCategory(
            namaObjek: result.namaObjek,
            prioritasDefault: result.prioritasDefault,
            targetSlaJam: result.targetSlaJam,
          )
          .timeout(timeout);
    } else {
      await repository.updateCategory(result).timeout(timeout);
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          category == null ? 'Kategori ditambahkan.' : 'Kategori diperbarui.',
        ),
      ),
    );
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          friendlyErrorMessage(
            error,
            fallback: 'Kategori gagal disimpan. Coba lagi.',
          ),
        ),
      ),
    );
  }
}

Future<void> _deleteLocation(
  BuildContext context,
  ReportRepository repository,
  CampusLocation location,
) => _runMasterDataDelete(
  context,
  title: 'Hapus ruangan',
  message:
      'Hapus ruangan "${location.namaRuangan}" (${location.kodeRuangan})? '
      'Ruangan ini tidak akan muncul lagi saat pelapor membuat aduan baru.',
  onDelete: () => repository.deleteLocation(location.id),
  successMessage: 'Ruangan dihapus.',
  fallbackError: 'Ruangan gagal dihapus. Coba lagi.',
);

Future<void> _deleteCategory(
  BuildContext context,
  ReportRepository repository,
  FacilityCategory category,
) => _runMasterDataDelete(
  context,
  title: 'Hapus kategori',
  message:
      'Hapus kategori "${category.namaObjek}"? '
      'Kategori ini tidak akan muncul lagi saat pelapor membuat aduan baru.',
  onDelete: () => repository.deleteCategory(category.id),
  successMessage: 'Kategori dihapus.',
  fallbackError: 'Kategori gagal dihapus. Coba lagi.',
);

Future<void> _runMasterDataDelete(
  BuildContext context, {
  required String title,
  required String message,
  required Future<void> Function() onDelete,
  required String successMessage,
  required String fallbackError,
}) async {
  final confirmed = await _confirmMasterDataDeletion(
    context,
    title: title,
    message: message,
  );
  if (!confirmed || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await onDelete().timeout(const Duration(seconds: 30));
    if (!messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(successMessage)));
  } catch (error) {
    if (!messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(friendlyErrorMessage(error, fallback: fallbackError)),
        ),
      );
  }
}

Future<bool> _confirmMasterDataDeletion(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: Text(message)),
      actions: [
        AppButton(
          label: 'Batal',
          variant: AppButtonVariant.text,
          fullWidth: false,
          onPressed: () => Navigator.pop(dialogContext, false),
        ),
        AppButton(
          label: 'Hapus',
          variant: AppButtonVariant.danger,
          fullWidth: false,
          onPressed: () => Navigator.pop(dialogContext, true),
        ),
      ],
    ),
  );
  return confirmed == true;
}

Future<void> _showSticker(BuildContext context, CampusLocation location) =>
    showDialog<void>(
      context: context,
      builder: (_) => _StickerDialog(location: location),
    );

class _LocationEditor extends StatefulWidget {
  const _LocationEditor({this.location, this.existingCodes = const {}});

  final CampusLocation? location;
  final Set<String> existingCodes;

  @override
  State<_LocationEditor> createState() => _LocationEditorState();
}

class _LocationEditorState extends State<_LocationEditor> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _code;
  late final TextEditingController _building;
  late final TextEditingController _room;
  late final TextEditingController _floor;

  @override
  void initState() {
    super.initState();
    final location = widget.location;
    _code = TextEditingController(text: location?.kodeRuangan ?? '');
    _building = TextEditingController(text: location?.namaGedung ?? '');
    _room = TextEditingController(text: location?.namaRuangan ?? '');
    _floor = TextEditingController(text: '${location?.lantai ?? 1}');
  }

  @override
  void dispose() {
    _code.dispose();
    _building.dispose();
    _room.dispose();
    _floor.dispose();
    super.dispose();
  }

  String? _required(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Wajib diisi.';
    if (trimmed.length > 150) return 'Maksimal 150 karakter.';
    return null;
  }

  void _generateQrCode() {
    final parsedFloor = int.tryParse(_floor.text.trim()) ?? 1;
    final generated = generateRoomQrCode(
      building: _building.text.trim(),
      room: _room.text.trim(),
      floor: parsedFloor.clamp(0, 200),
      existingCodes: widget.existingCodes,
    );
    setState(() {
      _code.text = generated;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.location == null ? 'Tambah ruangan' : 'Edit ruangan'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _code,
                decoration: InputDecoration(
                  labelText: 'Kode QR',
                  helperText:
                      'Ketik manual atau tekan ikon untuk buat otomatis',
                  suffixIcon: IconButton(
                    tooltip: 'Buat kode QR otomatis',
                    icon: const Icon(Icons.auto_awesome_outlined),
                    onPressed: _generateQrCode,
                  ),
                ),
                validator: _required,
                textCapitalization: TextCapitalization.characters,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _building,
                decoration: const InputDecoration(labelText: 'Nama gedung'),
                validator: _required,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _room,
                decoration: const InputDecoration(labelText: 'Nama ruangan'),
                validator: _required,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _floor,
                decoration: const InputDecoration(labelText: 'Lantai'),
                keyboardType: TextInputType.number,
                validator: (value) {
                  final floor = int.tryParse((value ?? '').trim());
                  if (floor == null || floor < 0 || floor > 200) {
                    return 'Masukkan nomor lantai 0 sampai 200.';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        AppButton(
          label: 'Batal',
          variant: AppButtonVariant.text,
          fullWidth: false,
          onPressed: () => Navigator.pop(context),
        ),
        AppButton(
          label: 'Simpan',
          fullWidth: false,
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              CampusLocation(
                id: widget.location?.id ?? '',
                kodeRuangan: _code.text.trim().toUpperCase(),
                namaGedung: _building.text.trim(),
                namaRuangan: _room.text.trim(),
                lantai: int.parse(_floor.text.trim()),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _CategoryEditor extends StatefulWidget {
  const _CategoryEditor({this.category});

  final FacilityCategory? category;

  @override
  State<_CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends State<_CategoryEditor> {
  static const _validPriorities = {'rendah', 'sedang', 'tinggi', 'darurat'};

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _sla;
  late String _priority;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.category?.namaObjek ?? '');
    _sla = TextEditingController(
      text: '${widget.category?.targetSlaJam ?? 12}',
    );
    final rawPriority = (widget.category?.prioritasDefault ?? 'sedang')
        .trim()
        .toLowerCase();
    _priority = _validPriorities.contains(rawPriority) ? rawPriority : 'sedang';
  }

  @override
  void dispose() {
    _name.dispose();
    _sla.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.category == null ? 'Tambah kategori' : 'Edit kategori',
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Nama fasilitas'),
                validator: (value) {
                  final trimmed = value?.trim() ?? '';
                  if (trimmed.isEmpty) return 'Wajib diisi.';
                  if (trimmed.length > 150) return 'Maksimal 150 karakter.';
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _sla,
                decoration: const InputDecoration(
                  labelText: 'Target SLA (jam)',
                ),
                keyboardType: TextInputType.number,
                validator: (value) {
                  final hours = int.tryParse((value ?? '').trim());
                  if (hours == null || hours < 1) return 'SLA minimal 1 jam.';
                  if (hours > 720) return 'SLA maksimal 720 jam.';
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                initialValue: _priority,
                decoration: const InputDecoration(
                  labelText: 'Prioritas default',
                ),
                items: const [
                  DropdownMenuItem(value: 'rendah', child: Text('Rendah')),
                  DropdownMenuItem(value: 'sedang', child: Text('Sedang')),
                  DropdownMenuItem(value: 'tinggi', child: Text('Tinggi')),
                  DropdownMenuItem(value: 'darurat', child: Text('Darurat')),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _priority = value);
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        AppButton(
          label: 'Batal',
          variant: AppButtonVariant.text,
          fullWidth: false,
          onPressed: () => Navigator.pop(context),
        ),
        AppButton(
          label: 'Simpan',
          fullWidth: false,
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              FacilityCategory(
                id: widget.category?.id ?? '',
                namaObjek: _name.text.trim(),
                prioritasDefault: _priority,
                targetSlaJam: int.parse(_sla.text.trim()),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _StickerDialog extends StatefulWidget {
  const _StickerDialog({required this.location});

  final CampusLocation location;

  @override
  State<_StickerDialog> createState() => _StickerDialogState();
}

class _StickerDialogState extends State<_StickerDialog> {
  final _stickerKey = GlobalKey();
  bool _busy = false;

  Future<Uint8List> _renderSticker() async {
    await WidgetsBinding.instance.endOfFrame;
    final renderObject =
        _stickerKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (renderObject == null) {
      throw StateError('Pratinjau stiker belum siap.');
    }
    final image = await renderObject.toImage(pixelRatio: 3);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('Gambar stiker gagal dibuat.');
      return data.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  Future<void> _sharePng() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final png = await _renderSticker();
      final directory = await getTemporaryDirectory();
      final safeCode = widget.location.kodeRuangan.replaceAll(
        RegExp(r'[^A-Za-z0-9_-]'),
        '_',
      );
      final file = File(
        '${directory.path}${Platform.pathSeparator}stiker_$safeCode.png',
      );
      await file.writeAsBytes(png, flush: true);
      await Share.shareXFiles([
        XFile(file.path, mimeType: 'image/png'),
      ], text: 'Stiker QR ${widget.location.kodeRuangan}');
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                error,
                fallback: 'PNG stiker gagal diekspor.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _printPdf() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final png = await _renderSticker();
      final document = pw.Document();
      document.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a6,
          build: (_) => pw.Center(
            child: pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.contain),
          ),
        ),
      );
      await Printing.layoutPdf(onLayout: (_) async => document.save());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(error, fallback: 'PDF stiker gagal dibuat.'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Pratinjau stiker QR'),
      content: SingleChildScrollView(
        child: RepaintBoundary(
          key: _stickerKey,
          child: _StickerPreviewCard(location: widget.location),
        ),
      ),
      actions: [
        AppButton(
          label: 'Tutup',
          variant: AppButtonVariant.text,
          fullWidth: false,
          onPressed: _busy ? null : () => Navigator.pop(context),
        ),
        IconButton(
          tooltip: 'Bagikan PNG',
          onPressed: _busy ? null : _sharePng,
          icon: const Icon(Icons.image_outlined),
        ),
        IconButton(
          tooltip: 'Cetak / simpan PDF',
          onPressed: _busy ? null : _printPdf,
          icon: const Icon(Icons.picture_as_pdf_outlined),
        ),
      ],
    );
  }
}

class _StickerPreviewCard extends StatelessWidget {
  const _StickerPreviewCard({required this.location});

  final CampusLocation location;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 280,
      padding: AppSpacing.paddingAllLg,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            'assets/images/Sifasilitas.png',
            height: 44,
            errorBuilder: (_, _, _) => const Icon(
              Icons.home_repair_service,
              size: AppIconSize.medium,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'SiFasilitas',
            style: theme.textTheme.headlineMedium?.copyWith(
              color: AppColors.primaryDark,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            location.namaGedung,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: AppColors.muted),
          ),
          Text(
            location.namaRuangan,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              color: AppColors.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          QrImageView(
            data: location.kodeRuangan,
            version: QrVersions.auto,
            size: 190,
            backgroundColor: AppColors.surface,
            eyeStyle: const QrEyeStyle(
              eyeShape: QrEyeShape.square,
              color: AppColors.ink,
            ),
            dataModuleStyle: const QrDataModuleStyle(
              dataModuleShape: QrDataModuleShape.square,
              color: AppColors.ink,
            ),
          ),
          Text(
            location.kodeRuangan,
            style: theme.textTheme.titleSmall?.copyWith(
              color: AppColors.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Pindai untuk melaporkan fasilitas',
            style: theme.textTheme.labelSmall?.copyWith(color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}
