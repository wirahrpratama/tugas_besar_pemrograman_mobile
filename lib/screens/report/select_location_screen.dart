import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/report_models.dart';
import '../../services/report_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_icon_size.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_top_bar.dart';

/// Nama gedung unik dari [locations], terurut abjad. Nama kosong dilewati
/// karena tidak bisa dipilih dengan jelas oleh pengguna.
List<String> daftarGedung(List<CampusLocation> locations) {
  final gedung = {
    for (final l in locations)
      if (l.namaGedung.trim().isNotEmpty) l.namaGedung,
  };
  return gedung.toList()..sort();
}

/// Ruangan di [gedung], terurut lantai lalu nama ruangan. Kosong bila
/// [gedung] belum dipilih.
List<CampusLocation> ruanganDiGedung(
  List<CampusLocation> locations,
  String? gedung,
) {
  if (gedung == null) return const [];
  return locations.where((l) => l.namaGedung == gedung).toList()..sort((a, b) {
    final lantai = a.lantai.compareTo(b.lantai);
    if (lantai != 0) return lantai;
    return a.namaRuangan.compareTo(b.namaRuangan);
  });
}

/// Jalur cadangan bila QR tidak bisa dipindai: pilih gedung, lalu ruangan.
///
/// Layar ini hanya MEMILIH. Ruangan terpilih dikembalikan lewat
/// `Navigator.pop(location)`, lalu pemindai yang membuka form laporan.
/// Dengan begitu kamera dan navigasi ke form tetap diatur di satu tempat.
class SelectLocationScreen extends StatefulWidget {
  const SelectLocationScreen({super.key, required this.user});

  final AppUser user;

  @override
  State<SelectLocationScreen> createState() => _SelectLocationScreenState();
}

