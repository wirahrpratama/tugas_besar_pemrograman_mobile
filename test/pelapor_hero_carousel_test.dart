import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sifasilitas/screens/home/widgets/pelapor_hero_carousel.dart';
import 'package:sifasilitas/theme/app_theme.dart';

void main() {
  testWidgets('Each carousel slide loads its matching banner image', (
    tester,
  ) async {
    Finder imageFor(String assetName) => find.byWidgetPredicate((widget) {
      if (widget is! Image) return false;
      final imageProvider = widget.image;
      return imageProvider is AssetImage &&
          imageProvider.assetName == assetName;
    });
    final controller = PageController();
    var currentPage = 0;
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: Center(
              child: SizedBox(
                width: 328,
                child: PelaporHeroCarousel(
                  controller: controller,
                  currentPage: currentPage,
                  onPageChanged: (page) => setState(() {
                    currentPage = page;
                  }),
                  onScanQr: () {},
                  onSelectRoom: () {},
                  onViewHistory: () {},
                  onShowAllCategories: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(imageFor('assets/images/technician_banner.png'), findsOneWidget);
    expect(find.text('AC tidak dingin?'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-280, 0));
    await tester.pumpAndSettle();
    expect(find.text('Foto kerusakan dikenali AI'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const ValueKey('hero-carousel-dot-1'))).width,
      18,
    );
    expect(
      imageFor('assets/images/ai_classification_input_banner.jpg'),
      findsOneWidget,
    );

    await tester.drag(find.byType(PageView), const Offset(-280, 0));
    await tester.pumpAndSettle();
    expect(find.text('Progres teknisi terpantau'), findsOneWidget);
    expect(
      imageFor('assets/images/repair_progress_banner.jpg'),
      findsOneWidget,
    );
  });
}
