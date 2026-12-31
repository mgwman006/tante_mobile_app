import 'package:flutter/material.dart';

import '../../services/tante_api.dart';

class TenantVirtualAccountPage extends StatefulWidget {
  const TenantVirtualAccountPage({
    super.key,
    required this.api,
    required this.tenantId,
    required this.token,
  });

  final TanteApi api;
  final int tenantId;
  final String token;

  @override
  State<TenantVirtualAccountPage> createState() =>
      _TenantVirtualAccountPageState();
}

class _TenantVirtualAccountPageState extends State<TenantVirtualAccountPage> {
  Map<String, dynamic>? _account;
  String? _error;
  bool _loading = true;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final account = await widget.api.getTenantVirtualAccount(
        widget.tenantId,
        widget.token,
      );
      if (mounted) setState(() => _account = account);
    } on TanteApiException catch (error) {
      if (!mounted) return;
      if (error.statusCode == 404) {
        setState(() => _account = null);
      } else {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _create() async {
    if (_creating) return;
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      final account = await widget.api.createTenantVirtualAccount(
        widget.tenantId,
        widget.token,
      );
      if (mounted) setState(() => _account = account);
    } on TanteApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Tante Ewallet')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Your Ewallet',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: const Color(0xFF102F4C),
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        const Text('View your Tante virtual account balance and status.'),
        const SizedBox(height: 20),
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else if (_error != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text(_error!, textAlign: TextAlign.center),
                  TextButton(onPressed: _load, child: const Text('Try again')),
                ],
              ),
            ),
          )
        else if (_account == null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Set up your Tante Ewallet to view and manage its balance.',
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _creating ? null : _create,
                    icon: const Icon(Icons.account_balance_wallet_outlined),
                    label: Text(_creating ? 'Creating…' : 'Create Ewallet'),
                  ),
                ],
              ),
            ),
          )
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(child: Text('Available balance')),
                      Chip(
                        label: Text(
                          _account!['active'] == true ? 'Active' : 'Inactive',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${_account!['currency']} ${_money(_account!['balance'])}',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('Account type: ${_account!['accountType']}'),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Refresh balance'),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  String _money(Object? value) {
    final amount = num.tryParse(value?.toString() ?? '');
    if (amount == null) return '—';
    return amount
        .toStringAsFixed(2)
        .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (match) => ',');
  }
}
