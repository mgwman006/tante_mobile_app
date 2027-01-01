import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tante/services/tante_api.dart';

http.Response success(Object? data) =>
    http.Response(jsonEncode({'success': true, 'data': data}), 200);

void main() {
  const session = AuthSession(
    phoneNumber: '+255700000000',
    token: 'test-token',
    userId: 12,
    role: 'Agent',
    memberships: [
      {'organizationId': 5, 'organizationName': 'Demo organization'},
    ],
  );

  test('loads Agent profiles through the dedicated endpoint', () async {
    final paths = <String>[];
    final api = TanteApi(
      client: MockClient((request) async {
        paths.add(request.url.path);
        expect(request.headers['Authorization'], 'Bearer test-token');
        return success([
          {
            'id': request.url.path.endsWith('/5') ? 27 : 26,
            'name':
                'Agent ${request.url.path.endsWith('/5') ? 'Org' : 'Personal'}',
            'type': 'AGENT',
            'userAccountId': 12,
            'organizationId': request.url.path.endsWith('/5') ? 5 : null,
            'viewingServiceFee': 1000,
          },
          {'id': 100, 'type': 'OWNER', 'userAccountId': 12},
        ]);
      }),
    );

    final profiles = await api.getAgentProfiles(session);

    expect(paths, [
      '/rent-manager/v1/agents/12/0',
      '/rent-manager/v1/agents/12/5',
    ]);
    expect(profiles.map((profile) => profile['id']), [26, 27]);
  });

  test('creates an application with the backend DTO contract', () async {
    late http.Request captured;
    final api = TanteApi(
      client: MockClient((request) async {
        captured = request;
        return success({
          'id': 8,
          'unitId': 31,
          'rentalProfileId': 27,
          'status': 'DRAFT',
        });
      }),
    );

    final application = await api.createLeaseApplication(
      rentalProfileId: 27,
      unitId: 31,
      requesterUserAccountId: 12,
      requesterPhoneNumber: '+255700000000',
      firstName: ' Ada ',
      lastName: ' Tenant ',
      idNumber: ' 123 ',
      notes: ' Interested ',
      token: 'test-token',
    );

    expect(captured.method, 'POST');
    expect(captured.url.path, '/rent-manager/v1/lease-applications');
    expect(captured.headers['Authorization'], 'Bearer test-token');
    expect(jsonDecode(captured.body), {
      'rentalProfileId': 27,
      'unitId': 31,
      'requesterUserAccountId': 12,
      'requesterPhoneNumber': '+255700000000',
      'firstName': 'Ada',
      'lastName': 'Tenant',
      'idNumber': '123',
      'notes': 'Interested',
    });
    expect(application['id'], 8);
  });

  test('creates Agent profiles with the dedicated Agent DTO fields', () async {
    late http.Request captured;
    final api = TanteApi(
      client: MockClient((request) async {
        captured = request;
        return success({
          'id': 27,
          'name': 'Demo Agent',
          'type': 'AGENT',
          'userAccountId': 12,
        });
      }),
    );

    await api.createAgentProfile(
      session: session,
      name: ' Demo Agent ',
      subscriptionPackage: 'INDIVIDUAL',
      viewingServiceFee: 2500,
    );

    expect(captured.method, 'POST');
    expect(captured.url.path, '/rent-manager/v1/agents');
    expect(jsonDecode(captured.body), {
      'phoneNumber': '+255700000000',
      'userAccountId': 12,
      'viewingServiceFee': 2500,
      'name': 'Demo Agent',
      'subscriptionPackage': 'INDIVIDUAL',
    });
  });

  test(
    'updates Agent application status using the backend action routes',
    () async {
      late http.Request captured;
      final api = TanteApi(
        client: MockClient((request) async {
          captured = request;
          return success({'id': 8, 'unitId': 31, 'status': 'AWAITING_PAYMENT'});
        }),
      );

      await api.updateLeaseApplication(
        applicationId: 8,
        action: 'approve',
        token: session.token,
      );

      expect(captured.method, 'PATCH');
      expect(
        captured.url.path,
        '/rent-manager/v1/lease-applications/8/approve',
      );
      expect(jsonDecode(captured.body), isEmpty);
    },
  );

  test(
    'rejects malformed agent applications rather than returning empty data',
    () {
      final api = TanteApi(
        client: MockClient((_) async => success({'not': 'a list'})),
      );
      expect(
        api.getLeaseApplicationsByRentalProfile(4, 'test-token'),
        throwsA(isA<TanteApiException>()),
      );
    },
  );

  test(
    'updates an agent package with the backend subscriptionPackage field',
    () async {
      late http.Request captured;
      final api = TanteApi(
        client: MockClient((request) async {
          captured = request;
          return success({
            'id': 27,
            'name': 'Demo Agent',
            'type': 'BUSINESS',
            'profileSubtype': 'AGENT',
            'viewingServiceFee': 1200,
            'virtualAccountId': null,
          });
        }),
      );

      await api.updateAgentProfilePackage(
        agentId: 27,
        subscriptionPackage: 'BUSINESS',
        organizationId: 5,
        token: session.token,
      );

      expect(captured.method, 'PATCH');
      expect(captured.url.path, '/rent-manager/v1/rentalprofiles/27/type');
      expect(jsonDecode(captured.body), {
        'subscriptionPackage': 'BUSINESS',
        'organizationId': 5,
      });
    },
  );

  test(
    'owner profiles use dedicated owner endpoints, never rentalprofiles',
    () async {
      final paths = <String>[];
      final api = TanteApi(
        client: MockClient((request) async {
          paths.add(request.url.path);
          return success([
            {
              'id': 42,
              'name': 'Owner One',
              'type': 'OWNER',
              'userAccountId': 12,
              'organizationId': null,
            },
          ]);
        }),
      );

      final profiles = await api.getOwnerProfiles(session);

      expect(profiles.map((profile) => profile['id']), [42]);
      expect(paths, [
        '/rent-manager/v1/owners/12/0',
        '/rent-manager/v1/owners/12/5',
      ]);
      expect(paths.any((path) => path.contains('/rentalprofiles/')), isFalse);
    },
  );

  test('tenant lookup uses userAccountId and validates the response', () async {
    late http.Request captured;
    final api = TanteApi(
      client: MockClient((request) async {
        captured = request;
        return success({
          'id': 91,
          'userId': 12,
          'firstName': 'Ada',
          'lastName': 'Tenant',
          'email': null,
          'phoneNumber': '+255700000000',
        });
      }),
    );

    final tenant = await api.getTenantDetails(12, session.token);

    expect(captured.url.path, '/rent-manager/v1/tenants');
    expect(captured.url.queryParameters, {'userAccountId': '12'});
    expect(tenant?['id'], 91);
  });

  test('creates tenant profile with the backend create DTO', () async {
    late http.Request captured;
    final api = TanteApi(
      client: MockClient((request) async {
        captured = request;
        return success({
          'id': 91,
          'userId': 12,
          'firstName': 'Ada',
          'lastName': 'Tenant',
          'email': 'ada@example.test',
          'phoneNumber': '+255700000000',
        });
      }),
    );

    await api.createTenantProfile(
      userId: 12,
      firstName: ' Ada ',
      lastName: ' Tenant ',
      phoneNumber: '+255700000000',
      email: ' ada@example.test ',
      token: session.token,
    );

    expect(captured.method, 'POST');
    expect(captured.url.path, '/rent-manager/v1/tenants');
    expect(jsonDecode(captured.body), {
      'userAccountId': 12,
      'firstName': 'Ada',
      'lastName': 'Tenant',
      'phoneNumber': '+255700000000',
      'email': 'ada@example.test',
    });
  });

  test(
    'tenant profile update sends only changed values and supports clearing email',
    () async {
      late http.Request captured;
      final api = TanteApi(
        client: MockClient((request) async {
          captured = request;
          return success({
            'id': 91,
            'userId': 12,
            'firstName': 'Ada',
            'lastName': 'Tenant',
            'email': null,
            'phoneNumber': '+255700000000',
          });
        }),
      );

      await api.updateTenantProfile(
        tenantId: 91,
        userId: 12,
        email: '',
        token: session.token,
      );

      expect(captured.method, 'PATCH');
      expect(captured.url.path, '/rent-manager/v1/tenants/91');
      expect(jsonDecode(captured.body), {'email': null});
    },
  );

  test(
    'loads viewing details by reference with a validated booking response',
    () async {
      late http.Request captured;
      final api = TanteApi(
        client: MockClient((request) async {
          captured = request;
          return success({
            'id': 4,
            'reference': 'VIEW-4',
            'rentalProfileId': 27,
            'unitId': 31,
            'startTime': '2026-06-01T10:00:00',
            'endTime': '2026-06-01T10:30:00',
            'requesterUserId': 12,
            'status': 'PENDING',
            'serviceFee': 1500,
            'paymentStatus': 'AWAITING_PAYMENT',
            'holdExpiresAt': '2026-06-01T10:10:00',
            'paymentUrl': 'https://pay.example.test/checkout',
            'outcome': null,
          });
        }),
      );

      final booking = await api.getViewingBookingByReference(
        'VIEW-4',
        session.token,
      );

      expect(
        captured.url.path,
        '/rent-manager/v1/viewings/bookings/by-reference/VIEW-4',
      );
      expect(booking['paymentStatus'], 'AWAITING_PAYMENT');
    },
  );

  test(
    'gets and creates tenant virtual accounts through configured Tante Pay',
    () async {
      final paths = <String>[];
      final api = TanteApi(
        payApiBaseUrl: 'https://pay.example.test',
        client: MockClient((request) async {
          paths.add('${request.method} ${request.url.path}');
          return success({
            'id': 12,
            'tenantId': 91,
            'balance': 0,
            'currency': 'TZS',
            'active': true,
            'accountType': 'TENANT',
          });
        }),
      );

      await api.getTenantVirtualAccount(91, session.token);
      await api.createTenantVirtualAccount(91, session.token);

      expect(paths, [
        'GET /v1/virtual-accounts/tenant/91',
        'POST /v1/virtual-accounts/tenant/91',
      ]);
    },
  );

  test(
    'agent invitation acceptance uses the backend landlordId contract',
    () async {
      late http.Request captured;
      final api = TanteApi(
        client: MockClient((request) async {
          captured = request;
          return success(null);
        }),
      );

      await api.acceptAgentLeaseInvitation(
        invitationToken: 'invite-123',
        agentProfileId: 27,
        token: session.token,
      );

      expect(captured.method, 'POST');
      expect(
        captured.url.path,
        '/rent-manager/v1/lease-invitations/invite-123/landlord/accept',
      );
      expect(captured.url.queryParameters, {'landlordId': '27'});
    },
  );

  test(
    'listing agent profile lookup is public and linked units use the agent route',
    () async {
      final requests = <http.Request>[];
      final api = TanteApi(
        client: MockClient((request) async {
          requests.add(request);
          if (request.url.path == '/rent-manager/v1/agents/27') {
            return success({
              'id': 27,
              'name': 'Demo Agent',
              'type': 'AGENT',
              'subscriptionPackage': 'INDIVIDUAL',
              'viewingServiceFee': 1500,
              'virtualAccountId': null,
            });
          }
          return success([
            {
              'id': 31,
              'unitNumber': 'A-1',
              'numberOfBedrooms': 2,
              'numberOfBathrooms': 1,
              'rentAmount': 450000,
              'type': 'APARTMENT',
              'status': 'AVAILABLE',
              'isListed': true,
              'propertyName': 'Green House',
            },
          ]);
        }),
      );

      final profile = await api.getAgentProfileDetails(27);
      final units = await api.getUnitsByAgentId(27);

      expect(profile['name'], 'Demo Agent');
      expect(units.single['propertyName'], 'Green House');
      expect(requests[0].headers['Authorization'], isNull);
      expect(requests[0].url.path, '/rent-manager/v1/agents/27');
      expect(requests[1].url.path, '/property-manager/v1/units/agent/27');
      expect(requests[1].headers['Authorization'], isNull);
    },
  );

  test(
    'listing agent lookup sends an optional token and rejects owner details',
    () async {
      final requests = <http.Request>[];
      final api = TanteApi(
        client: MockClient((request) async {
          requests.add(request);
          return success({'id': 42, 'name': 'Property Owner', 'type': 'OWNER'});
        }),
      );

      await expectLater(
        api.getAgentProfileDetails(42, session.token),
        throwsA(isA<TanteApiException>()),
      );
      expect(requests.single.url.path, '/rent-manager/v1/agents/42');
      expect(
        requests.single.headers['Authorization'],
        'Bearer ${session.token}',
      );
    },
  );

  test('owner details use the owner endpoint and backend DTO', () async {
    late http.Request captured;
    final api = TanteApi(
      client: MockClient((request) async {
        captured = request;
        return success({
          'id': 42,
          'name': 'Property Owner',
          'type': 'OWNER',
          'subscriptionPackage': 'INDIVIDUAL',
          'viewingServiceFee': 1500,
          'virtualAccountId': null,
        });
      }),
    );

    final owner = await api.getOwnerProfileDetails(42, session.token);
    expect(captured.url.path, '/rent-manager/v1/owners/42');
    expect(captured.headers['Authorization'], 'Bearer ${session.token}');
    expect(owner['subscriptionPackage'], 'INDIVIDUAL');
  });

  test('a unit with owners but no agents has no effective agent IDs', () {
    final unit = RentalUnitDetails.fromJson({
      'id': 31,
      'unitNumber': 'A-1',
      'numberOfBedrooms': 2,
      'numberOfBathrooms': 1,
      'numberParkingSpots': 1,
      'rentAmount': 450000,
      'type': 'FLAT',
      'floorNumber': 1,
      'agents': [],
      'owners': [42],
      'building': {
        'number': 1,
        'property': {
          'name': 'Green House',
          'location': {'address': {}},
        },
      },
    });
    expect(unit.owners, [42]);
    expect(unit.effectiveAgentIds, isEmpty);
  });
}
