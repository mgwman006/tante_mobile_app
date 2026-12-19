import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tante/features/landlord/pages/create_rental_unit_flow_page.dart';
import 'package:tante/features/landlord/pages/landlord_units_page.dart';
import 'package:tante/features/landlord/widgets/image_manager.dart';
import 'package:tante/services/tante_api.dart';

const session = AuthSession(
  phoneNumber: '123',
  token: 'token',
  userId: 42,
  role: 'Landlord',
);

Map<String, dynamic> unit({int id = 1, String number = 'A1'}) => {
  'id': id,
  'unitNumber': number,
  'propertyName': 'Green Court',
  'type': 'SELF_CONTAINED',
  'status': 'AVAILABLE',
  'numberOfBedrooms': 2,
  'numberOfBathrooms': 1,
  'roomSize': 40,
  'sizeUnit': 'sqm',
  'rentAmount': 850000,
  'isListed': false,
  'location': {
    'address': {
      'streetName': 'Palm Road',
      'district': 'Kinondoni',
      'city': 'Dar',
    },
  },
  'images': <Map<String, dynamic>>[],
};

class FakeUnitsApi extends TanteApi {
  List<Map<String, dynamic>> units = [unit()];
  int calls = 0;
  final List<int> requestedProfiles = [];
  final List<String> tokens = [];
  Completer<List<Map<String, dynamic>>>? pending;
  String? loadError;
  String? advertiseError;
  bool advertiseResult = true;
  int? advertisedId;
  int? uploadedUnit;
  int? uploadedBy;

  @override
  Future<List<Map<String, dynamic>>> getRentalProfileUnits(
    int rentalProfileId,
    String token,
  ) async {
    calls++;
    requestedProfiles.add(rentalProfileId);
    tokens.add(token);
    if (pending != null) return pending!.future;
    if (loadError != null) throw TanteApiException(loadError!);
    return units;
  }

  @override
  Future<bool> advertiseUnit({
    required int unitId,
    required String token,
  }) async {
    advertisedId = unitId;
    tokens.add(token);
    if (advertiseError != null) throw TanteApiException(advertiseError!);
    return advertiseResult;
  }

  @override
  Future<List<Map<String, dynamic>>> getRentalProfiles(
    AuthSession session,
  ) async => [
    {'id': 7, 'name': 'My rentals'},
  ];

  @override
  Future<Map<String, dynamic>> uploadUnitImage({
    required int unitId,
    required List<int> bytes,
    required String fileName,
    String? contentType,
    required int createdByUserId,
    required String token,
  }) async {
    uploadedUnit = unitId;
    uploadedBy = createdByUserId;
    tokens.add(token);
    return {'id': 4, 'url': 'https://example.test/new.png'};
  }
}

Widget page(
  FakeUnitsApi api, {
  ImageFilesPicker? picker,
  int profileId = 7,
  String listingAppBaseUrl = '',
}) => MaterialApp(
  home: LandlordUnitsPage(
    api: api,
    session: session,
    rentalProfileId: profileId,
    profileName: 'My rentals',
    pickImages: picker,
    listingAppBaseUrl: listingAppBaseUrl,
  ),
);

