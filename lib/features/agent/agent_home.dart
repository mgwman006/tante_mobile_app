import 'package:flutter/material.dart';

import 'package:tante/features/landlord/pages/create_property_page.dart';
import 'package:tante/features/landlord/pages/landlord_leases_page.dart';
import 'package:tante/features/landlord/pages/landlord_properties_page.dart';
import 'package:tante/features/landlord/pages/landlord_units_page.dart';
import 'package:tante/features/landlord/pages/property_details_page.dart';
import 'package:tante/features/landlord/pages/landlord_viewings_page.dart';
import 'package:tante/services/session_scope.dart';
import 'package:tante/services/tante_api.dart';

import 'agent_applications_page.dart';
import 'agent_invitations_page.dart';
import 'agent_overview_page.dart';

class AgentHomePage extends StatefulWidget {
  const AgentHomePage({super.key, required this.session, this.api});

  final AuthSession session;
  final TanteApi? api;

  @override
  State<AgentHomePage> createState() => _AgentHomePageState();
}

class _AgentHomePageState extends State<AgentHomePage> {
  late final TanteApi _api = widget.api ?? TanteApi();
  List<Map<String, dynamic>> _profiles = const [];
  List<Map<String, dynamic>> _properties = const [];
  List<Map<String, dynamic>> _units = const [];
  List<Map<String, dynamic>> _leases = const [];
  List<Map<String, dynamic>> _viewings = const [];
  List<Map<String, dynamic>> _applications = const [];
  List<Map<String, dynamic>> _invitations = const [];
  String? _invitationError;
  Map<String, dynamic>? _virtualAccount;
  Map<String, dynamic>? _profile;
  bool _loading = true;
  bool _loadingDashboard = false;
  String? _error;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _loadProfiles();
  }

  Future<void> _loadProfiles() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profiles = await _api.getAgentProfiles(widget.session);
      if (!mounted) return;
      setState(() {
        _profiles = profiles;
        _profile = profiles
            .where(
              (item) => item['id']?.toString() == _profile?['id']?.toString(),
            )
            .firstOrNull;
        _loading = false;
      });
      if (_profile != null) {
        await _loadDashboard(_profile!);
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

  Future<void> _loadDashboard(Map<String, dynamic> profile) async {
    final id = int.tryParse(profile['id']?.toString() ?? '');
    if (id == null || id <= 0) return;
    setState(() {
      _profile = profile;
      _loadingDashboard = true;
      _error = null;
    });
    try {
      final values = await Future.wait([
        _api.getPropertiesByAgentId(id),
        _api.getLeasesByRentalProfile(id, widget.session.token),
        _api.getViewingBookings(id, widget.session.token),
        _api.getLeaseApplicationsByRentalProfile(id, widget.session.token),
        _api.getUnitsByAgentId(id),
      ]);
      if (!mounted) return;
      setState(() {
        _properties = values[0];
        _leases = values[1];
        _viewings = values[2];
        _applications = values[3];
        _units = values[4];
        _loadingDashboard = false;
        _tab = 0;
      });
      await _loadInvitations();
    } on TanteApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _loadingDashboard = false;
        });
      }
    }
  }

  Future<void> _loadInvitations() async {
    setState(() {
      _invitationError = null;
    });
    try {
      final invitations = await _api.getTenantInvitations(
        widget.session.phoneNumber,
        widget.session.token,
      );
      if (mounted) setState(() => _invitations = invitations);
    } on TanteApiException catch (error) {
      if (mounted) setState(() => _invitationError = error.message);
    }
  }

  Future<void> _refreshViewings() async {
    final id = int.tryParse(_profile?['id']?.toString() ?? '');
    if (id == null) return;
    try {
      final bookings = await _api.getViewingBookings(id, widget.session.token);
      if (mounted) setState(() => _viewings = bookings);
    } on TanteApiException catch (error) {
      if (mounted) _showMessage(error.message);
    }
  }

  Future<void> _refreshLeases() async {
    final id = int.tryParse(_profile?['id']?.toString() ?? '');
    if (id == null) return;
    try {
      final leases = await _api.getLeasesByRentalProfile(
        id,
        widget.session.token,
      );
      if (mounted) setState(() => _leases = leases);
    } on TanteApiException catch (error) {
      if (mounted) _showMessage(error.message);
    }
  }

  Future<void> _switchAgentProfile() async {
    if (_profiles.length <= 1) {
      setState(() => _profile = null);
      return;
    }
    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              title: Text(
                'Switch agent profile',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            ..._profiles.map(
              (profile) => ListTile(
                leading: Icon(
                  profile['id']?.toString() == _profile?['id']?.toString()
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                ),
                title: Text(profile['name']?.toString() ?? 'Agent profile'),
                onTap: () => Navigator.pop(context, profile),
              ),
            ),
          ],
        ),
      ),
    );
    if (selected != null && mounted) await _loadDashboard(selected);
  }

  Future<void> _createProfile() async {
    final name = TextEditingController();
    final fee = TextEditingController(text: '0');
    final package = await showDialog<String>(
      context: context,
      builder: (context) {
        var selectedPackage = 'INDIVIDUAL';
        int? organizationId;
        return StatefulBuilder(
          builder: (context, update) => AlertDialog(
            title: const Text('Create agent profile'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(
                      labelText: 'Profile name',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: fee,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Viewing service fee',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedPackage,
                    decoration: const InputDecoration(
                      labelText: 'Profile package',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'INDIVIDUAL',
                        child: Text('Individual'),
                      ),
                      DropdownMenuItem(value: 'BASIC', child: Text('Basic')),
                      DropdownMenuItem(
                        value: 'BUSINESS',
                        child: Text('Business'),
                      ),
                      DropdownMenuItem(
                        value: 'ENTERPRISE',
                        child: Text('Enterprise'),
                      ),
                    ],
                    onChanged: (value) =>
                        update(() => selectedPackage = value ?? 'INDIVIDUAL'),
                  ),
                  if (widget.session.memberships.isNotEmpty)
                    DropdownButtonFormField<int?>(
                      initialValue: organizationId,
                      decoration: const InputDecoration(
                        labelText: 'Organization (optional)',
                      ),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('Personal'),
                        ),
                        ...widget.session.memberships
                            .map((membership) {
                              final id = int.tryParse(
                                membership['organizationId']?.toString() ?? '',
                              );
                              return DropdownMenuItem<int?>(
                                value: id,
                                child: Text(
                                  membership['organizationName']?.toString() ??
                                      'Organization $id',
                                ),
                              );
                            })
                            .where((item) => item.value != null),
                      ],
                      onChanged: (value) =>
                          update(() => organizationId = value),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(
                  context,
                  '$selectedPackage|${organizationId ?? ''}',
                ),
                child: const Text('Create'),
              ),
            ],
          ),
        );
      },
    );
    if (package == null || !mounted) {
      name.dispose();
      fee.dispose();
      return;
    }
    final parts = package.split('|');
    try {
      final profile = await _api.createAgentProfile(
        session: widget.session,
        name: name.text,
        subscriptionPackage: parts.first,
        viewingServiceFee: double.tryParse(fee.text) ?? -1,
        organizationId: parts.length > 1 && parts[1].isNotEmpty
            ? int.tryParse(parts[1])
            : null,
        email: widget.session.email,
      );
      if (!mounted) return;
      setState(() => _profiles = [..._profiles, profile]);
      await _loadDashboard(profile);
    } on TanteApiException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } finally {
      name.dispose();
      fee.dispose();
    }
  }

  Future<void> _addProperty() async {
    final id = int.tryParse(_profile?['id']?.toString() ?? '');
    if (id == null) return;
    final property = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => CreatePropertyPage(
          api: _api,
          session: widget.session,
          rentalProfileId: id,
        ),
      ),
    );
    if (property != null && mounted) {
      setState(() => _properties = [..._properties, property]);
    }
  }

  Future<void> _editViewingFee() async {
    final id = int.tryParse(_profile?['id']?.toString() ?? '');
    if (id == null) return;
    final controller = TextEditingController(
      text: _profile?['viewingServiceFee']?.toString() ?? '',
    );
    final value = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Update viewing fee'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Fee (TZS)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final raw = controller.text.trim();
              final amount = double.tryParse(raw);
              if (!RegExp(r'^\d{1,10}(?:\.\d{1,2})?$').hasMatch(raw) ||
                  amount == null ||
                  !amount.isFinite) {
                _showMessage(
                  'Enter a non-negative fee with up to two decimals.',
                );
                return;
              }
              Navigator.pop(context, amount);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || !mounted) return;
    try {
      final profile = await _api.updateViewingServiceFee(
        rentalProfileId: id,
        viewingServiceFee: value,
        token: widget.session.token,
      );
      if (mounted) setState(() => _profile = {...?_profile, ...profile});
    } on TanteApiException catch (error) {
      if (mounted) _showMessage(error.message);
    }
  }

  Future<void> _changePackage() async {
    final id = int.tryParse(_profile?['id']?.toString() ?? '');
    if (id == null) return;
    final availableOrganizations = widget.session.memberships
        .map((item) => int.tryParse(item['organizationId']?.toString() ?? ''))
        .whereType<int>()
        .where((value) => value > 0)
        .toSet();
    var package = _profile?['subscriptionPackage']?.toString() ?? 'INDIVIDUAL';
    var organizationId = int.tryParse(
      _profile?['organizationId']?.toString() ?? '',
    );
    final selection = await showDialog<(String, int?)>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Agent profile package'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: package,
                decoration: const InputDecoration(labelText: 'Package'),
                items: const [
                  DropdownMenuItem(
                    value: 'INDIVIDUAL',
                    child: Text('Individual'),
                  ),
                  DropdownMenuItem(value: 'BASIC', child: Text('Basic')),
                  DropdownMenuItem(value: 'BUSINESS', child: Text('Business')),
                  DropdownMenuItem(
                    value: 'ENTERPRISE',
                    child: Text('Enterprise'),
                  ),
                ],
                onChanged: (value) =>
                    update(() => package = value ?? 'INDIVIDUAL'),
              ),
              if (package != 'INDIVIDUAL') ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: availableOrganizations.contains(organizationId)
                      ? organizationId
                      : null,
                  decoration: const InputDecoration(labelText: 'Organization'),
                  items: widget.session.memberships
                      .map((membership) {
                        final orgId = int.tryParse(
                          membership['organizationId']?.toString() ?? '',
                        );
                        if (orgId == null ||
                            !availableOrganizations.contains(orgId)) {
                          return null;
                        }
                        return DropdownMenuItem<int>(
                          value: orgId,
                          child: Text(
                            membership['organizationName']?.toString() ??
                                'Organization $orgId',
                          ),
                        );
                      })
                      .whereType<DropdownMenuItem<int>>()
                      .toList(),
                  onChanged: (value) => update(() => organizationId = value),
                ),
                if (availableOrganizations.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'Select an organization membership before choosing this package.',
                    ),
                  ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed:
                  package != 'INDIVIDUAL' &&
                      !availableOrganizations.contains(organizationId)
                  ? null
                  : () => Navigator.pop(context, (
                      package,
                      package == 'INDIVIDUAL' ? null : organizationId,
                    )),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (selection == null || !mounted) return;
    try {
      final profile = await _api.updateAgentProfilePackage(
        agentId: id,
        subscriptionPackage: selection.$1,
        organizationId: selection.$2,
        token: widget.session.token,
      );
      if (mounted) setState(() => _profile = {...?_profile, ...profile});
    } on TanteApiException catch (error) {
      if (mounted) _showMessage(error.message);
    }
  }

  Future<void> _openVirtualAccount() async {
    final id = int.tryParse(_profile?['id']?.toString() ?? '');
    if (id == null) return;
    try {
      Map<String, dynamic> account;
      try {
        account = await _api.getRentalProfileVirtualAccount(
          id,
          widget.session.token,
        );
      } on TanteApiException catch (error) {
        if (error.statusCode != 404) rethrow;
        account = await _api.createRentalProfileVirtualAccount(
          id,
          widget.session.token,
        );
      }
      if (mounted) {
        setState(() => _virtualAccount = account);
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Agent Ewallet'),
            content: Text(
              '${account['currency']} ${account['balance']}\n'
              'Status: ${account['active'] == true ? 'Active' : 'Inactive'}\n'
              'Account type: ${account['accountType']}',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          ),
        );
      }
    } on TanteApiException catch (error) {
      if (mounted) _showMessage(error.message);
    }
  }

  Future<void> _openProperty(Map<String, dynamic> property) async {
    final profileId = int.tryParse(_profile?['id']?.toString() ?? '');
    final propertyId = int.tryParse(property['id']?.toString() ?? '');
    if (profileId == null || propertyId == null) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => PropertyDetailsPage(
          propertyId: propertyId,
          rentalProfileId: profileId,
          api: _api,
          token: widget.session.token,
          createdByUserId: widget.session.userId,
        ),
      ),
    );
  }

  void _switchService() => showServiceSwitcher(
    context: context,
    session: widget.session,
    currentService: TanteService.agent,
  );

  void _logout() {
    SessionScope.maybeOf(context)?.clear();
    Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
  }

  void _showMessage(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null && _profile == null) return _errorPage();
    if (_profile == null) return _profilePicker();
    final profileId = int.tryParse(_profile!['id']?.toString() ?? '');
    if (profileId == null) return _profilePicker();
    final pages = [
      AgentOverviewPage(
        api: _api,
        session: widget.session,
        agentProfileId: profileId,
        profileName: _profile!['name']?.toString() ?? 'Agent profile',
        properties: _properties,
        units: _units,
        leases: _leases,
        viewings: _viewings,
        applications: _applications,
        onProperties: () => setState(() => _tab = 1),
        onUnits: () => Navigator.push<void>(
          context,
          MaterialPageRoute(
            builder: (_) => LandlordUnitsPage(
              api: _api,
              session: widget.session,
              rentalProfileId: profileId,
              profileName: _profile!['name']?.toString() ?? 'Agent profile',
            ),
          ),
        ),
        onLeases: () => setState(() => _tab = 2),
        onViewings: () => setState(() => _tab = 3),
        onApplications: () => setState(() => _tab = 4),
      ),
      LandlordPropertiesPage(
        properties: _properties,
        onAddProperty: _addProperty,
        onOpenProperty: _openProperty,
      ),
      LandlordLeasesPage(
        leases: _leases,
        api: _api,
        token: widget.session.token,
        rentalProfileId: profileId,
        payerUserId: widget.session.userId,
        onLeaseCreated: (lease) =>
            setState(() => _leases = [..._leases, lease]),
      ),
      LandlordViewingsPage(
        api: _api,
        rentalProfileId: profileId,
        rentalProfileName: _profile!['name']?.toString() ?? 'Agent profile',
        token: widget.session.token,
        onBookingsLoaded: (_) => _refreshViewings(),
      ),
      AgentApplicationsPage(
        api: _api,
        rentalProfileId: profileId,
        token: widget.session.token,
        onApplicationsChanged: (applications) =>
            setState(() => _applications = applications),
      ),
      AgentInvitationsPage(
        api: _api,
        session: widget.session,
        agentProfileId: profileId,
        invitations: _invitations,
        error: _invitationError,
        onRetry: _loadInvitations,
        onAccepted: () async {
          await _loadInvitations();
          await _refreshLeases();
        },
      ),
      _account(),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'AgentApp',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            Text(
              _profile!['name']?.toString() ?? 'Agent profile',
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Switch agent profile',
            onPressed: _switchAgentProfile,
            icon: const Icon(Icons.switch_account_outlined),
          ),
          IconButton(
            tooltip: 'Switch service',
            onPressed: _switchService,
            icon: const Icon(Icons.apps_rounded),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loadProfiles,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loadingDashboard
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _errorBody()
          : IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.grid_view_rounded),
            label: 'Overview',
          ),
          NavigationDestination(
            icon: Icon(Icons.apartment_rounded),
            label: 'Properties',
          ),
          NavigationDestination(
            icon: Icon(Icons.description_outlined),
            label: 'Leases',
          ),
          NavigationDestination(
            icon: Icon(Icons.event_outlined),
            label: 'Viewings',
          ),
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            label: 'Applications',
          ),
          NavigationDestination(
            icon: Icon(Icons.mark_email_unread_outlined),
            label: 'Invitations',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Account',
          ),
        ],
      ),
    );
  }

  Widget _account() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Text(
        _profile?['name']?.toString() ?? 'Agent profile',
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
      ),
      ListTile(
        title: const Text('Profile ID'),
        subtitle: Text(_profile?['id']?.toString() ?? '—'),
      ),
      ListTile(
        title: const Text('Email'),
        subtitle: Text(
          _profile?['email']?.toString() ?? widget.session.email ?? '—',
        ),
      ),
      ListTile(
        title: const Text('Phone number'),
        subtitle: Text(widget.session.phoneNumber),
      ),
      ListTile(
        title: const Text('Organization'),
        subtitle: Text(
          _profile?['organizationName']?.toString() ??
              _profile?['organizationId']?.toString() ??
              '—',
        ),
      ),
      ListTile(
        title: const Text('Viewing fee'),
        subtitle: Text(_profile?['viewingServiceFee']?.toString() ?? 'Not set'),
        trailing: IconButton(
          tooltip: 'Edit viewing fee',
          onPressed: _editViewingFee,
          icon: const Icon(Icons.edit_outlined),
        ),
      ),
      ListTile(
        title: const Text('Profile package'),
        subtitle: Text(
          _profile?['subscriptionPackage']?.toString() ?? 'Individual',
        ),
        trailing: IconButton(
          tooltip: 'Change package',
          onPressed: _changePackage,
          icon: const Icon(Icons.tune),
        ),
      ),
      ListTile(
        title: const Text('Agent Ewallet'),
        subtitle: Text(
          _virtualAccount == null
              ? 'View or create your profile virtual account'
              : '${_virtualAccount!['currency']} ${_virtualAccount!['balance']}',
        ),
        trailing: IconButton(
          tooltip: 'Open agent Ewallet',
          onPressed: _openVirtualAccount,
          icon: const Icon(Icons.account_balance_wallet_outlined),
        ),
      ),
      OutlinedButton.icon(
        onPressed: _switchService,
        icon: const Icon(Icons.apps),
        label: const Text('Switch service'),
      ),
      OutlinedButton.icon(
        onPressed: _logout,
        icon: const Icon(Icons.logout),
        label: const Text('Log out'),
      ),
    ],
  );

  Widget _profilePicker() => Scaffold(
    appBar: AppBar(
      title: const Text('AgentApp'),
      actions: [
        IconButton(onPressed: _switchService, icon: const Icon(Icons.apps)),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Choose an agent profile',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        ..._profiles.map(
          (profile) => Card(
            child: ListTile(
              title: Text(profile['name']?.toString() ?? 'Agent profile'),
              subtitle: Text(
                'Viewing fee: ${profile['viewingServiceFee'] ?? '—'}',
              ),
              onTap: () => _loadDashboard(profile),
            ),
          ),
        ),
        FilledButton.icon(
          onPressed: _createProfile,
          icon: const Icon(Icons.add),
          label: const Text('Create agent profile'),
        ),
        TextButton(onPressed: _logout, child: const Text('Log out')),
      ],
    ),
  );

  Widget _errorPage() => Scaffold(
    appBar: AppBar(title: const Text('AgentApp')),
    body: _errorBody(),
  );
  Widget _errorBody() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_error ?? 'Something went wrong', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _profile == null
                ? _loadProfiles
                : () => _loadDashboard(_profile!),
            child: const Text('Try again'),
          ),
        ],
      ),
    ),
  );
}
