import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/photo_store.dart';
import '../theme/app_colors.dart';

/// Menampilkan foto laporan dari referensi `"photo:{photoId}"` (via [PhotoStore])
/// atau URL gambar biasa (`http`/`https`).
class ReportPhoto extends StatefulWidget {
  const ReportPhoto({
    super.key,
    required this.ref,
    this.photoStore,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.borderRadius,
    this.placeholder,
    this.errorWidget,
  });

  final String ref;
  final PhotoStore? photoStore;
  final BoxFit fit;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;
  final Widget? placeholder;
  final Widget? errorWidget;

  @override
  State<ReportPhoto> createState() => _ReportPhotoState();
}

class _ReportPhotoState extends State<ReportPhoto> {
  Future<Uint8List>? _photoFuture;
  PhotoStore? _resolvedStore;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = _findStore();
    if (_photoFuture == null || !identical(store, _resolvedStore)) {
      _resolvedStore = store;
      _startLoadIfNeeded();
    }
  }

  @override
  void didUpdateWidget(covariant ReportPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    final store = _findStore();
    if (oldWidget.ref != widget.ref || !identical(store, _resolvedStore)) {
      _resolvedStore = store;
      _startLoadIfNeeded();
    }
  }

  PhotoStore _findStore() {
    if (widget.photoStore != null) return widget.photoStore!;
    try {
      return context.read<PhotoStore>();
    } on ProviderNotFoundException {
      return FirestorePhotoStore.shared;
    }
  }

  void _startLoadIfNeeded() {
    if (PhotoStore.isPhotoRef(widget.ref)) {
      _photoFuture = _resolvedStore!.loadPhoto(widget.ref);
    } else {
      _photoFuture = null;
    }
  }

  (int? cacheWidth, int? cacheHeight) _resolveCacheDimensions(
    BuildContext context,
  ) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final rawCacheWidth =
        (widget.width != null && widget.width!.isFinite && widget.width! > 0)
        ? (widget.width! * dpr).round().clamp(1, 2048)
        : null;
    final rawCacheHeight =
        (widget.height != null && widget.height!.isFinite && widget.height! > 0)
        ? (widget.height! * dpr).round().clamp(1, 2048)
        : null;

    if (rawCacheWidth != null && rawCacheHeight != null) {
      if (widget.fit == BoxFit.fill) {
        return (rawCacheWidth, rawCacheHeight);
      }
      if (rawCacheWidth >= rawCacheHeight) {
        return (rawCacheWidth, null);
      }
      return (null, rawCacheHeight);
    }
    return (rawCacheWidth, rawCacheHeight);
  }

  @override
  Widget build(BuildContext context) {
    final trimmed = widget.ref.trim();
    final placeholder = _ReportPhotoPlaceholder(
      width: widget.width,
      height: widget.height,
      placeholder: widget.placeholder,
    );
    final error = _ReportPhotoError(
      width: widget.width,
      height: widget.height,
      errorWidget: widget.errorWidget,
    );

    if (trimmed.isEmpty) {
      return _ClippedPhotoBox(borderRadius: widget.borderRadius, child: error);
    }

    final (cacheWidth, cacheHeight) = _resolveCacheDimensions(context);

    if (!PhotoStore.isPhotoRef(trimmed)) {
      final uri = Uri.tryParse(trimmed);
      final isHttp =
          uri != null && (uri.scheme == 'http' || uri.scheme == 'https');
      if (!isHttp) {
        return _ClippedPhotoBox(
          borderRadius: widget.borderRadius,
          child: error,
        );
      }

      return _ClippedPhotoBox(
        borderRadius: widget.borderRadius,
        child: Image.network(
          trimmed,
          width: widget.width,
          height: widget.height,
          cacheWidth: cacheWidth,
          cacheHeight: cacheHeight,
          fit: widget.fit,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return placeholder;
          },
          errorBuilder: (_, _, _) => error,
        ),
      );
    }

    return _ClippedPhotoBox(
      borderRadius: widget.borderRadius,
      child: FutureBuilder<Uint8List>(
        future: _photoFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return placeholder;
          }
          final bytes = snapshot.data;
          if (snapshot.hasError || bytes == null || bytes.isEmpty) {
            return error;
          }
          return Image.memory(
            bytes,
            width: widget.width,
            height: widget.height,
            cacheWidth: cacheWidth,
            cacheHeight: cacheHeight,
            fit: widget.fit,
            errorBuilder: (_, _, _) => error,
          );
        },
      ),
    );
  }
}

class _ClippedPhotoBox extends StatelessWidget {
  const _ClippedPhotoBox({this.borderRadius, required this.child});

  final BorderRadius? borderRadius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius;
    if (radius == null) return child;
    return ClipRRect(borderRadius: radius, child: child);
  }
}

class _ReportPhotoPlaceholder extends StatelessWidget {
  const _ReportPhotoPlaceholder({
    required this.width,
    required this.height,
    this.placeholder,
  });

  final double? width;
  final double? height;
  final Widget? placeholder;

  @override
  Widget build(BuildContext context) {
    return placeholder ??
        SizedBox(
          width: width,
          height: height,
          child: const Center(
            child: SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        );
  }
}

class _ReportPhotoError extends StatelessWidget {
  const _ReportPhotoError({
    required this.width,
    required this.height,
    this.errorWidget,
  });

  final double? width;
  final double? height;
  final Widget? errorWidget;

  @override
  Widget build(BuildContext context) {
    return errorWidget ??
        Container(
          width: width,
          height: height,
          color: AppColors.surfaceVariant,
          alignment: Alignment.center,
          child: const Icon(
            Icons.broken_image_outlined,
            color: AppColors.muted,
          ),
        );
  }
}