void main() {
  testWidgets('loads, surfaces error, retries and refreshes', (tester) async {
    final api = FakeUnitsApi()..pending = Completer();
    await tester.pumpWidget(page(api));
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    api.pending!.completeError(const TanteApiException('Units unavailable'));
    api.pending = null;
    await tester.pumpAndSettle();
    expect(find.text('Units unavailable'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Green Court | Unit A1'), findsOneWidget);
    expect(api.requestedProfiles, [7, 7]);
    expect(api.tokens, ['token', 'token']);
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    expect(api.calls, 3);
  });

  testWidgets('ignores a stale response after changing profile', (
    tester,
  ) async {
    final first = Completer<List<Map<String, dynamic>>>();
    final second = Completer<List<Map<String, dynamic>>>();
    final api = FakeUnitsApi()..pending = first;
    await tester.pumpWidget(page(api));
    api.pending = second;
    await tester.pumpWidget(page(api, profileId: 8));
    second.complete([unit(number: 'B2')]);
    await tester.pumpAndSettle();
    expect(find.text('Green Court | Unit B2'), findsOneWidget);
    first.complete([unit(number: 'A1')]);
    await tester.pumpAndSettle();
    expect(find.text('Green Court | Unit B2'), findsOneWidget);
    expect(find.text('Green Court | Unit A1'), findsNothing);
    expect(api.requestedProfiles, [7, 8]);
  });

  testWidgets('shows card fields and searches unit, type and address', (
    tester,
  ) async {
    final api = FakeUnitsApi();
    await tester.pumpWidget(page(api));
    await tester.pumpAndSettle();
    expect(find.text('Manage every unit for My rentals.'), findsNothing);
    expect(find.byTooltip('Refresh'), findsOneWidget);
    final addButton = tester.getRect(
      find.ancestor(
        of: find.text('Add rental unit'),
        matching: find.byType(FilledButton),
      ),
    );
    final searchField = tester.getSize(find.byType(TextField));
    expect(addButton.height, lessThanOrEqualTo(48));
    expect(searchField.height, lessThan(56));
    expect(find.text('AVAILABLE'), findsOneWidget);
    expect(find.text('Palm Road, Kinondoni, Dar'), findsOneWidget);
    expect(find.text('self contained'), findsOneWidget);
    expect(find.text('2 bed · 1 bath · 40 sqm'), findsOneWidget);
    expect(find.text('TZS 850,000 / month'), findsOneWidget);
    expect(find.text('Not advertised'), findsOneWidget);
    for (final query in ['a1', 'GREEN', 'self contained', 'kinondoni']) {
      await tester.enterText(find.byType(TextField), query);
      await tester.pump();
      expect(find.text('Green Court | Unit A1'), findsOneWidget);
    }
    await tester.enterText(find.byType(TextField), 'missing');
    await tester.pump();
    expect(find.text('No rental units match your search.'), findsOneWidget);
  });

  testWidgets('empty state and advertisement errors and result', (
    tester,
  ) async {
    final api = FakeUnitsApi()..units = [];
    await tester.pumpWidget(page(api));
    await tester.pumpAndSettle();
    expect(
      find.text('You have not added any rental units yet.'),
      findsOneWidget,
    );
    api.units = [unit()];
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    api.advertiseError = 'Cannot advertise';
    await tester.ensureVisible(find.text('Advertise'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Advertise'));
    await tester.pumpAndSettle();
    expect(find.text('Cannot advertise'), findsOneWidget);
    expect(find.text('Not advertised'), findsOneWidget);
    api.advertiseError = null;
    api.advertiseResult = false;
    await tester.tap(find.text('Advertise'));
    await tester.pumpAndSettle();
    expect(find.text('Unit was not advertised.'), findsOneWidget);
    expect(find.text('Not advertised'), findsOneWidget);
    api.advertiseResult = true;
    await tester.tap(find.text('Advertise'));
    await tester.pumpAndSettle();
    expect(api.advertisedId, 1);
    expect(find.text('Advertised'), findsOneWidget);
    expect(find.text('Advertise'), findsNothing);
  });

  testWidgets('sharing requires a configured listing site', (tester) async {
    final api = FakeUnitsApi();
    await tester.pumpWidget(page(api));
    await tester.pumpAndSettle();
    final shareButton = find.widgetWithText(TextButton, 'Share');
    expect(tester.widget<TextButton>(shareButton).onPressed, isNull);

    await tester.pumpWidget(
      page(api, listingAppBaseUrl: 'https://homes.example'),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(shareButton);
    await tester.pumpAndSettle();
    await tester.tap(shareButton);
    await tester.pumpAndSettle();
    expect(find.text('Share rental unit'), findsOneWidget);
    expect(find.text('https://homes.example/units/1'), findsOneWidget);
  });

  testWidgets('uses primary cover and uploads images via dialog', (
    tester,
  ) async {
    final api = FakeUnitsApi();
    api.units.first['images'] = [
      {'id': 1, 'url': 'https://example.test/first.png'},
      {
        'id': 2,
        'url': '',
        'imageUrl': 'https://example.test/primary.png',
        'primaryImage': true,
      },
    ];
    await tester.pumpWidget(
      page(
        api,
        picker: () async => [
          PickedImageFile(
            name: 'new.png',
            bytes: Uint8List.fromList([1, 2]),
            mimeType: 'image/png',
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final image = tester.widget<Image>(find.byType(Image).first);
    expect(
      (image.image as NetworkImage).url,
      'https://example.test/primary.png',
    );
    await tester.ensureVisible(find.text('Photos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Photos'));
    await tester.pumpAndSettle();
    expect(find.text('Unit A1 images'), findsOneWidget);
    await tester.tap(find.text('Select images'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Upload 1 image'));
    await tester.pumpAndSettle();
    expect(api.uploadedUnit, 1);
    expect(api.uploadedBy, 42);
    expect(api.tokens.last, 'token');
  });

  testWidgets('opens flow with profile and refreshes only on true', (
    tester,
  ) async {
    final api = FakeUnitsApi();
    await tester.pumpWidget(page(api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add rental unit'));
    await tester.pumpAndSettle();
    final flow = tester.widget<CreateRentalUnitFlowPage>(
      find.byType(CreateRentalUnitFlowPage),
    );
    expect(flow.initialRentalProfileId, 7);
    expect(flow.returnToUnits, isTrue);
    expect(flow.session, same(session));
    Navigator.of(
      tester.element(find.byType(CreateRentalUnitFlowPage)),
    ).pop(false);
    await tester.pumpAndSettle();
    expect(api.calls, 1);
    await tester.tap(find.text('Add rental unit'));
    await tester.pumpAndSettle();
    Navigator.of(
      tester.element(find.byType(CreateRentalUnitFlowPage)),
    ).pop(true);
    await tester.pumpAndSettle();
    expect(api.calls, 2);
  });
}
