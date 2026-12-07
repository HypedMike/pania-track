import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pania/core/theme/app_theme.dart';
import 'package:pania/core/ui/widgets.dart';

void main() {
  Future<void> show(WidgetTester tester, {String? title, Widget? action, String label = 'Trails'}) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: PageScaffold(onBack: () {}, backLabel: label, title: title, action: action, body: const SizedBox()),
      ),
    );
  }

  double labelHeight(WidgetTester tester, String label) => tester.getSize(find.text(label)).height;

  testWidgets('the back label stays on one line, with or without a title and an action', (tester) async {
    await show(tester);
    final oneLine = labelHeight(tester, 'Trails');
    expect(oneLine, lessThan(25));

    await show(tester, title: 'Overview', action: const Icon(Icons.edit));
    expect(labelHeight(tester, 'Trails'), oneLine);
    expect(find.text('Overview'), findsOneWidget);

    await show(tester, action: const Text('Edit  Export'), label: 'A very long trail name that cannot fit here');
    expect(labelHeight(tester, 'A very long trail name that cannot fit here'), oneLine);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a long title is cut with an ellipsis instead of pushing the back button', (tester) async {
    await show(tester, title: 'A very long title for a narrow screen indeed');
    expect(tester.takeException(), isNull);
    expect(labelHeight(tester, 'Trails'), lessThan(25));
  });
}
