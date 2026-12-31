import 'package:flutter/material.dart';
import 'package:tante/services/tante_api.dart';

import '../widgets/landlord_dashboard_widgets.dart';

class LandlordOverviewPage extends StatefulWidget {
  const LandlordOverviewPage({
    super.key,
    required this.profileName,
    required this.propertyCount,
    required this.unitCount,
    required this.leaseCount,
    required this.viewingCount,
    required this.onOpenProperties,
    required this.onOpenUnits,
    required this.onOpenLeases,
    required this.onOpenViewings,
    this.api,
    this.rentalProfileId,
    this.token,
    this.unitCountError,
    this.onRetryUnitCount,
    this.viewingCountError,
    this.onRetryViewings,
  });

  final String profileName;
  final int propertyCount;
  final int? unitCount;
  final int leaseCount;
  final int viewingCount;
  final VoidCallback onOpenProperties;
  final VoidCallback onOpenUnits;
  final VoidCallback onOpenLeases;
  final VoidCallback onOpenViewings;
  final TanteApi? api;
  final int? rentalProfileId;
  final String? token;
  final String? unitCountError;
  final VoidCallback? onRetryUnitCount;
  final String? viewingCountError;
  final VoidCallback? onRetryViewings;

  @override
  State<LandlordOverviewPage> createState() => _LandlordOverviewPageState();
}

class _LandlordOverviewPageState extends State<LandlordOverviewPage> {
  static const _monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  late DateTime _selectedMonth = DateTime(
    DateTime.now().year,
    DateTime.now().month,
  );
  Map<String, dynamic>? _collectionSummary;
  bool _loadingSummary = false;
  String? _summaryError;

  @override
  void initState() {
    super.initState();
    _loadCollectionSummary();
  }

  @override
  void didUpdateWidget(covariant LandlordOverviewPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rentalProfileId != widget.rentalProfileId ||
        oldWidget.token != widget.token) {
      _loadCollectionSummary();
    }
  }

  Future<void> _loadCollectionSummary() async {
    final api = widget.api;
    final rentalProfileId = widget.rentalProfileId;
    final token = widget.token;
    if (api == null || rentalProfileId == null || token == null) return;

    setState(() {
      _loadingSummary = true;
      _summaryError = null;
    });
    try {
      final summary = await api.getMonthlyRentCollectionSummary(
        rentalProfileId: rentalProfileId,
        month: _selectedMonth.month,
        year: _selectedMonth.year,
        token: token,
      );
      if (!mounted) return;
      setState(() {
        _collectionSummary = summary;
        _loadingSummary = false;
      });
    } on TanteApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _summaryError = error.message;
        _loadingSummary = false;
      });
    }
  }

  void _changeMonth(int offset) {
    setState(() {
      _selectedMonth = DateTime(
        _selectedMonth.year,
        _selectedMonth.month + offset,
      );
    });
    _loadCollectionSummary();
  }

  @override
  Widget build(BuildContext context) {
    return LandlordPageLayout(
      title: 'Your rental overview',
      subtitle: 'Live information for ${widget.profileName}.',
      children: [
        LandlordMetricCard(
          label: 'Properties',
          value: '${widget.propertyCount}',
          icon: Icons.apartment_rounded,
          onTap: widget.onOpenProperties,
        ),
        LandlordMetricCard(
          label: 'Rental units',
          value:
              widget.unitCount?.toString() ??
              (widget.unitCountError == null ? '...' : 'Unavailable'),
          icon: Icons.home_work_outlined,
          onTap: widget.onOpenUnits,
        ),
        if (widget.unitCountError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.unitCountError!),
                TextButton(
                  onPressed: widget.onRetryUnitCount,
                  child: const Text('Retry unit count'),
                ),
              ],
            ),
          ),
        LandlordMetricCard(
          label: 'Leases',
          value: '${widget.leaseCount}',
          icon: Icons.description_outlined,
          onTap: widget.onOpenLeases,
        ),
        LandlordMetricCard(
          label: 'Viewing bookings',
          value: widget.viewingCountError == null
              ? '${widget.viewingCount}'
              : 'Unavailable',
          icon: Icons.event_available_outlined,
          onTap: widget.onOpenViewings,
        ),
        if (widget.viewingCountError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.viewingCountError!),
                TextButton(
                  onPressed: widget.onRetryViewings,
                  child: const Text('Retry viewing count'),
                ),
              ],
            ),
          ),
        if (widget.api != null &&
            widget.rentalProfileId != null &&
            widget.token != null) ...[
          const SizedBox(height: 8),
          _rentCollectionCard(context),
        ],
      ],
    );
  }

  Widget _rentCollectionCard(BuildContext context) {
    final expected = _numValue(_collectionSummary?['totalExpectedAmount']);
    final collected = _numValue(_collectionSummary?['totalAmountPaid']);
    final outstanding = _numValue(
      _collectionSummary?['totalOutstandingAmount'],
    );
    final progressPct = _numValue(_collectionSummary?['progressPercentage']);
    final monthLabel =
        '${_monthNames[_selectedMonth.month - 1]} ${_selectedMonth.year}';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Rent Collection',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Previous month',
                  onPressed: _loadingSummary ? null : () => _changeMonth(-1),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Text(
                  monthLabel,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                IconButton(
                  tooltip: 'Next month',
                  onPressed: _loadingSummary ? null : () => _changeMonth(1),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            if (_loadingSummary)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_summaryError != null) ...[
              const SizedBox(height: 8),
              Text(_summaryError!, style: const TextStyle(color: Colors.red)),
              TextButton(
                onPressed: _loadCollectionSummary,
                child: const Text('Try again'),
              ),
            ] else ...[
              const SizedBox(height: 12),
              _amountRow(
                'Expected',
                '${_formatTzs(expected)} TZS',
                const Color(0xFF0F172A),
              ),
              const SizedBox(height: 8),
              _amountRow(
                'Collected',
                '${_formatTzs(collected)} TZS',
                const Color(0xFF16A34A),
              ),
              const SizedBox(height: 8),
              _amountRow(
                'Outstanding',
                '${_formatTzs(outstanding)} TZS',
                const Color(0xFFEF4444),
              ),
              const SizedBox(height: 14),
              LinearProgressIndicator(
                value: (progressPct / 100).clamp(0.0, 1.0),
                minHeight: 8,
                borderRadius: BorderRadius.circular(6),
                color: const Color(0xFF22C55E),
                backgroundColor: const Color(0xFFE5E7EB),
              ),
              const SizedBox(height: 10),
              Chip(
                label: Text('${progressPct.round()}% collected'),
                backgroundColor: const Color(0xFFE7F8E7),
                labelStyle: const TextStyle(
                  color: Color(0xFF147A43),
                  fontWeight: FontWeight.w600,
                ),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _amountRow(String label, String value, Color valueColor) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: Color(0xFF64748B))),
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  double _numValue(Object? raw) {
    if (raw is num) return raw.toDouble();
    return double.tryParse(raw?.toString() ?? '') ?? 0;
  }

  String _formatTzs(double amount) => amount
      .round()
      .toString()
      .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
}
