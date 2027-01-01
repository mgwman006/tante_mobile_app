import 'package:flutter/material.dart';

import 'package:tante/features/landlord/pages/create_property_page.dart';
import 'package:tante/features/landlord/pages/create_lease_page.dart';
import 'package:tante/features/landlord/pages/create_rental_unit_flow_page.dart';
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
  String? _error;
  int _tab = 0;
  int _generation = 0;
  int _profileRequest = 0;
  int _summaryRevision = 0;
  final Map<String, int> _requests = {};
  final Set<String> _loadingSections = {};
  final Map<String, String> _sectionErrors = {};

  @override
  void initState() {
    super.initState();
    _loadProfiles();
  }

  Future<void> _loadProfiles() async {
    final request = ++_profileRequest;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profiles = await _api.getAgentProfiles(widget.session);
      if (!mounted || request != _profileRequest) return;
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
      if (mounted && request == _profileRequest) {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    }
  }

  Future<void> _refresh() async {
    final request = ++_profileRequest;
    final profile = _profile;
    if (profile == null) return _loadProfiles();
    setState(() => _summaryRevision++);
    final dashboard = _loadDashboard(profile);
    final generation = _generation;
    try {
      final profiles = await _api.getAgentProfiles(widget.session);
      if (!mounted || request != _profileRequest || generation != _generation) {
        return;
      }
      final selected = profiles
          .where(
            (item) => item['id']?.toString() == _profile?['id']?.toString(),
          )
          .firstOrNull;
      final removed = _profile != null && selected == null;
      if (removed) ++_generation;
      setState(() {
        _profiles = profiles;
        if (_profile != null) _profile = selected;
      });
      if (removed) {
        _showMessage('The selected agent profile is no longer available.');
      }
    } on TanteApiException catch (error) {
      if (mounted && request == _profileRequest && generation == _generation) {
        _showMessage('Could not refresh agent profiles: ${error.message}');
      }
    } finally {
      await dashboard;
    }
  }

  Future<void> _loadDashboard(Map<String, dynamic> profile) async {
    final id = int.tryParse(profile['id']?.toString() ?? '');
    if (id == null || id <= 0) return;
    final changed = _profile?['id']?.toString() != id.toString();
    ++_generation;
    setState(() {
      _profile = profile;
      if (changed) {
        _properties = [];
        _units = [];
        _leases = [];
        _viewings = [];
        _applications = [];
        _virtualAccount = null;
        _tab = 0;
      }
    });
    await Future.wait([
      for (final section in [
        'properties',
        'units',
        'leases',
        'viewings',
        'applications',
      ])
        _loadSection(section),
      _loadInvitations(),
    ]);
  }

  Future<void> _loadSection(String section) async {
    final id = int.tryParse(_profile?['id']?.toString() ?? '');
    if (id == null) return;
    final generation = _generation;
    final request = (_requests[section] ?? 0) + 1;
    _requests[section] = request;
    setState(() {
      _loadingSections.add(section);
      _sectionErrors.remove(section);
    });
    try {
      final values = await switch (section) {
        'properties' => _api.getAgentWorkspaceProperties(
          id,
          widget.session.token,
        ),
        'units' => _api.getAgentWorkspaceUnits(id, widget.session.token),
        'leases' => _api.getLeasesByRentalProfile(id, widget.session.token),
        'viewings' => _api.getViewingBookings(id, widget.session.token),
        'applications' => _api.getLeaseApplicationsByRentalProfile(
          id,
          widget.session.token,
        ),
        _ => throw StateError('Unknown dashboard section'),
      };
      if (!mounted ||
          generation != _generation ||
          _requests[section] != request) {
        return;
      }
      setState(() {
        switch (section) {
          case 'properties':
            _properties = values;
          case 'units':
            _units = values;
          case 'leases':
            _leases = values;
          case 'viewings':
            _viewings = values;
          case 'applications':
            _applications = values;
        }
        _loadingSections.remove(section);
      });
    } on TanteApiException catch (error) {
      if (mounted &&
          generation == _generation &&
          _requests[section] == request) {
        setState(() {
          _sectionErrors[section] = error.message;
          _loadingSections.remove(section);
        });
      }
    }
  }

  Future<void> _loadInvitations() async {
    final generation = _generation;
    final request = (_requests['invitations'] ?? 0) + 1;
    _requests['invitations'] = request;
    setState(() {
      _invitationError = null;
    });
    try {
      final invitations = await _api.getTenantInvitations(
        widget.session.phoneNumber,
        widget.session.token,
      );
      if (mounted &&
          generation == _generation &&
          _requests['invitations'] == request) {
        setState(() => _invitations = invitations);
      }
    } on TanteApiException catch (error) {
      if (mounted &&
          generation == _generation &&
          _requests['invitations'] == request) {
        setState(() => _invitationError = error.message);
      }
    }
  }

  Future<void> _refreshViewings() async {
    await _loadSection('viewings');
  }

  Future<void> _refreshLeases() async {
    if (!mounted) return;
    setState(() => _summaryRevision++);
    await _loadSection('leases');
  }

  Future<void> _switchAgentProfile() async {
    if (_profiles.length <= 1) {
      ++_generation;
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
    final generation = _generation;
    final property = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => CreatePropertyPage(
          api: _api,
          session: sessionWithRole(widget.session, 'Agent'),
          rentalProfileId: id,
        ),
      ),
    );
    if (property != null && mounted && generation == _generation) {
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
          isAgent: true,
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

  Future<void> _addUnit(int profileId) async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CreateRentalUnitFlowPage(
          api: _api,
          session: sessionWithRole(widget.session, 'Agent'),
          initialRentalProfileId: profileId,
          returnToUnits: true,
          onPropertyCreated: _propertyCreated,
          onUnitCreated: _unitCreated,
        ),
      ),
    );
  }

  void _propertyCreated(int profileId) {
    if (mounted && _profile?['id']?.toString() == '$profileId') {
      _loadSection('properties');
    }
  }

  void _unitCreated(int profileId) {
    if (mounted && _profile?['id']?.toString() == '$profileId') {
      _loadSection('units');
    }
  }

  Future<void> _createLease(int profileId) async {
    final generation = _generation;
    final lease = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => CreateLeasePage(
          api: _api,
          rentalProfileId: profileId,
          token: widget.session.token,
        ),
      ),
    );
    if (mounted && generation == _generation && lease != null) {
      await _refreshLeases();
    }
  }

  Widget _sectionPage(String section, Widget child) {
    if (_loadingSections.contains(section)) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _sectionErrors[section];
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(error, textAlign: TextAlign.center),
              TextButton(
                onPressed: () => _loadSection(section),
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }
    return child;
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null && _profile == null) return _errorPage();
    if (_profile == null) return _profilePicker();
    final profileId = int.tryParse(_profile!['id']?.toString() ?? '');
    if (profileId == null) return _profilePicker();
    final overview = AgentOverviewPage(
      key: ValueKey('overview-$profileId'),
      api: _api,
      session: widget.session,
      agentProfileId: profileId,
      profileName: _profile!['name']?.toString() ?? 'Agent profile',
      properties: _properties,
      units: _units,
      leases: _leases,
      viewings: _viewings,
      applications: _applications,
      loading: _loadingSections,
      errors: _sectionErrors,
      summaryRevision: _summaryRevision,
      onRetry: _loadSection,
      onAddUnit: () => _addUnit(profileId),
      onCreateLease: () => _createLease(profileId),
      onProfile: () => setState(() => _tab = 7),
      onProperties: () => setState(() => _tab = 4),
      onUnits: () => setState(() => _tab = 1),
      onLeases: () => setState(() => _tab = 5),
      onViewings: () => setState(() => _tab = 2),
      onApplications: () => setState(() => _tab = 3),
    );
    final page = switch (_tab) {
      0 => const SizedBox.shrink(),
      1 => LandlordUnitsPage(
        key: ValueKey('units-$profileId-$_generation'),
        api: _api,
        session: widget.session,
        rentalProfileId: profileId,
        roleAware: true,
        isAgent: true,
        embedded: true,
        onUnitsChanged: () => _unitCreated(profileId),
        onPropertyCreated: _propertyCreated,
        profileName: _profile!['name']?.toString() ?? 'Agent profile',
      ),
      4 => _sectionPage(
        'properties',
        LandlordPropertiesPage(
          properties: _properties,
          onAddProperty: _addProperty,
          onOpenProperty: _openProperty,
        ),
      ),
      5 => _sectionPage(
        'leases',
        LandlordLeasesPage(
          leases: _leases,
          api: _api,
          token: widget.session.token,
          rentalProfileId: profileId,
          payerUserId: widget.session.userId,
          onLeaseChanged: () {
            if (mounted && _profile?['id']?.toString() == '$profileId') {
              _refreshLeases();
            }
          },
          onLeaseCreated: (lease) {
            setState(() {
              _leases = [..._leases, lease];
              _summaryRevision++;
            });
          },
        ),
      ),
      2 => LandlordViewingsPage(
        key: ValueKey('viewings-$profileId-$_generation'),
        api: _api,
        rentalProfileId: profileId,
        rentalProfileName: _profile!['name']?.toString() ?? 'Agent profile',
        token: widget.session.token,
        onBookingsLoaded: (_) => _refreshViewings(),
      ),
      3 => AgentApplicationsPage(
        key: ValueKey('applications-$profileId-$_generation'),
        api: _api,
        rentalProfileId: profileId,
        token: widget.session.token,
        onApplicationsChanged: (applications) =>
            setState(() => _applications = applications),
      ),
      6 => AgentInvitationsPage(
        key: ValueKey('invitations-$profileId'),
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
      _ => _account(),
    };
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _tab != 0) setState(() => _tab = 0);
      },
      child: Scaffold(
        appBar: AppBar(
          leading: Builder(
            builder: (context) => IconButton(
              tooltip: 'Menu',
              icon: const Icon(Icons.menu),
              onPressed: () => Scaffold.of(context).openDrawer(),
            ),
          ),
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
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Switch service',
              onPressed: _switchService,
              icon: const Icon(Icons.apps_rounded),
            ),
          ],
        ),
        drawer: Drawer(
          child: SafeArea(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  const DrawerHeader(child: Text('AgentApp')),
                  for (final entry in <(String, IconData, int)>[
                    ('Dashboard', Icons.dashboard_outlined, 0),
                    ('Agent Profile', Icons.person_outline, 7),
                    ('Rental Units', Icons.home_work_outlined, 1),
                    ('Properties', Icons.apartment_outlined, 4),
                    ('Viewing Bookings', Icons.event_outlined, 2),
                    ('Lease Applications', Icons.assignment_outlined, 3),
                    ('Leases', Icons.description_outlined, 5),
                    ('Invitations', Icons.mark_email_unread_outlined, 6),
                    ('Account', Icons.account_circle_outlined, 7),
                  ])
                    ListTile(
                      leading: Icon(entry.$2),
                      title: Text(entry.$1),
                      onTap: () {
                        Navigator.pop(context);
                        setState(() => _tab = entry.$3);
                      },
                    ),
                  ListTile(
                    leading: const Icon(Icons.switch_account_outlined),
                    title: const Text('Switch agent profile'),
                    onTap: () {
                      Navigator.pop(context);
                      _switchAgentProfile();
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.refresh),
                    title: const Text('Refresh'),
                    onTap: () {
                      Navigator.pop(context);
                      _refresh();
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.logout),
                    title: const Text('Log out'),
                    onTap: () {
                      Navigator.pop(context);
                      _logout();
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
        body: Stack(
          children: [
            Offstage(offstage: _tab != 0, child: overview),
            if (_tab != 0) page,
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab < 4 ? _tab : 0,
          onDestinationSelected: (index) => setState(() => _tab = index),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.grid_view_rounded),
              label: 'Overview',
            ),
            NavigationDestination(
              icon: Icon(Icons.home_work_outlined),
              label: 'Rental Units',
            ),
            NavigationDestination(
              icon: Icon(Icons.event_outlined),
              label: 'Viewings',
            ),
            NavigationDestination(
              icon: Icon(Icons.assignment_outlined),
              label: 'Lease Applications',
            ),
          ],
        ),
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
