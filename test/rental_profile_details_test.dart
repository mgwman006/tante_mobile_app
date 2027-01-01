import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tante/features/owner/owner_home.dart';
import 'package:tante/features/owner/pages/rental_profile_details_page.dart';
import 'package:tante/services/tante_api.dart';

const session = AuthSession(
  phoneNumber: '123',
  token: 'token',
  userId: 42,
  role: 'Owner',
  memberships: [
    {'organizationId': 9, 'organizationName': 'Acme'},
  ],
);

Map<String, dynamic> profile({int? accountId}) => {
  'id': 7,
  'name': 'My rentals',
  'phoneNumber': '123',
  'email': 'test@example.com',
  'type': 'INDIVIDUAL',
  'viewingServiceFee': 15000,
  'virtualAccountId': accountId,
};

Map<String, dynamic> account() => {
  'id': 11,
  'rentalProfileId': 7,
  'balance': 12345.5,
  'currency': 'TZS',
  'active': true,
  'accountType': 'RENTAL_PROFILE',
};

class FakeProfileApi extends TanteApi {
  Map<String, dynamic> current = profile();
  Completer<Map<String, dynamic>>? pendingProfile;
  String? profileError;
  String? accountError;
  String? createError;
  String? updateError;
  Completer<Map<String, dynamic>>? pendingUpdate;
  int createCalls = 0;
  int accountCalls = 0;
  int profileCalls = 0;
  int typeUpdateCalls = 0;
  bool lagCreatedProfile = false;
  bool accountActive = true;
  double? fee;
  String? type;
  int? organizationId;

  @override
  Future<Map<String, dynamic>> getOwnerProfileDetails(
    int id,
    String token,
  ) async {
    profileCalls++;
    if (pendingProfile != null) return pendingProfile!.future;
    if (profileError != null) throw TanteApiException(profileError!);
    return Map.of(current);
  }

  @override
  Future<Map<String, dynamic>> getRentalProfileVirtualAccount(
    int id,
    String token,
  ) async {
    accountCalls++;
    if (accountError != null) throw TanteApiException(accountError!);
    return {...account(), 'active': accountActive};
  }

  @override
  Future<Map<String, dynamic>> createRentalProfileVirtualAccount(
    int id,
    String token,
  ) async {
    createCalls++;
    if (createError != null) throw TanteApiException(createError!);
    if (!lagCreatedProfile) current['virtualAccountId'] = 11;
    return account();
  }

  @override
  Future<Map<String, dynamic>> updateViewingServiceFee({
    required int rentalProfileId,
    required double viewingServiceFee,
    required String token,
  }) async {
    if (updateError != null) throw TanteApiException(updateError!);
    if (pendingUpdate != null) return pendingUpdate!.future;
    fee = viewingServiceFee;
    current['viewingServiceFee'] = viewingServiceFee;
    return Map.of(current);
  }

  @override
  Future<Map<String, dynamic>> updateRentalProfileType({
    required int rentalProfileId,
    required String rentalProfileType,
    int? organizationId,
    required String token,
  }) async {
    typeUpdateCalls++;
    if (updateError != null) throw TanteApiException(updateError!);
    type = rentalProfileType;
    this.organizationId = organizationId;
    current['type'] = rentalProfileType;
    current['organizationId'] = organizationId;
    return Map.of(current);
  }

  @override
  Future<List<Map<String, dynamic>>> getRentalProfiles(
    AuthSession session,
  ) async => [Map.of(current)];

  @override
  Future<List<Map<String, dynamic>>> getOwnerProfiles(
    AuthSession session,
  ) async => [Map.of(current)];
  @override
  Future<List<Map<String, dynamic>>> getProperties(
    int id,
    String token,
  ) async => [];
  @override
  Future<List<Map<String, dynamic>>> getPropertiesByOwnerId(
    int ownerId,
    String token,
  ) async => [];
  @override
  Future<List<Map<String, dynamic>>> getPropertiesByAgentId(
    int agentId,
  ) async => [];
  @override
  Future<List<Map<String, dynamic>>> getOwnerLeases(
    int id,
    String token,
  ) async => [];
  @override
  Future<List<Map<String, dynamic>>> getViewingBookings(
    int id,
    String token,
  ) async => [];
  @override
  Future<List<Map<String, dynamic>>> getRentalProfileUnits(
    int id,
    String token,
  ) async => [];
  @override
  Future<Map<String, dynamic>> getMonthlyRentCollectionSummary({
    required int rentalProfileId,
    required int month,
    required int year,
    required String token,
  }) async => {
    'month': month,
    'year': year,
    'expectedAmount': 0,
    'paidAmount': 0,
  };
}

