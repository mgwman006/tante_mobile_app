import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tante/features/agent/agent_overview_page.dart';
import 'package:tante/services/tante_api.dart';

void main() {
  testWidgets('late rent summary from another profile is ignored', (
    tester,
  ) async {
    final first = Completer<http.Response>();
    final second = Completer<http.Response>();
    final api = TanteApi(
      client: MockClient(
        (request) =>
            request.url.path.contains('/1/') ? first.future : second.future,
      ),
    );
    const session = AuthSession(
      phoneNumber: '123',
      token: 'token',
      userId: 7,
      role: 'Agent',
    );
    Widget page(int id) => MaterialApp(
      home: Scaffold(
        body: AgentOverviewPage(
          api: api,
          session: session,
          agentProfileId: id,
          profileName: 'Agent $id',
          properties: const [],
          units: const [],
          leases: const [],
          viewings: const [],
          applications: const [],
          onUnits: () {},
          onLeases: () {},
          onViewings: () {},
          onApplications: () {},
          onRefresh: () {},
        ),
      ),
    );
    http.Response summary(int amount) => http.Response(
      jsonEncode({
        'success': true,
        'data': {
          'totalExpectedAmount': amount,
          'totalAmountPaid': amount ~/ 2,
          'totalOutstandingAmount': 0,
          'progressPercentage': 100,
        },
      }),
      200,
    );
    await tester.pumpWidget(page(1));
    await tester.pumpWidget(page(2));
    second.complete(summary(222));
    await tester.pump();
    first.complete(summary(999));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('TZS 222'), 300);
    expect(find.text('TZS 999'), findsNothing);
  });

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
    var refreshed = false;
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
            onUnits: () {},
            onLeases: () {},
            onViewings: () {},
            onApplications: () => openedApplications = true,
            onRefresh: () => refreshed = true,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Overview for Demo Agent'), findsOneWidget);
    expect(find.text('Needs attention'), findsNothing);
    expect(find.text('Upcoming confirmed viewings'), findsNothing);
    expect(find.text('Quick actions'), findsNothing);
    await tester.tap(find.byTooltip('Refresh dashboard'));
    expect(refreshed, isTrue);
    expect(find.text('1 available'), findsOneWidget);
    expect(find.text('1 to review · 1 to finalize'), findsOneWidget);
    expect(requests.single.url.path, contains('/leases/rental-profile/41/'));

    await tester.scrollUntilVisible(
      find.text('65% collected'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('TZS 650000'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Lease applications'),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Lease applications'));
    expect(openedApplications, isTrue);
  });
}
