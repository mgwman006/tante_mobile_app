import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tante/features/landlord/widgets/unit_share_dialog.dart';

void main() {
  test('unit links require a configured public HTTP URL', () {
    expect(unitListingUrl(4, baseUrl: ''), isNull);
    expect(unitListingUrl(4, baseUrl: 'not-a-url'), isNull);
    expect(
      unitListingUrl(4, baseUrl: 'https://homes.example/base/'),
      'https://homes.example/base/units/4',
    );
  });

  testWidgets('share dialog copies and shares the edited post', (tester) async {
    String? copied;
    Map<dynamic, dynamic>? shared;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    const channel = MethodChannel('dev.fluttercommunity.plus/share');
    messenger.setMockMethodCallHandler(channel, (call) async {
      shared = call.arguments as Map;
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      messenger.setMockMethodCallHandler(channel, null);
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TextButton(
            onPressed: () {
              showDialog<void>(
                context: tester.element(find.text('Open')),
                builder: (_) => const UnitShareDialog(
                  unit: {
                    'unitNumber': 'A2',
                    'propertyName': 'Green Court',
                    'type': 'FLAT',
                    'numberOfBedrooms': 2,
                    'numberOfBathrooms': 1,
                    'rentAmount': 850000,
                  },
                  address: 'Dar es Salaam',
                  url: 'https://homes.example/units/4',
                ),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final initialCaption = tester
        .widget<TextField>(find.byType(TextField))
        .controller!
        .text;
    expect(initialCaption, contains('🏠 Green Court — Unit A2'));
    expect(initialCaption, contains('📍 Dar es Salaam'));
    expect(initialCaption, contains('🛏️ 2 bed'));
    expect(initialCaption, contains('💰 TZS 850,000 per month'));

    await tester.enterText(find.byType(TextField), 'Updated caption');
    // Click Copy post button
    await tester.tap(find.widgetWithText(TextButton, 'Copy post'));
    await tester.pump();
    expect(copied, 'Updated caption\n\nhttps://homes.example/units/4');
    expect(find.text('Post copied.'), findsOneWidget);

    // Click Copy link button
    await tester.tap(find.widgetWithText(TextButton, 'Copy link'));
    await tester.pump();
    expect(copied, 'https://homes.example/units/4');

    // Click Share button
    await tester.tap(find.widgetWithText(FilledButton, 'Share'));
    await tester.pumpAndSettle();
    expect(shared?['title'], 'Green Court — Unit A2');
    expect(shared?['text'], 'Updated caption\n\nhttps://homes.example/units/4');
    expect(shared?['originWidth'], isNotNull);
  });
}
