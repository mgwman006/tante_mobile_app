import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class TenantApplicationsPage extends StatelessWidget {
  const TenantApplicationsPage({
    super.key,
    required this.applications,
    required this.error,
    required this.onRetry,
  });

  final List<Map<String, dynamic>> applications;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: onRetry, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }
    if (applications.isEmpty) {
      return const Center(child: Text('You have no lease applications.'));
    }
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'My applications',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        ...applications.map((application) {
          final status = application['status']?.toString() ?? 'UNKNOWN';
          final paymentUrl = Uri.tryParse(
            application['paymentUrl']?.toString() ?? '',
          );
          final payable =
              status.toUpperCase() == 'AWAITING_PAYMENT' &&
              paymentUrl != null &&
              const ['http', 'https'].contains(paymentUrl.scheme) &&
              paymentUrl.host.isNotEmpty;
          Future<void> openPayment() async {
            final opened = await launchUrl(
              paymentUrl!,
              mode: LaunchMode.externalApplication,
            );
            if (!opened && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Unable to open the payment link.'),
                ),
              );
            }
          }

          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.assignment_outlined),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Lease application · Unit ${application['unitId'] ?? '—'}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text(status.replaceAll('_', ' ')),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text('Reference: ${application['reference'] ?? '—'}'),
                  Text('Monthly rent: ${_money(application['monthlyRent'])}'),
                  Text('Service fee: ${_money(application['commissionFee'])}'),
                  if (application['paymentExpiresAt'] != null)
                    Text(
                      'Payment deadline: ${_date(application['paymentExpiresAt'])}',
                    ),
                  if (payable)
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: FilledButton.icon(
                          onPressed: openPayment,
                          icon: const Icon(Icons.payment),
                          label: const Text('Pay application fee'),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  String _money(Object? value) {
    final amount = num.tryParse(value?.toString() ?? '');
    return amount == null ? '—' : 'TZS ${amount.round()}';
  }

  String _date(Object? value) {
    final raw = value?.toString() ?? '';
    final date = DateTime.tryParse(raw);
    return date == null ? raw : date.toLocal().toString().substring(0, 16);
  }
}