class _SelectLocationScreenState extends State<SelectLocationScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _searchController;

  /// Pola pertemuan 09: error belum tampil sebelum pengguna menekan tombol;
  /// setelah submit gagal, error diperbarui setiap kali pilihan berubah.
  AutovalidateMode _autovalidateMode = AutovalidateMode.disabled;

  /// Disimpan di state, bukan dibuat di build(): setiap setState (mis. saat
  /// memilih gedung) akan membuat langganan Firestore baru dan dropdown sempat
  /// kembali ke tampilan loading.
  late Stream<List<CampusLocation>> _locations;

  String? _gedung;
  String? _ruanganId;
  String? _recentLocationId;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController()
      ..addListener(() {
        if (mounted) setState(() {});
      });
    _locations = context.read<ReportRepository>().watchLocations();
    _loadRecentLocation();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadRecentLocation() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final recentLocationId = prefs.getString(
        'pelapor_recent_location_${widget.user.uid}',
      );
      if (mounted) setState(() => _recentLocationId = recentLocationId);
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Lokasi terakhir tidak dapat dimuat.')),
        );
      }
    }
  }

  void _muatUlang() {
    setState(() {
      _locations = context.read<ReportRepository>().watchLocations();
    });
  }

  Future<void> _lanjut(
    CampusLocation? terpilih, {
    bool skipValidation = false,
  }) async {
    if (_submitting) return;
    final valid =
        skipValidation || (_formKey.currentState?.validate() ?? false);
    if (!valid || terpilih == null) {
      setState(() => _autovalidateMode = AutovalidateMode.onUserInteraction);
      return;
    }
    _submitting = true;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      try {
        final prefs = await SharedPreferences.getInstance().timeout(
          const Duration(seconds: 5),
        );
        await prefs
            .setString(
              'pelapor_recent_location_${widget.user.uid}',
              terpilih.id,
            )
            .timeout(const Duration(seconds: 5));
      } catch (_) {
        if (messenger.mounted) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text(
                'Ruangan dipilih, tetapi lokasi terakhir tidak dapat disimpan.',
              ),
            ),
          );
        }
      }
      if (!mounted) return;
      navigator.pop(terpilih);
    } finally {
      _submitting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppTopBar(
        title: 'Pilih ruangan',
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
              child: StreamBuilder<List<CampusLocation>>(
                stream: _locations,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return _StatusMessage(
                      icon: Icons.cloud_off_outlined,
                      message:
                          'Gagal memuat daftar ruangan. Periksa koneksi '
                          'internet lalu coba lagi.',
                      actionLabel: 'Coba lagi',
                      onAction: _muatUlang,
                    );
                  }
                  final locations = snapshot.data;
                  if (locations == null) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (daftarGedung(locations).isEmpty) {
                    return const _StatusMessage(
                      icon: Icons.domain_disabled_outlined,
                      message:
                          'Daftar ruangan belum tersedia. Minta admin mengisi '
                          'data master ruangan; daftar akan muncul otomatis.',
                    );
                  }
                  return _LocationSelectionForm(
                    formKey: _formKey,
                    autovalidateMode: _autovalidateMode,
                    searchController: _searchController,
                    locations: locations,
                    selectedGedung: _gedung,
                    selectedRuanganId: _ruanganId,
                    recentLocationId: _recentLocationId,
                    onGedungChanged: (value) => setState(() {
                      if (value != _gedung) _ruanganId = null;
                      _gedung = value;
                    }),
                    onRuanganChanged: (value) =>
                        setState(() => _ruanganId = value),
                    onContinue: _lanjut,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LocationSelectionForm extends StatelessWidget {
  const _LocationSelectionForm({
    required this.formKey,
    required this.autovalidateMode,
    required this.searchController,
    required this.locations,
    required this.selectedGedung,
    required this.selectedRuanganId,
    required this.recentLocationId,
    required this.onGedungChanged,
    required this.onRuanganChanged,
    required this.onContinue,
  });

  final GlobalKey<FormState> formKey;
  final AutovalidateMode autovalidateMode;
  final TextEditingController searchController;
  final List<CampusLocation> locations;
  final String? selectedGedung;
  final String? selectedRuanganId;
  final String? recentLocationId;
  final ValueChanged<String?> onGedungChanged;
  final ValueChanged<String?> onRuanganChanged;
  final void Function(CampusLocation? terpilih, {bool skipValidation})
  onContinue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = searchController.text.trim().toLowerCase();
    final matchingLocations = query.isEmpty
        ? locations
        : locations.where((location) {
            return location.namaGedung.toLowerCase().contains(query) ||
                location.namaRuangan.toLowerCase().contains(query) ||
                location.kodeRuangan.toLowerCase().contains(query);
          }).toList();
    final gedungList = daftarGedung(matchingLocations);
    final gedung = gedungList.contains(selectedGedung) ? selectedGedung : null;
    final ruanganList = ruanganDiGedung(matchingLocations, gedung);
    final terpilih = ruanganList
        .where((l) => l.id == selectedRuanganId)
        .firstOrNull;
    final recentLocation = locations
        .where((location) => location.id == recentLocationId)
        .firstOrNull;

    return SingleChildScrollView(
      padding: AppSpacing.paddingAllLg,
      child: Form(
        key: formKey,
        autovalidateMode: autovalidateMode,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Cari dan pilih ruangan tempat fasilitas yang rusak.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.muted,
              ),
            ),
            if (recentLocation != null) ...[
              const SizedBox(height: AppSpacing.md),
              _RecentLocationCard(
                location: recentLocation,
                onTap: () => onContinue(recentLocation, skipValidation: true),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            _LocationDropdownSection(
              searchController: searchController,
              query: query,
              hasMatch: matchingLocations.isNotEmpty,
              gedungList: gedungList,
              selectedGedung: gedung,
              ruanganList: ruanganList,
              selectedRuanganId: terpilih?.id,
              onGedungChanged: onGedungChanged,
              onRuanganChanged: onRuanganChanged,
            ),
            const SizedBox(height: AppSpacing.xl),
            AppButton(
              label: 'Lanjut buat laporan',
              onPressed: () => onContinue(terpilih),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentLocationCard extends StatelessWidget {
  const _RecentLocationCard({required this.location, required this.onTap});

  final CampusLocation location;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.history_rounded),
        title: const Text('Terakhir dipilih'),
        subtitle: Text(
          '${location.namaRuangan} · '
          '${location.namaGedung} · '
          '${location.kodeRuangan}',
        ),
        trailing: const Icon(Icons.arrow_forward_rounded),
        onTap: onTap,
      ),
    );
  }
}

class _LocationDropdownSection extends StatelessWidget {
  const _LocationDropdownSection({
    required this.searchController,
    required this.query,
    required this.hasMatch,
    required this.gedungList,
    required this.selectedGedung,
    required this.ruanganList,
    required this.selectedRuanganId,
    required this.onGedungChanged,
    required this.onRuanganChanged,
  });

  final TextEditingController searchController;
  final String query;
  final bool hasMatch;
  final List<String> gedungList;
  final String? selectedGedung;
  final List<CampusLocation> ruanganList;
  final String? selectedRuanganId;
  final ValueChanged<String?> onGedungChanged;
  final ValueChanged<String?> onRuanganChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dropdownStyle = theme.textTheme.bodyLarge?.copyWith(
      color: AppColors.ink,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: searchController,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            labelText: 'Cari gedung, ruangan, atau kode',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Hapus pencarian',
                    onPressed: searchController.clear,
                    icon: const Icon(Icons.close_rounded),
                  ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (query.isNotEmpty && !hasMatch)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Text(
              'Ruangan tidak ditemukan. Periksa nama atau kode ruangan.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.danger,
              ),
            ),
          ),
        DropdownButtonFormField<String>(
          initialValue: selectedGedung,
          isExpanded: true,
          style: dropdownStyle,
          decoration: const InputDecoration(labelText: 'Gedung'),
          hint: const Text('Pilih gedung'),
          items: [
            for (final g in gedungList)
              DropdownMenuItem(value: g, child: Text(g)),
          ],
          onChanged: onGedungChanged,
          validator: (value) =>
              value == null ? 'Pilih gedung terlebih dahulu.' : null,
        ),
        const SizedBox(height: AppSpacing.lg),
        DropdownButtonFormField<String>(
          initialValue: selectedRuanganId,
          isExpanded: true,
          style: dropdownStyle,
          decoration: const InputDecoration(labelText: 'Ruangan'),
          hint: const Text('Pilih ruangan di gedung ini'),
          disabledHint: const Text('Pilih gedung dulu'),
          items: [
            for (final r in ruanganList)
              DropdownMenuItem(
                value: r.id,
                child: Text(
                  '${r.namaRuangan} · Lantai ${r.lantai}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: onRuanganChanged,
          validator: (value) =>
              value == null ? 'Pilih ruangan terlebih dahulu.' : null,
        ),
      ],
    );
  }
}

/// Pesan penuh layar untuk keadaan error atau data kosong.
class _StatusMessage extends StatelessWidget {
  const _StatusMessage({
    required this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final label = actionLabel;
    return Center(
      child: SingleChildScrollView(
        padding: AppSpacing.paddingAllXl,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: AppIconSize.xl, color: AppColors.muted),
            const SizedBox(height: AppSpacing.lg),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.ink),
            ),
            if (label != null) ...[
              const SizedBox(height: AppSpacing.lg),
              AppButton(icon: Icons.refresh, label: label, onPressed: onAction),
            ],
          ],
        ),
      ),
    );
  }
}
