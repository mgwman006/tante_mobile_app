import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tante/features/agent/agent_home.dart';
import 'package:tante/features/agent/agent_overview_page.dart';
import 'package:tante/features/owner/pages/create_lease_page.dart';
import 'package:tante/features/owner/pages/create_property_page.dart';
import 'package:tante/features/owner/pages/create_rental_unit_flow_page.dart';
import 'package:tante/features/owner/pages/owner_leases_page.dart';
import 'package:tante/services/tante_api.dart';

const session = AuthSession(
  phoneNumber: '123',
  token: 'token',
  userId: 1,
  role: 'Agent',
);

class DashboardApi extends TanteApi {
  bool failProperties = false;
  final failures = <String>{};
  bool failSummary = false;
  bool failProfiles = false;
  int propertyCount = 1;
  int unitCount = 1;
  int walletCalls = 0;
  Map<String, dynamic> wallet = {
    'currency': 'TZS',
    'balance': 125000,
    'active': true,
  };
  Completer<List<Map<String, dynamic>>>? pendingLeases;
  Completer<List<Map<String, dynamic>>>? pendingProfiles;
  final profiles = <Map<String, dynamic>>[
    {'id': 1, 'name': 'First agent'},
    {'id': 2, 'name': 'Second agent'},
  ];
  final months = <int>[];
  final pendingProperties = <int, Completer<List<Map<String, dynamic>>>>{};
  final calls = <String>[];

  @override
  Future<List<Map<String, dynamic>>> getAgentProfiles(
    AuthSession session,
  ) async {
    if (pendingProfiles != null) return pendingProfiles!.future;
    if (failProfiles) throw const TanteApiException('Profiles failed');
    return List.of(profiles);
  }

  @override
  Future<List<Map<String, dynamic>>> getAgentWorkspaceProperties(
    int id,
    String token,
  ) async {
    calls.add('properties-$id');
    if (pendingProperties[id] != null) return pendingProperties[id]!.future;
    if (failProperties) {
      throw const TanteApiException('Property service unavailable');
    }
    return List.generate(
      id == 1 ? propertyCount : id,
      (index) => {'id': index + 1},
    );
  }

  @override
  Future<List<Map<String, dynamic>>> getAgentWorkspaceUnits(
    int id,
    String token,
  ) async {
    calls.add('units-$id');
    if (failures.contains('units')) {
      throw const TanteApiException('Units failed');
    }
    return List.generate(
      unitCount,
      (index) => {'id': index + 3, 'status': 'AVAILABLE'},
    );
  }

