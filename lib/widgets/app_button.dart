import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_icon_size.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';

/// Varian visual [AppButton].
enum AppButtonVariant { primary, secondary, outline, danger, text }

/// Tombol reusable SiFasilitas.
///
/// Membungkus `FilledButton`/`OutlinedButton`/`TextButton` Material dengan
/// gaya yang konsisten (tinggi minimum 48, sudut 10, font Poppins) dan
/// mendukung state loading.
///
/// Contoh:
/// ```dart
/// AppButton(label: 'Masuk', onPressed: _submit, loading: _loading)
/// AppButton(label: 'Batal', variant: AppButtonVariant.outline, onPressed: _cancel)
/// ```
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.icon,
    this.loading = false,
    this.fullWidth = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final IconData? icon;
  final bool loading;
  final bool fullWidth;

  bool get _enabled => !loading && onPressed != null;

  ButtonStyle _style(BuildContext context) {
    final labelStyle = Theme.of(context).textTheme.labelLarge;
    final minSize = fullWidth ? const Size.fromHeight(48) : const Size(0, 48);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
    );
    return switch (variant) {
      AppButtonVariant.danger => FilledButton.styleFrom(
        backgroundColor: AppColors.danger,
        foregroundColor: AppColors.surface,
        minimumSize: minSize,
        shape: shape,
        textStyle: labelStyle,
      ),
      AppButtonVariant.secondary => FilledButton.styleFrom(
        backgroundColor: AppColors.primaryContainer,
        foregroundColor: AppColors.primaryOnContainer,
        minimumSize: minSize,
        shape: shape,
        textStyle: labelStyle,
      ),
      AppButtonVariant.outline => OutlinedButton.styleFrom(
        minimumSize: minSize,
        shape: shape,
        textStyle: labelStyle,
      ),
      AppButtonVariant.text => TextButton.styleFrom(textStyle: labelStyle),
      AppButtonVariant.primary => FilledButton.styleFrom(
        minimumSize: minSize,
        shape: shape,
        textStyle: labelStyle,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final child = _AppButtonLabel(
      label: label,
      icon: icon,
      loading: loading,
      centered: fullWidth,
    );
    final onTap = _enabled ? onPressed : null;

    final Widget button = switch (variant) {
      AppButtonVariant.outline => OutlinedButton(
        onPressed: onTap,
        style: _style(context),
        child: child,
      ),
      AppButtonVariant.text => TextButton(
        onPressed: onTap,
        style: _style(context),
        child: child,
      ),
      _ => FilledButton(onPressed: onTap, style: _style(context), child: child),
    };

    if (!fullWidth) return button;
    return SizedBox(width: double.infinity, child: button);
  }
}

class _AppButtonLabel extends StatelessWidget {
  const _AppButtonLabel({
    required this.label,
    required this.icon,
    required this.loading,
    required this.centered,
  });

  final String label;
  final IconData? icon;
  final bool loading;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final child = loading
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : icon != null
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: AppIconSize.button),
              const SizedBox(width: AppSpacing.sm),
              Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
            ],
          )
        : Text(label);
    return centered ? Center(child: child) : child;
  }
}
