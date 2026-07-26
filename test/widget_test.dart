import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:vectorlab_cientside_flutter_app/main.dart';

void main() {
  testWidgets('VectorLab shell shows Study tab', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: VectorLabApp()));
    await tester.pump(); // bootstrap microtask
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Study'), findsWidgets);
    expect(find.text('Community'), findsOneWidget);
    expect(find.text('Rankings'), findsOneWidget);
    expect(find.text('Exams'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
  });
}
