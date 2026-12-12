import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/report_photo.dart';

/// Membuka dialog pratinjau foto dengan dukungan pinch-to-zoom, ketuk dua kali,
/// serta tombol zoom agar mudah digunakan baik di perangkat sentuh maupun emulator.
void showTrackingPhotoPreview(
  BuildContext context, {
  required String title,
  required String ref,
}) {
  showDialog<void>(
    context: context,
    builder: (_) => TrackingPhotoPreviewDialog(title: title, ref: ref),
  );
}

/// Menampilkan foto laporan secara utuh (`BoxFit.contain`) yang dapat diketuk
/// untuk membuka dialog pratinjau penuh beserta kontrol zoom.
class ExpandableReportPhoto extends StatelessWidget {
  const ExpandableReportPhoto({
    super.key,
    required this.ref,
    required this.title,
    this.height = 200,
    this.borderRadius,
  });

  final String ref;
  final String title;
  final double height;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.circular(AppRadius.md);
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: '$title. Ketuk untuk melihat foto utuh dan memperbesar',
      child: Material(
        color: AppColors.surfaceVariant,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () =>
              showTrackingPhotoPreview(context, title: title, ref: ref),
          borderRadius: radius,
          child: Container(
            width: double.infinity,
            height: height,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: AppColors.border),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ReportPhoto(
                  ref: ref,
                  fit: BoxFit.contain,
                  width: double.infinity,
                  height: height,
                  borderRadius: radius,
                ),
                Positioned(
                  right: AppSpacing.sm,
                  bottom: AppSpacing.sm,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.ink.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.zoom_in_rounded,
                            size: 14,
                            color: AppColors.surface,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            'Lihat utuh',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.surface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class TrackingPhotoPreviewDialog extends StatefulWidget {
  const TrackingPhotoPreviewDialog({
    super.key,
    required this.title,
    required this.ref,
  });

  final String title;
  final String ref;

  @override
  State<TrackingPhotoPreviewDialog> createState() =>
      _TrackingPhotoPreviewDialogState();
}

class _TrackingPhotoPreviewDialogState
    extends State<TrackingPhotoPreviewDialog> {
  static const double _minScale = 1.0;
  static const double _maxScale = 4.0;
  static const double _scaleStep = 0.5;
  static const double _doubleTapScale = 2.5;

  final TransformationController _transformationController =
      TransformationController();
  double _currentScale = _minScale;
  Size _viewportSize = const Size(320, 360);

  @override
  void initState() {
    super.initState();
    _transformationController.addListener(_onTransformChanged);
  }

  @override
  void dispose() {
    _transformationController.removeListener(_onTransformChanged);
    _transformationController.dispose();
    super.dispose();
  }

  void _onTransformChanged() {
    final nextScale = _transformationController.value.getMaxScaleOnAxis().clamp(
      _minScale,
      _maxScale,
    );
    if ((nextScale - _currentScale).abs() > 0.01 && mounted) {
      setState(() => _currentScale = nextScale);
    }
  }

  void _setScale(double targetScale, {Size? viewportSize}) {
    final s = targetScale.clamp(_minScale, _maxScale);
    if (s <= _minScale + 0.01) {
      _transformationController.value = Matrix4.identity();
      return;
    }

    final width = viewportSize?.width ?? 0;
    final height = viewportSize?.height ?? 0;
    final dx = (1 - s) * width / 2;
    final dy = (1 - s) * height / 2;

    _transformationController.value = Matrix4.identity()
      ..setEntry(0, 0, s)
      ..setEntry(1, 1, s)
      ..setEntry(0, 3, dx)
      ..setEntry(1, 3, dy);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canZoomOut = _currentScale > _minScale + 0.01;
    final canZoomIn = _currentScale < _maxScale - 0.01;

    return Dialog(
      insetPadding: AppSpacing.paddingAllLg,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xxl),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.xs,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup pratinjau',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.6,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final viewportWidth = constraints.maxWidth;
                final viewportHeight = constraints.hasBoundedHeight
                    ? math.min(constraints.maxHeight, 360.0)
                    : 360.0;
                final viewportSize = Size(viewportWidth, viewportHeight);
                _viewportSize = viewportSize;

                return ClipRect(
                  child: ColoredBox(
                    color: AppColors.surfaceVariant,
                    child: GestureDetector(
                      onDoubleTap: () => _setScale(
                        _currentScale > 1.05 ? _minScale : _doubleTapScale,
                        viewportSize: viewportSize,
                      ),
                      child: InteractiveViewer(
                        transformationController: _transformationController,
                        minScale: _minScale,
                        maxScale: _maxScale,
                        panEnabled: true,
                        scaleEnabled: true,
                        clipBehavior: Clip.hardEdge,
                        child: ReportPhoto(
                          ref: widget.ref,
                          fit: BoxFit.contain,
                          width: double.infinity,
                          height: viewportHeight,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Perkecil',
                  onPressed: canZoomOut
                      ? () => _setScale(
                          _currentScale - _scaleStep,
                          viewportSize: _viewportSize,
                        )
                      : null,
                  icon: const Icon(Icons.zoom_out_rounded),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                  ),
                  child: Text(
                    '${(_currentScale * 100).round()}%',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Perbesar',
                  onPressed: canZoomIn
                      ? () => _setScale(
                          _currentScale + _scaleStep,
                          viewportSize: _viewportSize,
                        )
                      : null,
                  icon: const Icon(Icons.zoom_in_rounded),
                ),
                IconButton(
                  tooltip: 'Reset zoom',
                  onPressed: canZoomOut ? () => _setScale(_minScale) : null,
                  icon: const Icon(Icons.restart_alt_rounded),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
