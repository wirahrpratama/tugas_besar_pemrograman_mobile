import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sifasilitas/theme/app_colors.dart';
import 'package:sifasilitas/theme/app_priority_style.dart';

void main() {
  test('AppPriorityStyle.of memetakan seluruh level prioritas standar', () {
    final darurat = AppPriorityStyle.of(' DARURAT ');
    expect(darurat.label, 'Darurat');
    expect(darurat.background, AppColors.dangerContainer);
    expect(darurat.foreground, AppColors.dangerOnContainer);
    expect(darurat.icon, Icons.priority_high);

    final tinggi = AppPriorityStyle.of('tinggi');
    expect(tinggi.label, 'Tinggi');
    expect(tinggi.background, AppColors.warningContainer);
    expect(tinggi.foreground, AppColors.warningOnContainer);

    final sedang = AppPriorityStyle.of('Sedang');
    expect(sedang.label, 'Sedang');
    expect(sedang.background, AppColors.infoContainer);
    expect(sedang.foreground, AppColors.info);

    final rendah = AppPriorityStyle.of('rendah');
    expect(rendah.label, 'Rendah');
    expect(rendah.background, AppColors.successContainer);
    expect(rendah.foreground, AppColors.primaryOnContainer);
  });

  test(
    'AppPriorityStyle.of menangani nilai kosong dan tidak dikenal dengan aman',
    () {
      final empty = AppPriorityStyle.of('   ');
      expect(empty.label, '-');
      expect(empty.background, AppColors.successContainer);

      final custom = AppPriorityStyle.of(' Khusus ');
      expect(custom.label, 'Khusus');
      expect(custom.foreground, AppColors.primaryOnContainer);
    },
  );
}
