import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ispilo_lite/features/mall/data/mall_models.dart';
import 'package:ispilo_lite/features/mall/mall_shell_screen.dart';
import 'package:ispilo_lite/features/mall/providers.dart';

void main() {
  testWidgets('MallShellScreen shows gated placeholder when disabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [mallEnabledProvider.overrideWithValue(false)],
        child: const MaterialApp(home: MallShellScreen()),
      ),
    );

    expect(
      find.text('ISPilo Mall is currently disabled in this build.'),
      findsOneWidget,
    );
  });

  testWidgets('MallShellScreen renders discovery snapshot when enabled', (
    tester,
  ) async {
    const snapshot = MallDiscoverySnapshot(
      categories: [
        MallCategory(id: 'c1', slug: 'routers', name: 'Routers'),
      ],
      shops: [
        MallShopSummary(
          id: 's1',
          shopNumber: 'ML-100001',
          slug: 'machakos-fiber',
          name: 'Machakos Fiber Hub',
          description: 'Carrier-grade MikroTik stock',
          shopState: 'active',
          reviewState: 'approved',
        ),
      ],
      listings: [
        MallListingSummary(
          id: 'l1',
          shopId: 's1',
          title: 'MikroTik RB5009UG+S+IN',
          condition: 'new',
          priceMinor: 3250000,
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mallEnabledProvider.overrideWithValue(true),
          mallDiscoveryProvider.overrideWith((ref) async => snapshot),
        ],
        child: const MaterialApp(home: MallShellScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Routers'), findsOneWidget);
    expect(find.text('Machakos Fiber Hub'), findsOneWidget);
    expect(find.text('MikroTik RB5009UG+S+IN'), findsOneWidget);
    expect(find.text('KES 32500'), findsOneWidget);
  });
}
