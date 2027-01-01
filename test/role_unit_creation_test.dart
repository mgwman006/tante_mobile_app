import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tante/features/landlord/pages/create_rental_unit_flow_page.dart';
import 'package:tante/features/landlord/pages/create_unit_page.dart';
import 'package:tante/features/landlord/pages/landlord_units_page.dart';
import 'package:tante/features/landlord/pages/property_details_page.dart';
import 'package:tante/services/tante_api.dart';

http.Response ok(Object? data) =>
    http.Response(jsonEncode({'success': true, 'data': data}), 200);

AuthSession session(String role) =>
    AuthSession(phoneNumber: '123', token: 'token', userId: 12, role: role);

void main() {
  for (final role in ['Agent', 'Landlord']) {
    final agent = role == 'Agent';
    final profilePath = agent ? 'agents' : 'owners';
    final unitRole = agent ? 'agent' : 'owner';

    testWidgets('$role creates a unit and opens its role-specific units', (
      tester,
    ) async {
      final requests = <http.Request>[];
      final createdProfiles = <int>[];
      final api = TanteApi(
        client: MockClient((request) async {
          requests.add(request);
          final path = request.url.path;
          if (path.endsWith('/v1/$profilePath/12/0')) {
            return ok([
              {
                'id': 27,
                'name': 'My profile',
                'type': agent ? 'AGENT' : 'OWNER',
                'userAccountId': 12,
              },
            ]);
          }
          if (path.endsWith('/v1/properties/search')) {
            return ok({
              'items': [
                {'id': 31, 'name': 'Green Court'},
              ],
              'page': 0,
              'totalPages': 1,
              'totalElements': 1,
              'hasNext': false,
              'hasPrevious': false,
            });
          }
          if (path.endsWith('/v1/properties/31')) {
            return ok({
              'id': 31,
              'name': 'Green Court',
              'buildings': [
                {'id': 41, 'name': 'Block A', 'numberOfFloors': 0},
              ],
            });
          }
          if (path.endsWith('/v1/units/building/41')) {
            return ok({'id': 51, 'unitNumber': 'A1'});
          }
          if (path.endsWith('/v1/units/$unitRole/27')) return ok([]);
          throw StateError('Unexpected request: $path');
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: CreateRentalUnitFlowPage(
            session: session(role),
            api: api,
            onUnitCreated: createdProfiles.add,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Green');
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Green Court'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Block A'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('new-unit-number')),
        'A1',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('new-unit-rent')));
      await tester.enterText(
        find.byKey(const ValueKey('new-unit-rent')),
        '100',
      );
      await tester.tap(find.text('Create unit'));
      await tester.pumpAndSettle();
      expect(find.text('Home added'), findsOneWidget);
      expect(createdProfiles, [27]);
      final post = requests.singleWhere(
        (r) => r.url.path.endsWith('/v1/units/building/41'),
      );
      final body = jsonDecode(post.body) as Map<String, dynamic>;
      expect(body['${unitRole}Id'], 27);
      expect(body.containsKey(agent ? 'ownerId' : 'agentId'), isFalse);
      expect(body.containsKey('rentalProfileId'), isFalse);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byType(LandlordUnitsPage), findsOneWidget);
      expect(
        requests.any((r) => r.url.path.endsWith('/v1/units/$unitRole/27')),
        isTrue,
      );
      expect(
        requests.any((r) => r.url.path.contains('/v1/rentalprofiles/')),
        isFalse,
      );
    });

    test(
      '$role property creation sends the backend registration fields',
      () async {
        late http.Request request;
        final api = TanteApi(
          client: MockClient((value) async {
            request = value;
            return ok({'id': 1});
          }),
        );
        final create = agent ? api.createAgentProperty : api.createProperty;
        await create(
          rentalProfileId: 27,
          createdByUserId: 12,
          token: 'token',
          name: 'Home',
          type: 'STAND_ALONE_HOUSE',
          numberOfBuildings: 1,
          address: {'streetName': 'Main'},
        );
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(request.url.path, endsWith('/v1/properties/rental-profile/27'));
        expect(body['registeredBy'], agent ? 'AGENT' : 'OWNER');
        expect(body['createdByUserAccountId'], 12);
        expect(body.containsKey('createdByUserId'), isFalse);
      },
    );

    testWidgets('$role can create a dedicated profile from the empty state', (
      tester,
    ) async {
      final requests = <http.Request>[];
      final api = TanteApi(
        client: MockClient((request) async {
          requests.add(request);
          if (request.method == 'GET') return ok([]);
          return ok({'id': 27, 'name': 'New profile'});
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: CreateRentalUnitFlowPage(session: session(role), api: api),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('Create ${agent ? 'agent' : 'owner'} profile'),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Rental profile name'),
        'New profile',
      );
      await tester.tap(find.text('Create profile'));
      await tester.pumpAndSettle();
      expect(
        find.text('Choose an existing property or create a new one.'),
        findsOneWidget,
      );
      final post = requests.singleWhere((r) => r.method == 'POST');
      expect(post.url.path, endsWith('/v1/$profilePath'));
      final body = jsonDecode(post.body) as Map<String, dynamic>;
      expect(body['userAccountId'], 12);
      expect(body['subscriptionPackage'], 'INDIVIDUAL');
      expect(body['name'], 'New profile');
    });

    testWidgets('$role profile loading errors are shown and retried', (
      tester,
    ) async {
      var fail = true;
      final api = TanteApi(
        client: MockClient((request) async {
          if (fail) {
            return http.Response(
              jsonEncode({'message': 'Profiles unavailable'}),
              503,
            );
          }
          return ok([]);
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: CreateRentalUnitFlowPage(session: session(role), api: api),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Profiles unavailable'), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(
        find.text('Create ${agent ? 'agent' : 'owner'} profile'),
        findsOneWidget,
      );
    });

    testWidgets('$role can switch profiles', (tester) async {
      final api = TanteApi(
        client: MockClient(
          (request) async => ok([
            {
              'id': 27,
              'name': 'First profile',
              'type': agent ? 'AGENT' : 'OWNER',
              'userAccountId': 12,
            },
            {
              'id': 28,
              'name': 'Second profile',
              'type': agent ? 'AGENT' : 'OWNER',
              'userAccountId': 12,
            },
          ]),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: CreateRentalUnitFlowPage(session: session(role), api: api),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Switch service'));
      await tester.pumpAndSettle();
      final service = tester.widget<ListTile>(
        find.widgetWithText(ListTile, agent ? 'AgentApp' : 'OwnerApp'),
      );
      expect((service.trailing! as Icon).icon, Icons.check_circle_rounded);
      await tester.ensureVisible(find.text(agent ? 'AgentApp' : 'OwnerApp'));
      await tester.tap(find.text(agent ? 'AgentApp' : 'OwnerApp'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Switch rental profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Second profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Switch rental profile'));
      await tester.pumpAndSettle();
      final tile = tester.widget<ListTile>(
        find.widgetWithText(ListTile, 'Second profile'),
      );
      expect(tile.trailing, isA<Icon>());
    });

    testWidgets('$role property entry passes the correct unit role', (
      tester,
    ) async {
      final api = TanteApi(
        client: MockClient(
          (request) async => ok({
            'id': 31,
            'name': 'Green Court',
            'buildings': [
              {'id': 41, 'name': 'Block A', 'numberOfFloors': 0, 'units': []},
            ],
          }),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PropertyDetailsPage(
            propertyId: 31,
            rentalProfileId: 27,
            api: api,
            token: 'token',
            isAgent: agent,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Add unit').first);
      await tester.tap(find.text('Add unit').first);
      await tester.pumpAndSettle();
      final page = tester.widget<CreateUnitPage>(find.byType(CreateUnitPage));
      expect(page.isAgent, agent);
      expect(page.rentalProfileId, 27);
    });
  }

  test(
    'owner profile endpoints use dedicated DTOs and validate list shape',
    () async {
      final requests = <http.Request>[];
      final api = TanteApi(
        client: MockClient((request) async {
          requests.add(request);
          if (request.method == 'POST') return ok({'id': 27});
          return ok({'wrong': 'shape'});
        }),
      );
      await api.createOwnerProfile(
        session: session('Landlord'),
        name: ' Home ',
        phoneNumber: '123',
        subscriptionPackage: 'INDIVIDUAL',
        viewingServiceFee: 0,
      );
      expect(requests.first.url.path, endsWith('/v1/owners'));
      expect(jsonDecode(requests.first.body), {
        'name': 'Home',
        'phoneNumber': '123',
        'userAccountId': 12,
        'subscriptionPackage': 'INDIVIDUAL',
        'viewingServiceFee': 0,
      });
      await expectLater(
        api.getOwnerProfiles(session('Landlord')),
        throwsA(isA<TanteApiException>()),
      );
    },
  );
}
