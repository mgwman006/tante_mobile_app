import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/tante_api.dart';

class TenantViewingDetailsPage extends StatefulWidget {
  const TenantViewingDetailsPage({
    super.key,
    required this.reference,
    required this.api,
    required this.session,
  });

  final String reference;
  final TanteApi api;
  final AuthSession session;

  @override
  State<TenantViewingDetailsPage> createState() =>
      _TenantViewingDetailsPageState();
}

class _TenantViewingDetailsPageState extends State<TenantViewingDetailsPage> {
  Map<String, dynamic>? _booking;
  RentalUnitDetails? _unit;
  Map<String, dynamic>? _agent;
  String? _error;
  String? _unitError;
  String? _agentError;
  bool _loading = true;
  bool _openingPayment = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _unitError = null;
      _agentError = null;
    });
    try {
      final booking = await widget.api.getViewingBookingByReference(
        widget.reference,
        widget.session.token,
      );
      if (!mounted) return;
      setState(() {
        _booking = booking;
        _loading = false;
        _unit = null;
        _agent = null;
      });
      final unitId = _intValue(booking['unitId']);
      final agentId = _intValue(booking['rentalProfileId']);
      if (unitId != null) {
        try {
          final unit = await widget.api.getUnitDetails(
            unitId,
            token: widget.session.token,
          );
          if (mounted) setState(() => _unit = unit);
        } on TanteApiException catch (error) {
          if (mounted) setState(() => _unitError = error.message);
        }
      }
      if (agentId != null) {
        try {
          final agent = await widget.api.getAgentProfileDetails(
            agentId,
            widget.session.token,
          );
          if (mounted) setState(() => _agent = agent);
        } on TanteApiException catch (error) {
          if (mounted) setState(() => _agentError = error.message);
        }
      }
    } on TanteApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    }
  }

  Future<void> _pay() async {
    final booking = _booking;
    final rawUrl = booking?['paymentUrl']?.toString().trim() ?? '';
    final uri = Uri.tryParse(rawUrl);
    if (uri == null ||
        !const ['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty) {
      _message('A secure payment link is not available yet.');
      return;
    }
    setState(() => _openingPayment = true);
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) _message('Unable to open the payment link.');
    } on Exception catch (error) {
      if (mounted) _message('Unable to open payment: $error');
    } finally {
      if (mounted) setState(() => _openingPayment = false);
    }
  }

  void _message(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Viewing details'),
      actions: [
        IconButton(
          tooltip: 'Refresh status',
          onPressed: _loading ? null : _load,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _load,
                    child: const Text('Try again'),
                  ),
                ],
              ),
            ),
          )
        : _booking == null
        ? const Center(child: Text('Viewing details are unavailable.'))
        : _content(_booking!),
  );

  Widget _content(Map<String, dynamic> booking) {
    final outcome = booking['outcome'] is Map
        ? Map<String, dynamic>.from(booking['outcome'] as Map)
        : null;
    final status = booking['status']?.toString() ?? 'UNKNOWN';
    final paymentStatus = booking['paymentStatus']?.toString() ?? 'UNKNOWN';
    final paymentUrl = booking['paymentUrl']?.toString();
    final canPay =
        status.toUpperCase() == 'PENDING' &&
        const {
          'AWAITING_PAYMENT',
          'FAILED',
        }.contains(paymentStatus.toUpperCase());
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Viewing ${booking['reference'] ?? widget.reference}',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: const Color(0xFF102F4C),
          ),
        ),
        const SizedBox(height: 16),
        _card('Booking status', [
          _row('Status', _readable(status)),
          _row('Payment', _readable(paymentStatus)),
          _row('Start time', _date(booking['startTime'])),
          _row('End time', _date(booking['endTime'])),
          _row('Viewing fee', _money(booking['serviceFee'])),
          _row('Payment deadline', _date(booking['holdExpiresAt'])),
          _row('Payment updated', _date(booking['paymentUpdatedAt'])),
          if ((booking['notes']?.toString() ?? '').trim().isNotEmpty)
            _row('Notes', booking['notes']),
          if (outcome != null)
            _row(
              'Outcome',
              '${_readable(outcome['type'])}'
                  '${(outcome['notes']?.toString() ?? '').isEmpty ? '' : ' — ${outcome['notes']}'}',
            ),
        ]),
        _card('Rental unit', [
          if (_unit != null) ...[
            _row('Property', _unit!.propertyName),
            _row('Unit', _unit!.unitNumber),
            _row('Address', _unit!.address.join(', ')),
          ] else
            Text(_unitError ?? 'Loading unit information…'),
        ]),
        _card('Agent', [
          if (_agent != null) ...[
            _row('Name', _agent!['name']),
            _row('Phone', _agent!['phoneNumber']),
            _row('Email', _agent!['email']),
          ] else
            Text(_agentError ?? 'Loading agent information…'),
        ]),
        if (canPay)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: FilledButton.icon(
              onPressed: _openingPayment ? null : _pay,
              icon: const Icon(Icons.payment),
              label: Text(
                _openingPayment
                    ? 'Opening payment…'
                    : paymentUrl == null || paymentUrl.isEmpty
                    ? 'Payment link unavailable'
                    : 'Pay viewing fee',
              ),
            ),
          ),
      ],
    );
  }

  Widget _card(String title, List<Widget> children) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    ),
  );

  Widget _row(String label, Object? value) {
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty || text == 'null') return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(label, style: const TextStyle(color: Colors.black54)),
          ),
          Expanded(child: SelectableText(text)),
        ],
      ),
    );
  }

  String _date(Object? value) {
    final raw = value?.toString() ?? '';
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw.isEmpty ? 'Not set' : raw;
    return parsed.toLocal().toString().substring(0, 16);
  }

  String _money(Object? value) {
    final amount = num.tryParse(value?.toString() ?? '');
    if (amount == null) return 'Not provided';
    return 'TZS ${amount.round()}';
  }

  String _readable(Object? value) => (value?.toString() ?? 'Unknown')
      .split('_')
      .map(
        (word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}',
      )
      .join(' ');
}

int? _intValue(Object? value) =>
    value is num ? value.toInt() : int.tryParse(value?.toString() ?? '');
