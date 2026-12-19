import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tante/features/landlord/dialogs/create_building_dialog.dart';

void main() {
  testWidgets('building form is wide, scrollable and validates its fields', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    BuildingFormValues? result;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 52),
            ),
          ),
        ),
        home: Scaffold(
          body: TextButton(
            onPressed: () async {
              result = await showDialog<BuildingFormValues>(
                context: tester.element(find.text('Open')),
                builder: (_) => const CreateBuildingDialog(initialNumber: 3),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(4));
    expect(tester.getSize(fields.first).width, greaterThanOrEqualTo(235));
    String? label(int index) => tester
        .widget<TextField>(
          find.descendant(
            of: fields.at(index),
            matching: find.byType(TextField),
          ),
        )
        .decoration
        ?.labelText;
    expect(label(0), 'Building or block name');
    expect(label(1), 'Building or block number');
    expect(tester.widget<TextFormField>(fields.at(1)).initialValue, '3');
    expect(label(2), 'Floors above ground');
    expect(label(3), 'Description');

    tester.view.viewInsets = const FakeViewPadding(bottom: 220);
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(FilledButton, 'Add building or block'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Enter a name.'), findsOneWidget);
    await tester.enterText(fields.at(0), ' Block C ');
    await tester.enterText(fields.at(1), '0');
    await tester.enterText(fields.at(2), '-1');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(FilledButton, 'Add building or block'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid building number.'), findsOneWidget);
    expect(find.text('Enter a valid floor count.'), findsOneWidget);

    await tester.enterText(fields.at(1), '3');
    await tester.enterText(fields.at(2), '2');
    await tester.ensureVisible(fields.at(3));
    await tester.enterText(fields.at(3), ' Near the gate ');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(FilledButton, 'Add building or block'),
    );
    await tester.pumpAndSettle();
    expect(result?.name, 'Block C');
    expect(result?.number, 3);
    expect(result?.numberOfFloors, 2);
    expect(result?.description, 'Near the gate');
    expect(tester.takeException(), isNull);
  });
}
