import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tante/services/session_scope.dart';
import 'package:tante/services/tante_api.dart';

void main() {
  testWidgets('service picker exposes the four apps and preserves Agent role', (
    tester,
  ) async {
    final controller = SessionController();
    const session = AuthSession(
      phoneNumber: '+255700000000',
      token: 'token',
      userId: 7,
      role: 'Tenant',
    );
    await tester.pumpWidget(
      SessionScope(
        controller: controller,
        child: MaterialApp(
          home: ServicePickerPage(session: session),
          onGenerateRoute: (settings) => MaterialPageRoute<void>(
            settings: settings,
            builder: (context) => Text(
              (settings.arguments as AuthSession).role,
              textDirection: TextDirection.ltr,
            ),
          ),
        ),
      ),
    );

    expect(find.text('ListingApp'), findsOneWidget);
    expect(find.text('AgentApp'), findsOneWidget);
    expect(find.text('OwnerApp'), findsOneWidget);
    expect(find.text('TenantApp'), findsOneWidget);
    await tester.tap(find.text('AgentApp'));
    await tester.pumpAndSettle();

    expect(find.text('Agent'), findsOneWidget);
    expect(controller.session?.role, 'Agent');
  });
}
