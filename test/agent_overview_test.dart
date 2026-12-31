import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tante/features/agent/agent_overview_page.dart';
import 'package:tante/services/tante_api.dart';

void main() {
  testWidgets('Agent dashboard shows role-specific work and rent summary', (
    tester,
  ) async {
    final requests = <http.Request>[];
    final api = TanteApi(
      client: MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'totalExpectedAmount': 1000000,
              'totalAmountPaid': 650000,
              'totalOutstandingAmount': 350000,
              'progressPercentage': 65,
            },
          }),
          200,
        );
      }),
    );
    var openedApplications = false;
    const session = AuthSession(
      phoneNumber: '+255700000000',
      token: 'agent-token',
      userId: 7,
      role: 'Agent',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AgentOverviewPage(
            api: api,
            session: session,
            agentProfileId: 41,
            profileName: 'Demo Agent',
            properties: const [
              {'id': 1},
            ],
            units: const [
              {'id': 2, 'status': 'AVAILABLE'},
              {'id': 3, 'status': 'OCCUPIED'},
            ],
            leases: const [
              {'id': 4, 'status': 'ACTIVE'},
            ],
            viewings: const [
              {'id': 5, 'status': 'DRAFT'},
              {
                'id': 6,
                'unitId': 2,
                'status': 'CONFIRMED',
                'startTime': '2099-01-01T10:00:00',
              },
            ],
            applications: const [
              {'id': 7, 'status': 'DRAFT'},
              {'id': 8, 'status': 'PAID'},
            ],
            onProperties: () {},
            onUnits: () {},
            onLeases: () {},
            onViewings: () {},
            onApplications: () => openedApplications = true,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Overview for Demo Agent'), findsOneWidget);
    expect(find.text('65% collected'), findsOneWidget);
    expect(find.text('TZS 650000'), findsOneWidget);
    expect(find.text('1 available'), findsOneWidget);
    expect(find.text('1 to review · 1 to finalize'), findsOneWidget);
    expect(requests.single.url.path, contains('/leases/rental-profile/41/'));

    await tester.scrollUntilVisible(
      find.text('Upcoming confirmed viewings'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Upcoming confirmed viewings'), findsOneWidget);
    await tester.ensureVisible(find.text('Lease applications'));
    await tester.tap(find.text('Lease applications'));
    expect(openedApplications, isTrue);
  });
}