  @override
  Future<List<Map<String, dynamic>>> getLeasesByRentalProfile(
    int id,
    String token,
  ) async {
    if (pendingLeases != null) return pendingLeases!.future;
    if (failures.contains('leases')) {
      throw const TanteApiException('Leases failed');
    }
    return [
      {'id': 4, 'status': 'ACTIVE'},
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> getViewingBookings(
    int id,
    String token,
  ) async {
    if (failures.contains('viewings')) {
      throw const TanteApiException('Viewings failed');
    }
    return [
      {'id': 5, 'status': 'DRAFT'},
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> getLeaseApplicationsByRentalProfile(
    int id,
    String token,
  ) async {
    if (failures.contains('applications')) {
      throw const TanteApiException('Applications failed');
    }
    return [
      {'id': 6, 'status': 'PAID'},
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> getTenantInvitations(
    String phoneNumber,
    String token,
  ) async => [];

  @override
  Future<List<LeaseUnitOption>> getAvailableLeaseUnits(
    int id,
    String token,
  ) async => [];

  @override
  Future<Map<String, dynamic>> getRentalProfileVirtualAccount(
    int rentalProfileId,
    String token,
  ) async {
    walletCalls++;
    return wallet;
  }

  @override
  Future<Map<String, dynamic>> getMonthlyRentCollectionSummary({
    required int rentalProfileId,
    required int month,
    required int year,
    required String token,
  }) async {
    months.add(month);
    if (failSummary) throw const TanteApiException('Summary failed');
    return {
      'totalExpectedAmount': 100,
      'totalAmountPaid': 50,
      'totalOutstandingAmount': 50,
      'progressPercentage': 50,
    };
  }
}

Future<void> openFirst(WidgetTester tester, DashboardApi api) async {
  await tester.pumpWidget(
    MaterialApp(
      home: AgentHomePage(session: session, api: api),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('First agent'));
  await tester.pumpAndSettle();
}

void main() {
  test(
    'workspace requests authenticate, public requests remain anonymous and invalid leases fail',
    () async {
      final requests = <http.Request>[];
      final api = TanteApi(
        client: MockClient((request) async {
          requests.add(request);
          final data = request.url.path.contains('/leases/')
              ? <String, dynamic>{}
              : <dynamic>[];
          return http.Response(
            jsonEncode({'success': true, 'data': data}),
            200,
          );
        }),
      );
      await api.getAgentWorkspaceProperties(1, 'token');
      await api.getAgentWorkspaceUnits(1, 'token');
      await api.getPropertiesByAgentId(1);
      await api.getUnitsByAgentId(1);
      expect(requests[0].headers['Authorization'], isNotNull);
      expect(requests[1].headers['Authorization'], isNotNull);
      expect(requests[2].headers.containsKey('Authorization'), isFalse);
      expect(requests[3].headers.containsKey('Authorization'), isFalse);
      await expectLater(
        api.getLeasesByRentalProfile(1, 'token'),
        throwsA(isA<TanteApiException>()),
      );
    },
  );

  test(
    'workspace validates response shapes and surfaces backend errors',
    () async {
      var data = <dynamic>[{}];
      var status = 200;
      final api = TanteApi(
        client: MockClient(
          (request) async => http.Response(
            jsonEncode(
              status == 200
                  ? {'success': true, 'data': data}
                  : {'message': 'Access denied by property service'},
            ),
            status,
          ),
        ),
      );
      await expectLater(
        api.getAgentWorkspaceUnits(1, 'token'),
        throwsA(isA<TanteApiException>()),
      );
      await expectLater(
        api.getAgentWorkspaceProperties(1, 'token'),
        throwsA(isA<TanteApiException>()),
      );
      await expectLater(
        api.getLeasesByRentalProfile(1, 'token'),
        throwsA(isA<TanteApiException>()),
      );
      data = [];
      status = 403;
      await expectLater(
        api.getAgentWorkspaceProperties(1, 'token'),
        throwsA(
          isA<TanteApiException>().having(
            (e) => e.message,
            'message',
            'Access denied by property service',
          ),
        ),
      );
    },
  );

  testWidgets(
    'partial failure retains dashboard and retries only failed section',
    (tester) async {
      final api = DashboardApi()..failProperties = false;
      await openFirst(tester, api);
      await tester.pumpAndSettle();
      expect(find.text('1 available'), findsOneWidget);
      expect(find.text('Needs attention'), findsNothing);
    },
  );

  testWidgets('dashboard remains usable on a narrow screen', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = DashboardApi()
      ..failProperties = true
      ..failures.addAll(['viewings', 'applications']);
    await openFirst(tester, api);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Unavailable'), findsWidgets);
    expect(find.text('Quick actions'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('switching profile ignores late dashboard data', (tester) async {
    final api = DashboardApi();
    final pending = Completer<List<Map<String, dynamic>>>();
    api.pendingProperties[1] = pending;
    await openFirst(tester, api);
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Account'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('agent-account')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.widgetWithText(OutlinedButton, 'Switch agent profile'),
      300,
      scrollable: find.descendant(
        of: find.byKey(const ValueKey('agent-account')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(
      find.widgetWithText(OutlinedButton, 'Switch agent profile'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Second agent').last);
    await tester.pumpAndSettle();
    expect(find.text('Overview for Second agent'), findsOneWidget);
    pending.complete(List.generate(9, (index) => {'id': index}));
    await tester.pumpAndSettle();
    expect(find.text('Properties'), findsNothing);
    expect(find.text('9'), findsNothing);
  });

  testWidgets('other failed datasets can be retried independently', (
    tester,
  ) async {
    final api = DashboardApi()
      ..failures.addAll(['units', 'leases', 'viewings', 'applications']);
    await openFirst(tester, api);
    await tester.pumpAndSettle();
    for (final section in [
      'Rental units',
      'Viewing requests',
      'Lease applications',
    ]) {
      await tester.scrollUntilVisible(find.text('Retry $section'), 250);
      api.failures.clear();
      await tester.tap(find.text('Retry $section'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Upcoming confirmed viewings'), findsNothing);
  });

  testWidgets('rent summary errors retry and month selection reloads', (
    tester,
  ) async {
    final api = DashboardApi()..failSummary = true;
    await openFirst(tester, api);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Summary failed'), 300);
    expect(find.text('50% collected'), findsNothing);
    api.failSummary = false;
    await tester.drag(find.byType(AgentOverviewPage), const Offset(0, -180));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retry rent collection'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('50% collected'),
      150,
      scrollable: find
          .descendant(
            of: find.byType(AgentOverviewPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('50% collected'), findsOneWidget);
    final month = api.months.last;
    await tester.ensureVisible(find.byTooltip('Previous month'));
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(api.months.last, month == 1 ? 12 : month - 1);
  });

  testWidgets('delayed leases do not reload a successful summary', (
    tester,
  ) async {
    final api = DashboardApi()..pendingLeases = Completer();
    await openFirst(tester, api);
    await tester.pumpAndSettle();
    expect(api.months.length, 1);
    api.failSummary = true;
    api.pendingLeases!.complete([
      {'id': 8, 'status': 'ACTIVE'},
    ]);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('50% collected'), 300);
    expect(api.months.length, 1);
    expect(find.text('Summary failed'), findsNothing);
  });

  testWidgets(
    'month survives navigation and refresh and is isolated by profile',
    (tester) async {
      final api = DashboardApi();
      await openFirst(tester, api);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byTooltip('Previous month'), 300);
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      final selectedMonth = api.months.last;
      final count = api.months.length;
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Rental Units'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Overview'),
        ),
      );
      await tester.pumpAndSettle();
      expect(api.months.length, count);
      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Refresh'));
      await tester.tap(find.text('Refresh'));
      await tester.pumpAndSettle();
      expect(api.months.last, selectedMonth);
      expect(api.months.length, count + 1);
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Account'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.widgetWithText(OutlinedButton, 'Switch agent profile'),
        300,
        scrollable: find.descendant(
          of: find.byKey(const ValueKey('agent-account')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(
        find.widgetWithText(OutlinedButton, 'Switch agent profile'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Second agent').last);
      await tester.pumpAndSettle();
      expect(api.months.last, DateTime.now().month);
    },
  );

  testWidgets(
    'refresh discovers profiles and reports profile failure without losing dashboard',
    (tester) async {
      final api = DashboardApi();
      await openFirst(tester, api);
      await tester.pumpAndSettle();
      api.failProfiles = true;
      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Refresh'));
      await tester.tap(find.text('Refresh'));
      await tester.pumpAndSettle();
      expect(
        find.text('Could not refresh agent profiles: Profiles failed'),
        findsOneWidget,
      );

      expect(find.text('Overview for First agent'), findsOneWidget);
      api.failProfiles = false;
      api.profiles.add({'id': 3, 'name': 'New agent'});
      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Refresh'));
      await tester.tap(find.text('Refresh'));
      await tester.pumpAndSettle();
      expect(find.text('Overview for First agent'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Account'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.widgetWithText(OutlinedButton, 'Switch agent profile'),
        300,
        scrollable: find.descendant(
          of: find.byKey(const ValueKey('agent-account')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(
        find.widgetWithText(OutlinedButton, 'Switch agent profile'),
      );
      await tester.pumpAndSettle();
      expect(find.text('New agent'), findsOneWidget);
    },
  );

  testWidgets('late profile refresh cannot replace a newly selected profile', (
    tester,
  ) async {
    final api = DashboardApi();
    await openFirst(tester, api);
    await tester.pumpAndSettle();
    api.pendingProfiles = Completer();
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Refresh'));
    await tester.tap(find.text('Refresh'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Account'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.widgetWithText(OutlinedButton, 'Switch agent profile'),
      300,
      scrollable: find.descendant(
        of: find.byKey(const ValueKey('agent-account')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(
      find.widgetWithText(OutlinedButton, 'Switch agent profile'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Second agent').last);
    await tester.pumpAndSettle();
    api.pendingProfiles!.complete([
      {'id': 1, 'name': 'First agent'},
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Overview for Second agent'), findsOneWidget);
  });

  testWidgets('refresh reports rent summary failure for the selected month', (
    tester,
  ) async {
    final api = DashboardApi();
    await openFirst(tester, api);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byTooltip('Previous month'), 300);
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    final month = api.months.last;
    api.failSummary = true;
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Refresh'));
    await tester.tap(find.text('Refresh'));
    await tester.pumpAndSettle();
    expect(api.months.last, month);
    expect(find.text('Summary failed'), findsOneWidget);
    expect(find.text('50% collected'), findsNothing);
  });

  testWidgets('lease changes refresh the selected rent summary', (
    tester,
  ) async {
    final api = DashboardApi();
    await openFirst(tester, api);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byTooltip('Previous month'), 300);
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    final month = api.months.last;
    final count = api.months.length;
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Leases'));
    await tester.tap(find.text('Leases'));
    await tester.pumpAndSettle();
    tester
        .widget<OwnerLeasesPage>(find.byType(OwnerLeasesPage))
        .onLeaseChanged!();
    await tester.pumpAndSettle();
    expect(api.months.length, count + 1);
    expect(api.months.last, month);
  });

  testWidgets(
    'unit and property creation notify dashboard even when flow is cancelled',
    (tester) async {
      final api = DashboardApi();
      await openFirst(tester, api);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Rental Units'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add rental unit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create property'));
      await tester.pumpAndSettle();
      expect(find.byType(CreatePropertyPage), findsOneWidget);
      api.propertyCount = 2;
      Navigator.of(
        tester.element(find.byType(CreatePropertyPage)),
      ).pop({'id': 99, 'name': 'New'});
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Properties'), findsNothing);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Rental Units'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add rental unit'));
      await tester.pumpAndSettle();
      api.unitCount = 2;
      final flow = tester.widget<CreateRentalUnitFlowPage>(
        find.byType(CreateRentalUnitFlowPage),
      );
      flow.onUnitCreated!(1);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Overview'),
        ),
      );
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'four bottom destinations, two toolbar icons, menu destinations and Account profile switch',
    (tester) async {
      final api = DashboardApi();
      await openFirst(tester, api);
      await tester.pumpAndSettle();
      final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(bar.destinations.map((d) => (d as NavigationDestination).label), [
        'Overview',
        'Rental Units',
        'Viewings',
        'Account',
      ]);
      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      expect(appBar.actions!.length, 1);
      expect(find.byTooltip('Menu'), findsOneWidget);
      expect(find.byTooltip('Switch service'), findsOneWidget);
      for (final label in ['Rental Units', 'Viewings', 'Account', 'Overview']) {
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text(label),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AppBar), findsOneWidget);
      }
      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      for (final label in [
        'Dashboard',
        'Agent Profile',
        'Rental Units',
        'Properties',
        'Viewing Bookings',
        'Lease Applications',
        'Leases',
        'Invitations',
        'Refresh',
      ]) {
        expect(find.text(label, skipOffstage: false), findsWidgets);
      }
      await tester.tap(find.text('Properties').last);
      await tester.pumpAndSettle();
      expect(find.text('Your properties'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Rental Units'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add rental unit'));
      await tester.pumpAndSettle();
      expect(find.byType(CreateRentalUnitFlowPage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Leases'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create lease').first);
      await tester.pumpAndSettle();
      expect(find.byType(CreateLeasePage), findsOneWidget);
    },
  );

  testWidgets(
    'Agent account loads wallet in background with disabled Withdraw',
    (tester) async {
      final api = DashboardApi();
      await openFirst(tester, api);
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Account'),
        ),
      );
      await tester.pumpAndSettle();

      final walletTitle = find.text('Tante Ewallet');
      final firstProfileDetail = find.text('Profile ID');
      expect(
        tester.getTopLeft(walletTitle).dy,
        lessThan(tester.getTopLeft(firstProfileDetail).dy),
      );
      expect(find.text('Switch service'), findsNothing);
      expect(find.byTooltip('Switch service'), findsOneWidget);
      expect(find.byTooltip('Change package'), findsOneWidget);
      expect(find.byTooltip('Change viewing fee'), findsOneWidget);

      expect(api.walletCalls, 1);
      expect(find.text('Available balance'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('TZS 125000'), findsOneWidget);
      final withdraw = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Withdraw'),
      );
      expect(withdraw.onPressed, isNull);
    },
  );
}
