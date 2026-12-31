import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tante/features/listing/agent_details_page.dart';
import 'package:tante/features/listing/listings_page.dart';
import 'package:tante/features/listing/unit_details_page.dart';
import 'package:tante/services/tante_api.dart';

http.Response success(Object? data) =>
    http.Response(jsonEncode({'success': true, 'data': data}), 200);

void main() {
  testWidgets('listing unit requests only linked agents, not owners', (
    tester,
  ) async {
    final requests = <String>[];
    final api = TanteApi(
      client: MockClient((request) async {
        requests.add(request.url.path);
        if (request.url.path == '/property-manager/v1/units/10') {
          return success({
            'id': 10,
            'unitNumber': 'A1',
            'agents': [27],
            'owners': [42],
            'numberOfBedrooms': 2,
            'numberOfBathrooms': 1,
            'numberParkingSpots': 1,
            'rentAmount': 450000,
            'type': 'FLAT',
            'floorNumber': 1,
            'building': {
              'number': 1,
              'property': {
                'name': 'Green House',
                'location': {
                  'address': {'city': 'Dar es Salaam'},
                },
              },
            },
            'images': [],
          });
        }
        if (request.url.path == '/rent-manager/v1/agents/27') {
          return success({
            'id': 27,
            'name': 'Demo Agent',
            'type': 'AGENT',
            'viewingServiceFee': 1500,
          });
        }
        return http.Response('Unexpected request', 404);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(home: UnitDetailsPage(unitId: 10, api: api)),
    );
    await tester.pumpAndSettle();
    expect(requests, contains('/rent-manager/v1/agents/27'));
    expect(requests, isNot(contains('/rent-manager/v1/agents/42')));
    expect(requests.any((path) => path.contains('/rentalprofiles/')), isFalse);
    await tester.scrollUntilVisible(
      find.text('Demo Agent'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Demo Agent'), findsOneWidget);
    expect(find.text('Sign in'), findsNothing);
    expect(find.textContaining('This listing is managed by'), findsNothing);
    expect(find.textContaining('Sign in to choose an agent'), findsNothing);
  });

  for (final hasAgent in [false, true]) {
    testWidgets(
      'signed-out unit shows only sign in when ${hasAgent ? 'agent lookup fails' : 'no agents are listed'}',
      (tester) async {
        final api = TanteApi(
          client: MockClient((request) async {
            if (request.url.path == '/property-manager/v1/units/10') {
              return success({
                'id': 10,
                'unitNumber': 'A1',
                'agents': hasAgent ? [27] : [],
                'owners': [42],
                'numberOfBedrooms': 2,
                'numberOfBathrooms': 1,
                'numberParkingSpots': 1,
                'rentAmount': 450000,
                'type': 'FLAT',
                'floorNumber': 1,
                'building': {
                  'number': 1,
                  'property': {
                    'name': 'Green House',
                    'location': {'address': {}},
                  },
                },
              });
            }
            return http.Response(
              jsonEncode({'success': false, 'message': 'Agent unavailable'}),
              401,
            );
          }),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: UnitDetailsPage(unitId: 10, api: api),
            onGenerateRoute: (settings) => settings.name == '/login'
                ? MaterialPageRoute<AuthSession>(
                    settings: settings,
                    builder: (_) => const Scaffold(body: Text('Login page')),
                  )
                : null,
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Sign in'),
          400,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Sign in'), findsOneWidget);
        expect(find.text('Agent unavailable'), findsNothing);
        expect(find.text('Try loading agent details again'), findsNothing);
        expect(find.textContaining('This listing is managed by'), findsNothing);
        expect(find.textContaining('Sign in to choose an agent'), findsNothing);
        await tester.ensureVisible(find.text('Sign in'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign in'));
        await tester.pumpAndSettle();
        expect(find.text('Login page'), findsOneWidget);
      },
    );
  }

  testWidgets('agent profile forwards an available session token', (
    tester,
  ) async {
    String? authorization;
    final api = TanteApi(
      client: MockClient((request) async {
        if (request.url.path == '/rent-manager/v1/agents/27') {
          authorization = request.headers['Authorization'];
          return success({'id': 27, 'name': 'Demo Agent', 'type': 'AGENT'});
        }
        return success([]);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: AgentDetailsPage(agentId: 27, api: api, token: 'test-token'),
      ),
    );
    await tester.pumpAndSettle();
    expect(authorization, 'Bearer test-token');
    expect(find.text('Demo Agent'), findsOneWidget);
  });

  testWidgets('agent details page loads and displays agent profile', (
    tester,
  ) async {
    final api = TanteApi(
      client: MockClient((request) async {
        if (request.url.path == '/rent-manager/v1/agents/27') {
          return success({
            'id': 27,
            'name': 'Demo Agent',
            'type': 'AGENT',
            'email': 'agent@example.test',
            'phoneNumber': '+255700000000',
            'subscriptionPackage': 'INDIVIDUAL',
            'viewingServiceFee': 1500,
            'virtualAccountId': null,
          });
        }
        // Units endpoint
        return success([
          {
            'id': 31,
            'unitNumber': 'A-1',
            'numberOfBedrooms': 2,
            'numberOfBathrooms': 1,
            'rentAmount': 450000,
            'type': 'FLAT',
            'status': 'AVAILABLE',
            'isListed': true,
            'propertyName': 'Green House',
            'location': {
              'address': {'streetName': 'Market Street', 'city': 'Dar'},
            },
            'images': [
              {'id': 1, 'url': 'https://example.test/other.jpg'},
              {
                'id': 2,
                'url': 'https://example.test/cover.jpg',
                'primaryImage': true,
              },
            ],
          },
          {
            'id': 32,
            'unitNumber': 'A-2',
            'numberOfBedrooms': 3,
            'numberOfBathrooms': 2,
            'rentAmount': 550000,
            'type': 'FLAT',
            'status': 'AVAILABLE',
            'isListed': true,
            'propertyName': 'Green House',
          },
          {
            'id': 33,
            'unitNumber': 'A-3',
            'numberOfBedrooms': 1,
            'numberOfBathrooms': 1,
            'rentAmount': 350000,
            'type': 'FLAT',
            'status': 'OCCUPIED',
            'isListed': true,
            'propertyName': 'Green House',
          },
        ]);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(home: AgentDetailsPage(agentId: 27, api: api)),
    );

    // Loading state should initially be shown
    expect(find.byType(CircularProgressIndicator), findsWidgets);

    // Wait for page to load
    await tester.pumpAndSettle();

    // Verify agent profile is displayed
    expect(find.text('Agent profile'), findsOneWidget);
    expect(find.text('Demo Agent'), findsOneWidget);
    expect(find.text('Package: Individual'), findsOneWidget);
    expect(find.text('Viewing fee: TZS 1,500'), findsOneWidget);
    expect(find.text('+255700000000'), findsOneWidget);
    expect(find.byIcon(Icons.phone_outlined), findsNothing);
    expect(find.byIcon(Icons.call), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byIcon(Icons.call),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNotNull,
    );
    expect(find.text('agent@example.test'), findsOneWidget);

    // Verify available units are displayed
    expect(find.text('Available listings'), findsOneWidget);
    expect(find.text('2 listings'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Green House | Unit A-1'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byType(ListingCard), findsWidgets);
    expect(find.text('Green House | Unit A-1'), findsOneWidget);
    final firstCard = tester.widget<ListingCard>(
      find.byType(ListingCard).first,
    );
    expect(firstCard.listing.coverImage?.url, 'https://example.test/cover.jpg');
    expect(find.text('Market Street, Dar'), findsOneWidget);
    expect(find.text('2 bed'), findsOneWidget);
    expect(find.text('1 bath'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Green House | Unit A-2'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byType(ListingCard), findsWidgets);
    expect(find.text('Green House | Unit A-2'), findsOneWidget);
    expect(find.text('Green House | Unit A-3'), findsNothing);
  });

  testWidgets('agent details page shows error when profile load fails', (
    tester,
  ) async {
    final api = TanteApi(
      client: MockClient((request) async {
        if (request.url.path == '/property-manager/v1/units/agent/999') {
          return success([]);
        }
        return http.Response(
          jsonEncode({
            'success': false,
            'data': null,
            'message': 'Agent not found',
          }),
          404,
        );
      }),
    );

    await tester.pumpWidget(
      MaterialApp(home: AgentDetailsPage(agentId: 999, api: api)),
    );

    // Loading state should initially be shown
    expect(find.byType(CircularProgressIndicator), findsWidgets);

    // Wait for page to handle error
    await tester.pumpAndSettle();

    // Verify error message is displayed
    expect(find.text('Agent not found'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('agent details page can retry loading profile', (tester) async {
    var callCount = 0;
    final api = TanteApi(
      client: MockClient((request) async {
        callCount++;
        if (callCount == 1) {
          // First call fails
          return http.Response(
            jsonEncode({
              'success': false,
              'data': null,
              'message': 'Network error',
            }),
            500,
          );
        }
        // Subsequent calls succeed
        if (request.url.path == '/rent-manager/v1/agents/27') {
          return success({
            'id': 27,
            'name': 'Demo Agent',
            'type': 'AGENT',
            'email': 'agent@example.test',
            'phoneNumber': '+255700000000',
            'subscriptionPackage': 'INDIVIDUAL',
            'viewingServiceFee': 1500,
            'virtualAccountId': null,
          });
        }
        return success([]);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(home: AgentDetailsPage(agentId: 27, api: api)),
    );

    // Wait for initial error
    await tester.pumpAndSettle();
    expect(find.text('Network error'), findsOneWidget);

    // Tap retry button
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    // Verify agent profile is now displayed
    expect(find.text('Demo Agent'), findsOneWidget);
  });

  testWidgets('agent details page rejects owner responses', (tester) async {
    final api = TanteApi(
      client: MockClient((request) async {
        if (request.url.path == '/rent-manager/v1/agents/42') {
          return success({
            'id': 42,
            'name': 'Property Owner',
            'type': 'OWNER',
            'email': 'owner@example.test',
            'phoneNumber': '+255700111111',
            'subscriptionPackage': 'STANDARD',
            'viewingServiceFee': 2000,
            'virtualAccountId': null,
          });
        }
        return success([]);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(home: AgentDetailsPage(agentId: 42, api: api)),
    );

    await tester.pumpAndSettle();

    expect(find.text('Property Owner'), findsNothing);
    expect(
      find.text('The rent service returned invalid agent details.'),
      findsOneWidget,
    );
  });

  testWidgets('agent details page can tap units to view details', (
    tester,
  ) async {
    final paths = <String>[];
    final api = TanteApi(
      client: MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path == '/rent-manager/v1/agents/27') {
          return success({
            'id': 27,
            'name': 'Demo Agent',
            'type': 'AGENT',
            'email': 'agent@example.test',
            'phoneNumber': '+255700000000',
            'subscriptionPackage': 'INDIVIDUAL',
            'viewingServiceFee': 1500,
            'virtualAccountId': null,
          });
        }
        if (request.url.path == '/property-manager/v1/units/31') {
          return http.Response('Not found', 404);
        }
        return success([
          {
            'id': 31,
            'unitNumber': 'A-1',
            'numberOfBedrooms': 2,
            'numberOfBathrooms': 1,
            'rentAmount': 450000,
            'type': 'FLAT',
            'status': 'AVAILABLE',
            'isListed': true,
            'propertyName': 'Green House',
          },
        ]);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(home: AgentDetailsPage(agentId: 27, api: api)),
    );

    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Details'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();

    expect(paths, contains('/property-manager/v1/units/31'));
  });

  testWidgets('agent details page shows no units when list is empty', (
    tester,
  ) async {
    final api = TanteApi(
      client: MockClient((request) async {
        if (request.url.path == '/rent-manager/v1/agents/27') {
          return success({
            'id': 27,
            'name': 'Demo Agent',
            'type': 'AGENT',
            'email': 'agent@example.test',
            'phoneNumber': '+255700000000',
            'subscriptionPackage': 'INDIVIDUAL',
            'viewingServiceFee': 1500,
            'virtualAccountId': null,
          });
        }
        return success([]);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(home: AgentDetailsPage(agentId: 27, api: api)),
    );

    await tester.pumpAndSettle();

    // Verify agent profile is displayed
    expect(find.text('Demo Agent'), findsOneWidget);

    // Verify empty units message is shown
    expect(find.text('No available listings at the moment.'), findsOneWidget);
  });

  testWidgets('agent details page can refresh both profile and units', (
    tester,
  ) async {
    var profileCalls = 0;
    var unitsCalls = 0;

    final api = TanteApi(
      client: MockClient((request) async {
        if (request.url.path == '/rent-manager/v1/agents/27') {
          profileCalls++;
          return success({
            'id': 27,
            'name': 'Demo Agent',
            'type': 'AGENT',
            'email': 'agent@example.test',
            'phoneNumber': '+255700000000',
            'subscriptionPackage': 'INDIVIDUAL',
            'viewingServiceFee': 1500 * profileCalls,
            'virtualAccountId': null,
          });
        }
        // Units endpoint
        unitsCalls++;
        return success([]);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(home: AgentDetailsPage(agentId: 27, api: api)),
    );

    await tester.pumpAndSettle();

    // Verify initial load
    expect(find.text('Viewing fee: TZS 1,500'), findsOneWidget);
    expect(profileCalls, 1);
    expect(unitsCalls, 1);

    // Tap refresh button
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();

    // Verify refresh happened
    expect(find.text('Viewing fee: TZS 3,000'), findsOneWidget);
    expect(profileCalls, 2);
    expect(unitsCalls, 2);
  });
}
