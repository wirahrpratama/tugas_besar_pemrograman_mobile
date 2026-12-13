import 'package:flutter/material.dart';

import '../../models/report_models.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_icon_size.dart';
import '../../theme/app_spacing.dart';

/// Kartu ringkas ruangan yang dilaporkan + tombol "Ubah".
class CreateReportLocationCard extends StatelessWidget {
  const CreateReportLocationCard({
    super.key,
    required this.location,
    required this.onChange,
  });

  final CampusLocation location;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(
          Icons.meeting_room_outlined,
          color: AppColors.primary,
        ),
        title: Text(location.namaRuangan),
        subtitle: Text(
          '${location.namaGedung} · ${location.kodeRuangan} · '
          'Lantai ${location.lantai}',
        ),
        trailing: TextButton(onPressed: onChange, child: const Text('Ubah')),
      ),
    );
  }
}

/// Banner hasil analisis foto AI (loading / sesuai / perlu perbaikan).
class PhotoAnalysisNotice extends StatelessWidget {
  const PhotoAnalysisNotice({
    super.key,
    required this.analyzing,
    required this.photoSuitable,
    required this.note,
  });

  final bool analyzing;
  final bool? photoSuitable;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (analyzing)
          const SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        else
          Icon(
            photoSuitable == false
                ? Icons.warning_amber_rounded
                : Icons.auto_awesome_outlined,
            size: AppIconSize.button,
          ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            analyzing
                ? 'AI sedang menyusun draf dan memeriksa foto…'
                : note ??
                      'Foto belum dapat divalidasi AI. Pastikan gambar jelas dan menunjukkan fasilitas kampus.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

/// Kartu pemberitahuan tiket duplikat aktif beserta aksi "+1 Dukung".
class ActiveDuplicateCard extends StatelessWidget {
  const ActiveDuplicateCard({
    super.key,
    required this.duplicate,
    required this.currentUserUid,
    required this.supporting,
    required this.onSupport,
  });

  final Report duplicate;
  final String currentUserUid;
  final bool supporting;
  final VoidCallback onSupport;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      color: AppColors.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Kerusakan ini sudah memiliki tiket aktif',
              style: textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '${duplicate.ticketNumber} · ${duplicate.status.label}',
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            if (duplicate.supporterUids.contains(currentUserUid))
              const Text('Anda sudah tercatat sebagai pendukung.')
            else
              FilledButton.icon(
                onPressed: supporting ? null : onSupport,
                icon: const Icon(Icons.add),
                label: Text(
                  supporting ? 'Menambahkan dukungan…' : '+1 Dukung tanpa foto',
                ),
              ),
          ],
        ),
      ),
    );
  }
}
