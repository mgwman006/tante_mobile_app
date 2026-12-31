import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/session_scope.dart';
import '../../services/tante_api.dart';
import 'listings_page.dart';
import 'unit_details_page.dart';

class AgentDetailsPage extends StatefulWidget {
  const AgentDetailsPage({
    super.key,
    required this.agentId,
    this.api,
    this.token,
  });

  final int agentId;
  final TanteApi? api;
  final String? token;

  @override
  State<AgentDetailsPage> createState() => _AgentDetailsPageState();
}

class _AgentDetailsPageState extends State<AgentDetailsPage> {
  late final TanteApi _api = widget.api ?? TanteApi();
  Map<String, dynamic>? _agent;
  List<RentalListing> _units = const [];
  String? _profileError;
  String? _unitsError;
  bool _profileLoading = true;
  bool _unitsLoading = true;
  bool _profileStarted = false;
  int _profileRequestId = 0;
  String? _token;

  @override
  void initState() {
    super.initState();
    _loadUnits();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final token = widget.token ?? SessionScope.maybeOf(context)?.session?.token;
    if (!_profileStarted || token != _token) {
      _profileStarted = true;
      _token = token;
      _loadProfile();
    }
  }

  Future<void> _loadProfile() async {
    final requestId = ++_profileRequestId;
    setState(() {
      _profileLoading = true;
      _profileError = null;
    });
    try {
      final agent = await _api.getAgentProfileDetails(widget.agentId, _token);
      if (mounted && requestId == _profileRequestId) {
        setState(() => _agent = agent);
      }
    } on TanteApiException catch (error) {
      if (mounted && requestId == _profileRequestId) {
        setState(() => _profileError = error.message);
      }
    } finally {
      if (mounted && requestId == _profileRequestId) {
        setState(() => _profileLoading = false);
      }
    }
  }

  Future<void> _loadUnits() async {
    setState(() {
      _unitsLoading = true;
      _unitsError = null;
    });
    try {
      final units = await _api.getUnitsByAgentId(widget.agentId);
      final listings = units
          .where(
            (unit) =>
                unit['isListed'] == true &&
                unit['status'].toString().toUpperCase() == 'AVAILABLE',
          )
          .map(RentalListing.fromJson)
          .toList();
      if (!mounted) return;
      setState(() => _units = listings);
    } on TanteApiException catch (error) {
      if (mounted) setState(() => _unitsError = error.message);
    } finally {
      if (mounted) setState(() => _unitsLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Agent profile'),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: () {
            _loadProfile();
            _loadUnits();
          },
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (_profileLoading)
          const Center(child: CircularProgressIndicator())
        else if (_profileError != null)
          _errorCard(_profileError!, _loadProfile)
        else if (_agent != null)
          _profileCard(_agent!),
        const SizedBox(height: 20),
        const Text('EXPLORE PROPERTIES'),
        Row(
          children: [
            Expanded(
              child: Text(
                'Available listings',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF102F4C),
                ),
              ),
            ),
            if (!_unitsLoading && _unitsError == null)
              Text(
                '${_units.length} ${_units.length == 1 ? 'listing' : 'listings'}',
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (_unitsLoading)
          const Center(child: CircularProgressIndicator())
        else if (_unitsError != null)
          _errorCard(_unitsError!, _loadUnits)
        else if (_units.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No available listings at the moment.'),
            ),
          )
        else
          ..._units.asMap().entries.map(
            (entry) => ListingCard(
              listing: entry.value,
              index: entry.key,
              onOpen: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) =>
                      UnitDetailsPage(unitId: entry.value.id, api: _api),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _profileCard(Map<String, dynamic> profile) {
    final phone = profile['phoneNumber']?.toString().trim() ?? '';
    final email = profile['email']?.toString().trim() ?? '';
    final package = profile['subscriptionPackage']?.toString() ?? '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 32,
              child: Text(
                (profile['name']?.toString().trim().isNotEmpty ?? false)
                    ? profile['name'].toString().trim()[0].toUpperCase()
                    : '?',
              ),
            ),
            const SizedBox(height: 12),
            const Text('RENTAL AGENT'),
            Text(
              profile['name']?.toString() ?? 'Rental agent',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            if (package.isNotEmpty) Text('Package: ${_readable(package)}'),
            if (_money(profile['viewingServiceFee']).isNotEmpty)
              Text('Viewing fee: ${_money(profile['viewingServiceFee'])}'),
            if (phone.isNotEmpty)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(phone),
                trailing: IconButton(
                  tooltip: 'Call agent',
                  onPressed: _phoneUri(phone) == null
                      ? null
                      : () => _launchContact(_phoneUri(phone)!),
                  icon: const Icon(Icons.call),
                ),
              ),
            if (email.isNotEmpty)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.email_outlined),
                title: Text(email),
                trailing: IconButton(
                  tooltip: 'Email agent',
                  onPressed: !_validEmail(email)
                      ? null
                      : () =>
                            _launchContact(Uri(scheme: 'mailto', path: email)),
                  icon: const Icon(Icons.send_outlined),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _errorCard(String error, VoidCallback retry) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Text(error),
          TextButton(onPressed: retry, child: const Text('Try again')),
        ],
      ),
    ),
  );

  Uri? _phoneUri(String phone) {
    final cleaned = phone.replaceAll(RegExp(r'[\s().-]'), '');
    if (!RegExp(r'^\+?\d+$').hasMatch(cleaned)) return null;
    return Uri(scheme: 'tel', path: cleaned);
  }

  bool _validEmail(String value) =>
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value);

  Future<void> _launchContact(Uri uri) async {
    try {
      final opened = await launchUrl(uri);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to open the contact action.')),
        );
      }
    } on Exception catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to open contact: $error')),
        );
      }
    }
  }

  String _money(Object? value) {
    final amount = num.tryParse(value?.toString() ?? '');
    if (amount == null) return '';
    return 'TZS ${amount.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (match) => ',')}';
  }

  String _readable(String value) => value
      .split('_')
      .map(
        (word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}',
      )
      .join(' ');
}
