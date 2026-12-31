import 'package:flutter/material.dart';

import '../../services/tante_api.dart';

class AgentInvitationsPage extends StatefulWidget {
  const AgentInvitationsPage({
    super.key,
    required this.api,
    required this.session,
    required this.agentProfileId,
    required this.invitations,
    required this.error,
    required this.onRetry,
    required this.onAccepted,
  });

  final TanteApi api;
  final AuthSession session;
  final int agentProfileId;
  final List<Map<String, dynamic>> invitations;
  final String? error;
  final VoidCallback onRetry;
  final VoidCallback onAccepted;

  @override
  State<AgentInvitationsPage> createState() => _AgentInvitationsPageState();
}

class _AgentInvitationsPageState extends State<AgentInvitationsPage> {
  final Set<String> _opening = {};

  @override
  Widget build(BuildContext context) {
    if (widget.error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: widget.onRetry,
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }
    if (widget.invitations.isEmpty) {
      return const Center(
        child: Text('There are no lease invitations for this agent profile.'),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Lease invitations',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        ...widget.invitations.map((invitation) {
          final token = invitation['invitationToken']?.toString() ?? '';
          final status = invitation['status']?.toString() ?? 'UNKNOWN';
          final busy = _opening.contains(token);
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              leading: const CircleAvatar(
                child: Icon(Icons.mark_email_unread_outlined),
              ),
              title: Text(
                'Lease ${invitation['leaseReference'] ?? invitation['leaseId']}',
              ),
              subtitle: Text(
                '${_readable(status)}'
                '${invitation['sentAt'] == null ? '' : '\nSent: ${_date(invitation['sentAt'])}'}'
                '${invitation['expiresAt'] == null ? '' : '\nExpires: ${_date(invitation['expiresAt'])}'}',
              ),
              isThreeLine: true,
              trailing: busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.chevron_right),
              onTap: token.isEmpty || busy
                  ? null
                  : () async {
                      setState(() => _opening.add(token));
                      final accepted = await Navigator.of(context).push<bool>(
                        MaterialPageRoute(
                          builder: (_) => AgentInvitationDetailsPage(
                            api: widget.api,
                            session: widget.session,
                            agentProfileId: widget.agentProfileId,
                            invitationToken: token,
                          ),
                        ),
                      );
                      if (mounted) {
                        setState(() => _opening.remove(token));
                        if (accepted == true) widget.onAccepted();
                      }
                    },
            ),
          );
        }),
      ],
    );
  }

  String _date(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    return date == null ? value?.toString() ?? '' : date.toLocal().toString();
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

class AgentInvitationDetailsPage extends StatefulWidget {
  const AgentInvitationDetailsPage({
    super.key,
    required this.api,
    required this.session,
    required this.agentProfileId,
    required this.invitationToken,
  });

  final TanteApi api;
  final AuthSession session;
  final int agentProfileId;
  final String invitationToken;

  @override
  State<AgentInvitationDetailsPage> createState() =>
      _AgentInvitationDetailsPageState();
}

class _AgentInvitationDetailsPageState
    extends State<AgentInvitationDetailsPage> {
  Map<String, dynamic>? _invitation;
  Map<String, dynamic>? _lease;
  String? _error;
  bool _loading = true;
  bool _accepting = false;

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
      final invitation = await widget.api.getTenantInvitation(
        widget.invitationToken,
        widget.session.token,
      );
      final leaseId = _intValue(invitation['leaseId']);
      if (leaseId == null) {
        throw const TanteApiException(
          'The rent service returned an invitation without a lease.',
        );
      }
      final lease = await widget.api.getLeaseDetails(
        leaseId,
        widget.session.token,
      );
      if (mounted) {
        setState(() {
          _invitation = invitation;
          _lease = lease;
          _loading = false;
        });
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

  Future<void> _accept() async {
    if (_accepting) return;
    setState(() => _accepting = true);
    try {
      await widget.api.acceptAgentLeaseInvitation(
        invitationToken: widget.invitationToken,
        agentProfileId: widget.agentProfileId,
        token: widget.session.token,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lease invitation accepted.')),
      );
      Navigator.pop(context, true);
    } on TanteApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _accepting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Agent lease invitation')),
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
                  TextButton(onPressed: _load, child: const Text('Retry')),
                ],
              ),
            ),
          )
        : _details(),
    bottomNavigationBar:
        _invitation?['status']?.toString().toUpperCase() == 'PENDING'
        ? SafeArea(
            minimum: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: _accepting ? null : _accept,
              child: Text(_accepting ? 'Accepting…' : 'Accept invitation'),
            ),
          )
        : null,
  );

  Widget _details() {
    final lease = _lease!;
    final rent = lease['rent'] is Map
        ? Map<String, dynamic>.from(lease['rent'] as Map)
        : const <String, dynamic>{};
    final tenant = lease['tenant'] is Map
        ? Map<String, dynamic>.from(lease['tenant'] as Map)
        : const <String, dynamic>{};
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Lease invitation',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: const Color(0xFF102F4C),
          ),
        ),
        const SizedBox(height: 14),
        _detailsCard('Lease', [
          _line('Reference', lease['referenceNumber']),
          _line('Status', lease['status']),
          _line('Start date', lease['startDate']),
          _line('End date', lease['endDate']),
          _line('Rent', '${rent['amount'] ?? '—'} ${rent['currency'] ?? ''}'),
          _line('Frequency', rent['frequency']),
          _line(
            'Tenant',
            '${tenant['firstName'] ?? ''} ${tenant['lastName'] ?? ''}'.trim(),
          ),
          _line('Invitation status', _invitation?['status']),
        ]),
      ],
    );
  }

  Widget _detailsCard(String title, List<Widget> children) => Card(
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

  Widget _line(String label, Object? value) {
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty || text == 'null') return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: const TextStyle(color: Colors.black54)),
          ),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

int? _intValue(Object? value) =>
    value is num ? value.toInt() : int.tryParse(value?.toString() ?? '');
