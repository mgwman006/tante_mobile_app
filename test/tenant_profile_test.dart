import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tante/features/tenant/tenant_profile_page.dart';
import 'package:tante/services/tante_api.dart';

void main() {
  const session = AuthSession(
    phoneNumber: '+255700000000',
    token: 'test-token',
    userId: 12,
    role: 'Tenant',
    email: 'tenant@example.test',
  );

  testWidgets('tenant can create a profile with validated form fields', (
    tester,
  ) async {
    http.Request? captured;
    Map<String, dynamic>? returnedProfile;
    final api = TanteApi(
      client: MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'id': 91,
              'userId': 12,
              'firstName': 'Ada',
              'lastName': 'Lovelace',
              'email': 'ada@example.test',
              'phoneNumber': '+255700000000',
            },
          }),
          201,
        );
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                returnedProfile = await Navigator.of(context)
                    .push<Map<String, dynamic>>(
                      MaterialPageRoute(
                        builder: (_) =>
                            TenantProfilePage(api: api, session: session),
                      ),
                    );
              },
              child: const Text('Open profile form'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open profile form'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), ' Ada ');
    await tester.enterText(find.byType(TextFormField).at(1), ' Lovelace ');
    await tester.enterText(
      find.byType(TextFormField).at(2),
      ' ada@example.test ',
    );
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();

    expect(captured?.method, 'POST');
    expect(captured?.url.path, '/rent-manager/v1/tenants');
    expect(jsonDecode(captured!.body), {
      'userAccountId': 12,
      'firstName': 'Ada',
      'lastName': 'Lovelace',
      'phoneNumber': '+255700000000',
      'email': 'ada@example.test',
    });
    expect(returnedProfile?['id'], 91);
  });

  testWidgets('tenant profile rejects invalid email before submitting', (
    tester,
  ) async {
    var requestCount = 0;
    final api = TanteApi(
      client: MockClient((request) async {
        requestCount++;
        return http.Response('', 500);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: TenantProfilePage(api: api, session: session),
      ),
    );

    await tester.enterText(find.byType(TextFormField).at(0), 'Ada');
    await tester.enterText(find.byType(TextFormField).at(1), 'Lovelace');
    await tester.enterText(find.byType(TextFormField).at(2), 'not-an-email');
    await tester.ensureVisible(find.byType(FilledButton).last);
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();

    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(requestCount, 0);
  });
}