Widget details(
  FakeProfileApi api, {
  ValueChanged<Map<String, dynamic>>? onUpdated,
  AuthSession user = session,
}) => MaterialApp(
  home: RentalProfileDetailsPage(
    api: api,
    session: user,
    profileId: 7,
    onProfileUpdated: onUpdated ?? (_) {},
  ),
);

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('owner profile displays the backend subscription package', (
    tester,
  ) async {
    final api = FakeProfileApi()
      ..current = {
        ...profile(),
        'type': 'OWNER',
        'subscriptionPackage': 'BUSINESS',
      };
    await tester.pumpWidget(details(api));
    await tester.pumpAndSettle();
    expect(find.text('Business'), findsOneWidget);
  });

  test(
    'profile mutations and Ewallet routes follow backend contracts',
    () async {
      final requests = <http.Request>[];
      final api = TanteApi(
        payApiBaseUrl: 'https://pay.example.test/',
        client: MockClient((request) async {
          requests.add(request);
          final data = request.url.path.contains('virtual-account')
              ? account()
              : profile();
          return http.Response(
            jsonEncode({'success': true, 'data': data}),
            200,
          );
        }),
      );
      await api.updateViewingServiceFee(
        rentalProfileId: 7,
        viewingServiceFee: 25.5,
        token: 'token',
      );
      await api.updateRentalProfileType(
        rentalProfileId: 7,
        rentalProfileType: 'BASIC',
        organizationId: 9,
        token: 'token',
      );
      await api.updateRentalProfileType(
        rentalProfileId: 7,
        rentalProfileType: 'INDIVIDUAL',
        token: 'token',
      );
      await api.createRentalProfileVirtualAccount(7, 'token');
      await api.getRentalProfileVirtualAccount(7, 'token');
      expect(requests.map((r) => r.method), [
        'PATCH',
        'PATCH',
        'PATCH',
        'POST',
        'GET',
      ]);
      expect(
        requests[0].url.path,
        '/rent-manager/v1/rentalprofiles/7/viewing-service-fee',
      );
      expect(jsonDecode(requests[0].body), {'viewingServiceFee': 25.5});
      expect(requests[1].url.path, '/rent-manager/v1/rentalprofiles/7/type');
      expect(jsonDecode(requests[1].body), {
        'subscriptionPackage': 'BASIC',
        'organizationId': 9,
      });
      expect(jsonDecode(requests[2].body), {
        'subscriptionPackage': 'INDIVIDUAL',
      });
      expect(
        requests[3].url.path,
        '/rent-manager/v1/rentalprofiles/7/virtual-account',
      );
      expect(requests[3].body, isEmpty);
      expect(
        requests[4].url.toString(),
        'https://pay.example.test/v1/virtual-accounts/rental-profile/7',
      );
      for (final request in requests) {
        expect(request.headers['Authorization'], 'Bearer token');
      }
    },
  );

  test('API rejects invalid responses and surfaces server errors', () async {
    final api = TanteApi(
      payApiBaseUrl: 'https://pay.example.test',
      client: MockClient((request) async {
        if (request.method == 'PATCH') {
          return http.Response(
            jsonEncode({'success': false, 'message': 'Not allowed'}),
            403,
          );
        }
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'id': 11},
          }),
          200,
        );
      }),
    );
    await expectLater(
      api.updateViewingServiceFee(
        rentalProfileId: 7,
        viewingServiceFee: 1,
        token: 'token',
      ),
      throwsA(
        isA<TanteApiException>().having(
          (e) => e.message,
          'message',
          'Not allowed',
        ),
      ),
    );
    await expectLater(
      api.createRentalProfileVirtualAccount(7, 'token'),
      throwsA(isA<TanteApiException>()),
    );
    await expectLater(
      api.getRentalProfileVirtualAccount(7, 'token'),
      throwsA(isA<TanteApiException>()),
    );
    await expectLater(
      TanteApi(payApiBaseUrl: '').getRentalProfileVirtualAccount(7, 'token'),
      throwsA(
        isA<TanteApiException>().having(
          (e) => e.message,
          'message',
          contains('not configured'),
        ),
      ),
    );
    await expectLater(
      api.updateRentalProfileType(
        rentalProfileId: 7,
        rentalProfileType: 'BASIC',
        token: 'token',
      ),
      throwsA(isA<TanteApiException>()),
    );
  });

  test('profile reads and mutations reject incomplete profile DTOs', () async {
    final api = TanteApi(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'success': true,
            'data': {'id': 7},
          }),
          200,
        ),
      ),
    );
    await expectLater(
      api.getOwnerProfileDetails(7, 'token'),
      throwsA(isA<TanteApiException>()),
    );
    await expectLater(
      api.updateViewingServiceFee(
        rentalProfileId: 7,
        viewingServiceFee: 1,
        token: 'token',
      ),
      throwsA(isA<TanteApiException>()),
    );
    await expectLater(
      api.updateRentalProfileType(
        rentalProfileId: 7,
        rentalProfileType: 'INDIVIDUAL',
        token: 'token',
      ),
      throwsA(isA<TanteApiException>()),
    );
  });

  testWidgets('profile loading, error and retry', (tester) async {
    final api = FakeProfileApi()..pendingProfile = Completer();
    await tester.pumpWidget(details(api));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    api.pendingProfile!.completeError(
      const TanteApiException('Profile unavailable'),
    );
    api.pendingProfile = null;
    await tester.pumpAndSettle();
    expect(find.text('Profile unavailable'), findsOneWidget);
    await tester.tap(find.text('Retry profile'));
    await tester.pumpAndSettle();
    expect(find.text('My rentals'), findsOneWidget);
    expect(find.text('Create Ewallet'), findsOneWidget);
  });

  testWidgets('Ewallet creation, refresh and account error', (tester) async {
    final api = FakeProfileApi();
    await tester.pumpWidget(details(api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Ewallet'));
    await tester.pumpAndSettle();
    expect(api.createCalls, 1);
    expect(find.text('TZS 12,345.50'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Create Ewallet'), findsNothing);
    final title = tester.getCenter(find.text('Tante Ewallet'));
    final status = tester.getCenter(find.text('Active'));
    final refresh = find.byTooltip('Refresh Ewallet');
    final refreshPosition = tester.getCenter(refresh);
    expect(status.dx, greaterThan(title.dx));
    expect(refreshPosition.dx, greaterThan(status.dx));
    expect(status.dy, closeTo(title.dy, 1));
    expect(refreshPosition.dy, closeTo(title.dy, 1));
    api.accountError = 'Payment unavailable';
    await tester.tap(refresh);
    await tester.pumpAndSettle();
    expect(find.text('Payment unavailable'), findsOneWidget);
    expect(find.text('TZS 12,345.50'), findsNothing);
    api.accountError = null;
    api.accountActive = false;
    await tester.tap(refresh);
    await tester.pumpAndSettle();
    expect(find.text('TZS 12,345.50'), findsOneWidget);
    expect(find.text('Inactive'), findsOneWidget);
    expect(find.text('Active'), findsNothing);
  });

  testWidgets('uncertain creation requires a profile reload before retry', (
    tester,
  ) async {
    final api = FakeProfileApi()..createError = 'Timed out';
    await tester.pumpWidget(details(api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Ewallet'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Timed out'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Create Ewallet'),
          )
          .onPressed,
      isNull,
    );
    api.current['virtualAccountId'] = 11;
    await tester.tap(find.text('Reload profile'));
    await tester.pumpAndSettle();
    expect(find.text('Create Ewallet'), findsNothing);
    expect(find.text('TZS 12,345.50'), findsOneWidget);
    expect(api.createCalls, 1);
  });

  testWidgets('confirmed Ewallet is retained while profile refresh lags', (
    tester,
  ) async {
    final api = FakeProfileApi()..lagCreatedProfile = true;
    await tester.pumpWidget(details(api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Ewallet'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('profile has not yet reflected it'),
      findsOneWidget,
    );
    expect(find.text('Create Ewallet'), findsNothing);
    expect(find.text('TZS 12,345.50'), findsOneWidget);
    api.current['virtualAccountId'] = 11;
    await tester.tap(find.text('Retry profile'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('profile has not yet reflected it'),
      findsNothing,
    );
    expect(api.createCalls, 1);
  });

  testWidgets('profile actions stay side by side on a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(details(FakeProfileApi()));
    await tester.pumpAndSettle();
    final package = find.widgetWithText(FilledButton, 'Change package');
    final fee = find.widgetWithText(OutlinedButton, 'Change viewing fee');
    await tester.ensureVisible(package);
    await tester.pumpAndSettle();
    final packageRect = tester.getRect(package);
    final feeRect = tester.getRect(fee);
    expect(packageRect.top, feeRect.top);
    expect(packageRect.bottom, feeRect.bottom);
    expect(packageRect.right, lessThan(feeRect.left));
    expect(tester.takeException(), isNull);

    await tester.tap(package);
    await tester.pumpAndSettle();
    expect(find.text('Choose a rental profile package'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(fee);
    await tester.pumpAndSettle();
    expect(find.text('Change viewing service fee'), findsOneWidget);
  });

  testWidgets('fee validation, error and success update the profile', (
    tester,
  ) async {
    final api = FakeProfileApi()..updateError = 'Fee rejected';
    Map<String, dynamic>? updated;
    await tester.pumpWidget(
      details(api, onUpdated: (value) => updated = value),
    );
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Change viewing fee'));
    await tester.enterText(find.byType(TextFormField), '12.345');
    await tester.tap(find.text('Save viewing fee'));
    await tester.pumpAndSettle();
    expect(find.textContaining('two decimal places'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '25.50');
    await tester.tap(find.text('Save viewing fee'));
    await tester.pumpAndSettle();
    expect(find.text('Fee rejected'), findsOneWidget);
    api.updateError = null;
    await tester.tap(find.text('Save viewing fee'));
    await tester.pumpAndSettle();
    expect(api.fee, 25.5);
    expect(updated!['viewingServiceFee'], 25.5);
    await tester.ensureVisible(find.text('TZS 25.50'));
    expect(find.text('TZS 25.50'), findsOneWidget);
  });

  testWidgets(
    'fee save stays open and prevents duplicate submissions while loading',
    (tester) async {
      final api = FakeProfileApi()..pendingUpdate = Completer();
      await tester.pumpWidget(details(api));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Change viewing fee'));
      await tester.enterText(find.byType(TextFormField), '100');
      await tester.tap(find.text('Save viewing fee'));
      await tester.pump();
      expect(find.text('Saving…'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Saving…'))
            .onPressed,
        isNull,
      );
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('Change viewing service fee'), findsOneWidget);
      api.pendingUpdate!.complete({...profile(), 'viewingServiceFee': 100});
      await tester.pumpAndSettle();
      expect(find.text('Change viewing service fee'), findsNothing);
    },
  );

  testWidgets('package requires membership and submits selected organization', (
    tester,
  ) async {
    final api = FakeProfileApi();
    await tester.pumpWidget(details(api));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Change package'));
    await tester.tap(find.text('Update package'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a package'), findsOneWidget);
    await tester.tap(find.text('Package'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Basic · TZS 100,000 / month').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update package'));
    await tester.pumpAndSettle();
    expect(find.text('Select an organization'), findsOneWidget);
    await tester.tap(find.text('Organization').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Acme').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update package'));
    await tester.pumpAndSettle();
    expect(api.type, 'BASIC');
    expect(api.organizationId, 9);
    expect(find.text('Basic'), findsOneWidget);
  });

  testWidgets(
    'paid packages explain the missing organization on a narrow screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const user = AuthSession(
        phoneNumber: '123',
        token: 'token',
        userId: 42,
        role: 'Owner',
      );
      final api = FakeProfileApi();
      await tester.pumpWidget(details(api, user: user));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Change package'));
      await tester.tap(find.text('Package'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Basic · TZS 100,000 / month').last);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Create an organization first'),
        findsOneWidget,
      );
      await tester.tap(find.text('Update package'));
      await tester.pumpAndSettle();
      expect(find.text('Select an organization'), findsOneWidget);
      expect(api.type, isNull);
    },
  );

  for (final ownerId in <int?>[42, 77, null]) {
    testWidgets('shared profile cannot become Individual (owner $ownerId)', (
      tester,
    ) async {
      final api = FakeProfileApi()
        ..current = {
          ...profile(),
          'type': 'BUSINESS',
          'organizationId': 9,
          'userId': ownerId,
        };
      await tester.pumpWidget(details(api));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Change package'));
      expect(
        find.textContaining('ownership is not transferred'),
        findsOneWidget,
      );
      await tester.tap(find.text('Package'));
      await tester.pumpAndSettle();
      final individual = find.byWidgetPredicate(
        (widget) =>
            widget is DropdownMenuItem<String> && widget.value == 'INDIVIDUAL',
      );
      expect(
        tester.widget<DropdownMenuItem<String>>(individual.last).enabled,
        isFalse,
      );
      await tester.tap(
        find.text('Individual · Free').last,
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(api.typeUpdateCalls, 0);
      // Dismiss the dropdown, then cancel the edit without making a request.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(api.typeUpdateCalls, 0);
      expect(api.current['organizationId'], 9);
    });
  }

  testWidgets('shared package changes retain the current organization', (
    tester,
  ) async {
    const user = AuthSession(
      phoneNumber: '123',
      token: 'token',
      userId: 77,
      role: 'Owner',
      memberships: [
        {'organizationId': 9, 'organizationName': 'Acme'},
        {'organizationId': 10, 'organizationName': 'Other'},
      ],
    );
    final api = FakeProfileApi()
      ..current = {
        ...profile(),
        'type': 'BUSINESS',
        'organizationId': 9,
        'userId': 42,
      };
    await tester.pumpWidget(details(api, user: user));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Change package'));
    await tester.tap(find.text('Package'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Basic · TZS 100,000 / month').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Organization').last);
    await tester.pumpAndSettle();
    expect(find.text('Other'), findsNothing);
    await tester.tap(find.text('Acme').last);
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Update package'));
    expect(api.typeUpdateCalls, 1);
    expect(api.type, 'BASIC');
    expect(api.organizationId, 9);
  });

  testWidgets('missing shared organization fails closed', (tester) async {
    final api = FakeProfileApi()
      ..current = {...profile(), 'type': 'BUSINESS', 'userId': 42};
    await tester.pumpWidget(details(api));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Change package'));
    await tester.tap(find.text('Package'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Basic · TZS 100,000 / month').last);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('current organization is unavailable'),
      findsOneWidget,
    );
    await tapVisible(tester, find.text('Update package'));
    expect(api.typeUpdateCalls, 0);
  });

  testWidgets('manager account navigates to details and back with updates', (
    tester,
  ) async {
    final api = FakeProfileApi();
    await tester.pumpWidget(
      MaterialApp(
        home: OwnerHomePage(session: session, api: api),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('My rentals'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Account').last);
    await tester.pumpAndSettle();
    final profileCard = find.ancestor(
      of: find.text('Individual rental profile'),
      matching: find.byType(Card),
    );
    final detailsAction = find.descendant(
      of: profileCard,
      matching: find.widgetWithText(TextButton, 'Details'),
    );
    expect(detailsAction, findsOneWidget);
    expect(find.text('Rental profile details'), findsNothing);
    await tapVisible(tester, detailsAction);
    expect(find.text('Tante Ewallet'), findsOneWidget);
    await tapVisible(tester, find.text('Change package'));
    await tester.tap(find.text('Package'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Basic · TZS 100,000 / month').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Organization').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Acme').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update package'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Switch rental profile'), findsOneWidget);
    expect(find.text('Basic rental profile'), findsOneWidget);
  });
}
