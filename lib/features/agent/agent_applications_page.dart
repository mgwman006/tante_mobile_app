import 'package:flutter/material.dart';
import 'package:tante/services/tante_api.dart';

class AgentApplicationsPage extends StatefulWidget {
  const AgentApplicationsPage({
    super.key,
    required this.api,
    required this.rentalProfileId,
    required this.token,
    this.onApplicationsChanged,
  });

  final TanteApi api;
  final int rentalProfileId;
  final String token;
  final ValueChanged<List<Map<String, dynamic>>>? onApplicationsChanged;

  @override
  State<AgentApplicationsPage> createState() => _AgentApplicationsPageState();
}

class _AgentApplicationsPageState extends State<AgentApplicationsPage> {
  List<Map<String, dynamic>> _applications = const [];
  String? _error;
  bool _loading = true;
  final Set<int> _updating = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant AgentApplicationsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rentalProfileId != widget.rentalProfileId ||
        oldWidget.token != widget.token) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final applications = await widget.api.getLeaseApplicationsByRentalProfile(
        widget.rentalProfileId,
        widget.token,
      );
      if (mounted) setState(() => _applications = applications);
    } on TanteApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _update(Map<String, dynamic> application, String action) async {
    final id = int.tryParse(application['id']?.toString() ?? '');
    if (id == null || !_updating.add(id)) return;
    setState(() {});
    try {
      final updated = await widget.api.updateLeaseApplication(
        applicationId: id,
        action: action,
        token: widget.token,
      );
      if (mounted) {
        final next = _applications
            .map((item) => item['id'] == updated['id'] ? updated : item)
            .toList();
        setState(() => _applications = next);
        widget.onApplicationsChanged?.call(next);
      }
    } on TanteApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      _updating.remove(id);
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }
    if (_applications.isEmpty) {
      return const Center(child: Text('There are no lease applications yet.'));
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Lease applications',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        ..._applications.map((application) {
          final status = application['status']?.toString() ?? 'UNKNOWN';
          final id = int.tryParse(application['id']?.toString() ?? '');
          final updating = id != null && _updating.contains(id);
          final name =
              '${application['firstName'] ?? ''} ${application['lastName'] ?? ''}'
                  .trim();
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.isEmpty ? 'Applicant' : name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'Unit ${application['unitId']} · ${application['requesterPhoneNumber'] ?? ''}',
                  ),
                  Text('Status: ${status.replaceAll('_', ' ')}'),
                  if (application['notes']?.toString().isNotEmpty == true)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(application['notes'].toString()),
                    ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      if (status == 'DRAFT' || status == 'PENDING')
                        OutlinedButton(
                          onPressed: updating
                              ? null
                              : () => _update(application, 'approve'),
                          child: const Text('Approve'),
                        ),
                      if (status == 'DRAFT' || status == 'PENDING')
                        TextButton(
                          onPressed: updating
                              ? null
                              : () => _update(application, 'reject'),
                          child: const Text('Reject'),
                        ),
                      if (status == 'PAID')
                        FilledButton(
                          onPressed: updating
                              ? null
                              : () => _update(application, 'complete'),
                          child: const Text('Complete'),
                        ),
                      if (updating)
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}
