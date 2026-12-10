import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gharvest/main.dart';
import 'package:gharvest/widgets/map_landing_background.dart';

void main() {
  testWidgets('App starts with splash screen showing Get Started', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());

    // Splash screen shows the brand and Get Started button
    expect(find.text('GHarvest'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
    expect(
      find.text("Fresh from Ghana's farms to your table."),
      findsOneWidget,
    );
  });

  testWidgets('Transport map background uses the local map image', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MapLandingBackground(child: Text('Transport options')),
      ),
    );

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image == const AssetImage('assets/images/map.jpg'),
      ),
      findsOneWidget,
    );
    expect(find.text('Transport options'), findsOneWidget);
  });
}
