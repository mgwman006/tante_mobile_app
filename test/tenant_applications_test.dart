import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tante/features/tenant/tenant_applications_page.dart';

void main() {
  testWidgets('application payment state, fees, and deadline are visible', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TenantApplicationsPage(
            error: null,
            onRetry: () {},
            applications: [
              {
                'id': 8,
                'reference': 'APP-8',
                'unitId': 31,
                'status': 'AWAITING_PAYMENT',
                'monthlyRent': 450000,
                'commissionFee': 15000,
                'paymentExpiresAt': '2030-03-01T10:00:00',
                'paymentUrl': 'https://pay.example.test/checkout',
              },
            ],
          ),
        ),
      ),
    );

    expect(find.text('Reference: APP-8'), findsOneWidget);
    expect(find.text('AWAITING PAYMENT'), findsOneWidget);
    expect(find.textContaining('TZS 450000'), findsOneWidget);
    expect(find.textContaining('TZS 15000'), findsOneWidget);
    expect(find.textContaining('Payment deadline'), findsOneWidget);
    expect(find.text('Pay application fee'), findsOneWidget);
  });
}
