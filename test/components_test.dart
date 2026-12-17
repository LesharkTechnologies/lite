import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/features/system/system_screens.dart';
import 'package:ispilo_lite/theme/app_theme.dart';
import 'package:ispilo_lite/widgets/entity_card.dart';
import 'package:ispilo_lite/widgets/skeletons.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('all entity adapters render through one card body', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ListView(
            children: [
              EntityCard(
                data: EntityCardData.isp(
                  id: 'isp-1',
                  title: 'Mwangaza Fibre',
                  verified: true,
                  rating: const RatingValue(score: 4.8, count: 42),
                  meta: const ['Westlands', 'Fibre'],
                  chips: const ['Available today', 'Free survey'],
                  price: const PriceValue(amount: 2500, suffix: '/mo'),
                  availability: const Availability(label: 'Available today'),
                ),
              ),
              EntityCard(
                data: EntityCardData.technician(
                  id: 'tech-1',
                  title: 'Brian Otieno',
                  meta: const ['Installation', '2.1 km away'],
                ),
              ),
              EntityCard(
                data: EntityCardData.customer(
                  id: 'customer-1',
                  title: 'Amina Hassan',
                  meta: const ['Westlands'],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Mwangaza Fibre'), findsOneWidget);
    expect(find.text('Verified'), findsOneWidget);
    expect(find.text('4.8'), findsOneWidget);
    expect(find.text('KES 2,500 /mo'), findsOneWidget);
    expect(find.text('Brian Otieno'), findsOneWidget);
    expect(find.text('Amina Hassan'), findsOneWidget);
  });

  testWidgets('entity card rejects non-allowlisted avatar URLs', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: EntityCard(
            data: EntityCardData.isp(
              id: 'isp-evil',
              title: 'Unknown Provider',
              imageUrl: 'http://evil.example/logo.png',
            ),
          ),
        ),
      ),
    );

    expect(find.byType(Image), findsNothing);
    expect(find.text('UP'), findsOneWidget);
  });

  testWidgets('offline state exposes one primary recovery action', (
    tester,
  ) async {
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: OfflineScreen(onRetry: () => retries++, onViewSaved: () {}),
      ),
    );

    expect(find.text("You're offline"), findsOneWidget);
    expect(find.text('View saved data'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    expect(retries, 1);
  });

  testWidgets('launch fallback mirrors the home skeleton', (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const LaunchFallbackScreen()),
    );

    expect(find.text('Preparing your workspace'), findsOneWidget);
    expect(find.byType(EntityCardSkeleton), findsNWidgets(2));
  });
}
