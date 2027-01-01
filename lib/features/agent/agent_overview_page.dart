import 'package:flutter/material.dart';

import '../../services/tante_api.dart';

class AgentOverviewPage extends StatefulWidget {
  const AgentOverviewPage({
    super.key,
    required this.api,
    required this.session,
    required this.agentProfileId,
    required this.profileName,
    required this.properties,
    required this.units,
    required this.leases,
    required this.viewings,
    required this.applications,
    required this.onUnits,
    required this.onLeases,
    required this.onViewings,
    required this.onApplications,
    required this.onRefresh,
    this.loading = const {},
    this.errors = const {},
    this.onRetry,
    this.summaryRevision = 0,
  });

  final TanteApi api;
  final AuthSession session;
  final int agentProfileId;
  final String profileName;
  final List<Map<String, dynamic>> properties;
  final List<Map<String, dynamic>> units;
  final List<Map<String, dynamic>> leases;
  final List<Map<String, dynamic>> viewings;
  final List<Map<String, dynamic>> applications;
  final VoidCallback onUnits;
  final VoidCallback onLeases;
  final VoidCallback onViewings;
  final VoidCallback onApplications;
  final VoidCallback onRefresh;
  final Set<String> loading;
  final Map<String, String> errors;
  final ValueChanged<String>? onRetry;
  final int summaryRevision;

  @override
  State<AgentOverviewPage> createState() => _AgentOverviewPageState();
}

class _AgentOverviewPageState extends State<AgentOverviewPage> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  Map<String, dynamic>? _summary;
  String? _summaryError;
  bool _loadingSummary = true;
  int _summaryRequest = 0;

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  @override
  void didUpdateWidget(covariant AgentOverviewPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.agentProfileId != widget.agentProfileId ||
        oldWidget.session.token != widget.session.token ||
        oldWidget.api != widget.api ||
        oldWidget.summaryRevision != widget.summaryRevision) {
      if (oldWidget.agentProfileId != widget.agentProfileId ||
          oldWidget.session.token != widget.session.token) {
        _month = DateTime(DateTime.now().year, DateTime.now().month);
      }
      _loadSummary();
    }
  }

  Future<void> _loadSummary() async {
    final request = ++_summaryRequest;
    setState(() {
      _loadingSummary = true;
      _summaryError = null;
      _summary = null;
    });
    try {
      final result = await widget.api.getMonthlyRentCollectionSummary(
        rentalProfileId: widget.agentProfileId,
        month: _month.month,
        year: _month.year,
        token: widget.session.token,
      );
      if (mounted && request == _summaryRequest) {
        setState(() => _summary = result);
      }
    } on TanteApiException catch (error) {
      if (mounted && request == _summaryRequest) {
        setState(() => _summaryError = error.message);
      }
    } finally {
      if (mounted && request == _summaryRequest) {
        setState(() => _loadingSummary = false);
      }
    }
  }

  void _changeMonth(int amount) {
    setState(() => _month = DateTime(_month.year, _month.month + amount));
    _loadSummary();
  }

  @override
  Widget build(BuildContext context) {
    final applicationsToReview = widget.applications
        .where((application) => application['status'] == 'DRAFT')
        .length;
    final applicationsToFinalize = widget.applications
        .where((application) => application['status'] == 'PAID')
        .length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Dashboard',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF102F4C),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Refresh dashboard',
              onPressed: widget.onRefresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text('Overview for ${widget.profileName}'),
        const SizedBox(height: 16),
        _metric(
          'Rental units',
          'units',
          widget.units.length,
          Icons.home_work_outlined,
          widget.onUnits,
          detail:
              '${widget.units.where((unit) => unit['status'] == 'AVAILABLE').length} available',
        ),
        _metric(
          'Viewing requests',
          'viewings',
          widget.viewings
              .where((booking) => booking['status'] == 'DRAFT')
              .length,
          Icons.event_outlined,
          widget.onViewings,
          detail: 'Awaiting review',
        ),
        _metric(
          'Lease applications',
          'applications',
          widget.applications.length,
          Icons.assignment_outlined,
          widget.onApplications,
          detail:
              '$applicationsToReview to review · $applicationsToFinalize to finalize',
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Rent collection',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Previous month',
                      onPressed: _loadingSummary
                          ? null
                          : () => _changeMonth(-1),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Text('${_month.year}-${_twoDigits(_month.month)}'),
                    IconButton(
                      tooltip: 'Next month',
                      onPressed: _loadingSummary ? null : () => _changeMonth(1),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                if (_loadingSummary)
                  const Center(child: CircularProgressIndicator())
                else if (_summaryError != null) ...[
                  Text(_summaryError!),
                  TextButton(
                    onPressed: _loadSummary,
                    child: const Text('Retry rent collection'),
                  ),
                ] else ...[
                  _amount(
                    'Expected',
                    _summary?['totalExpectedAmount'],
                    const Color(0xFF0F172A),
                  ),
                  _amount(
                    'Collected',
                    _summary?['totalAmountPaid'],
                    const Color(0xFF16A34A),
                  ),
                  _amount(
                    'Outstanding',
                    _summary?['totalOutstandingAmount'],
                    const Color(0xFFEF4444),
                  ),
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: (_number(_summary?['progressPercentage']) / 100)
                        .clamp(0, 1),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${_number(_summary?['progressPercentage']).round()}% collected',
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _metric(
    String title,
    String section,
    int count,
    IconData icon,
    VoidCallback onTap, {
    String? detail,
  }) => Card(
    child: Column(
      children: [
        ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.loading.contains(section)
                    ? 'Loading…'
                    : widget.errors.containsKey(section)
                    ? 'Unavailable'
                    : '$count',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (widget.errors[section] != null)
                Text(widget.errors[section]!)
              else if (!widget.loading.contains(section) && detail != null)
                Text(detail),
            ],
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: onTap,
        ),
        if (widget.errors.containsKey(section))
          TextButton(
            onPressed: () => widget.onRetry?.call(section),
            child: Text('Retry $title'),
          ),
      ],
    ),
  );

  Widget _amount(String label, Object? value, Color color) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Text(
          'TZS ${_number(value).round()}',
          style: TextStyle(fontWeight: FontWeight.w700, color: color),
        ),
      ],
    ),
  );

  double _number(Object? raw) {
    final value = raw is num ? raw.toDouble() : double.tryParse('$raw');
    return value != null && value.isFinite ? value : 0;
  }

  String _twoDigits(int value) => value.toString().padLeft(2, '0');
}
