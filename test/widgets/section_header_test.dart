import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sifasilitas/widgets/section_header.dart';

void main() {
  testWidgets(
    'SectionHeader merender konstruktor default, compact, dan action',
    (tester) async {
      var tapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const SectionHeader(
                  icon: Icons.person_outline,
                  title: 'INFORMASI AKUN',
                  trailing: Text('Badge'),
                ),
                const SectionHeader.compact(
                  icon: Icons.place_outlined,
                  title: 'Lokasi',
                ),
                SectionHeader.action(
                  title: 'Kategori Layanan',
                  trailingLabel: 'Lihat semua',
                  onTrailingTap: () => tapped = true,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('INFORMASI AKUN'), findsOneWidget);
      expect(find.text('Badge'), findsOneWidget);
      expect(find.text('LOKASI'), findsOneWidget);
      expect(find.text('Kategori Layanan'), findsOneWidget);
      expect(find.text('Lihat semua'), findsOneWidget);

      await tester.tap(find.text('Lihat semua'));
      expect(tapped, isTrue);
    },
  );
}
