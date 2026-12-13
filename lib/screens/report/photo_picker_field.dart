import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_icon_size.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_radius.dart';
import '../../widgets/app_button.dart';

/// Tampilan bagian "Foto kerusakan": pratinjau atau area kosong, dua tombol
/// sumber foto, lalu teks bantu atau pesan error.
///
/// Hanya tampilan. Membuka picker, menyimpan foto, dan validasi ada di
/// layar form; widget ini menerima hasilnya lewat parameter.
class PhotoPickerField extends StatelessWidget {
  const PhotoPickerField({
    super.key,
    required this.foto,
    required this.previewRevision,
    required this.busy,
    required this.errorText,
    required this.onPick,
  });

  final XFile? foto;
  final int previewRevision;

  /// True selama picker terbuka: tombol dinonaktifkan agar tidak dobel.
  final bool busy;

  /// Pesan dari validator `FormField`; null bila tidak ada error.
  final String? errorText;

  final ValueChanged<ImageSource> onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = errorText;
    final foto = this.foto;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(
              color: error != null ? AppColors.danger : AppColors.border,
              width: error != null ? 2 : 1,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: SizedBox(
              height: 200,
              child: foto == null
                  ? const _EmptyPhoto()
                  : _Preview(path: foto.path, revision: previewRevision),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        // Ditumpuk vertikal, lebar penuh: AppButton tidak memotong label,
        // jadi dua tombol berdampingan overflow di HP 360 dp (terlebih bila
        // ukuran huruf sistem diperbesar). Dibuktikan oleh test 360 dp.
        AppButton(
          variant: AppButtonVariant.outline,
          icon: Icons.photo_camera_outlined,
          label: foto == null ? 'Ambil foto' : 'Ambil ulang',
          onPressed: busy ? null : () => onPick(ImageSource.camera),
        ),
        const SizedBox(height: AppSpacing.sm),
        AppButton(
          variant: AppButtonVariant.outline,
          icon: Icons.photo_library_outlined,
          label: 'Pilih dari galeri',
          onPressed: busy ? null : () => onPick(ImageSource.gallery),
        ),
        const SizedBox(height: AppSpacing.xs),
        // Error memakai ikon + teks, bukan hanya warna bingkai (slide 26).
        if (error != null)
          Row(
            children: [
              const Icon(
                Icons.error_outline,
                size: AppIconSize.sm,
                color: AppColors.danger,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  error,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.danger,
                  ),
                ),
              ),
            ],
          )
        else
          Text(
            'Foto dikompres otomatis saat dikirim.',
            style: theme.textTheme.bodySmall?.copyWith(color: AppColors.muted),
          ),
      ],
    );
  }
}

class _EmptyPhoto extends StatelessWidget {
  const _EmptyPhoto();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.surfaceVariant,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.add_a_photo_outlined,
            size: AppIconSize.medium,
            color: AppColors.muted,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Belum ada foto',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.path, required this.revision});

  final String path;
  final int revision;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // cacheWidth: foto kamera bisa 4000 px lebih. Gambar didekode
        // seukuran tampilan saja supaya hemat memori; file aslinya TIDAK
        // diubah (kompresi tetap tugas PhotoStore saat upload).
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final effectiveCacheWidth =
            constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? (constraints.maxWidth * dpr).round()
            : null;
        Widget gagal(BuildContext context, Object _, StackTrace? _) =>
            ColoredBox(
              color: AppColors.surfaceVariant,
              child: Center(
                child: Text(
                  'Pratinjau tidak dapat ditampilkan. Coba ambil ulang.',
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: AppColors.muted),
                ),
              ),
            );
        // Image.file tidak didukung di Flutter Web; di web `XFile.path`
        // berupa URL blob sehingga dibuka dengan Image.network (anjuran
        // dokumentasi image_picker). Target utama tetap Android.
        return kIsWeb
            ? Image.network(
                path,
                key: ValueKey('foto-pratinjau-$revision'),
                width: double.infinity,
                height: constraints.maxHeight,
                fit: BoxFit.cover,
                cacheWidth: effectiveCacheWidth,
                semanticLabel: 'Pratinjau foto kerusakan',
                errorBuilder: gagal,
              )
            : Image(
                image: ResizeImage.resizeIfNeeded(
                  effectiveCacheWidth,
                  null,
                  _RevisionFileImage(File(path), revision: revision),
                ),
                key: ValueKey('foto-pratinjau-$revision'),
                width: double.infinity,
                height: constraints.maxHeight,
                fit: BoxFit.cover,
                semanticLabel: 'Pratinjau foto kerusakan',
                errorBuilder: gagal,
              );
      },
    );
  }
}

/// Membawa nomor revisi dalam key cache agar penggantian foto di path yang sama
/// tetap memicu pemuatan ulang meski dibungkus [ResizeImage].
class _RevisionFileImage extends FileImage {
  const _RevisionFileImage(super.file, {required this.revision});

  final int revision;

  @override
  bool operator ==(Object other) {
    if (other.runtimeType != runtimeType) return false;
    return other is _RevisionFileImage &&
        other.file.path == file.path &&
        other.scale == scale &&
        other.revision == revision;
  }

  @override
  int get hashCode => Object.hash(file.path, scale, revision);
}
