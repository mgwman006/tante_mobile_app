import 'package:flutter/material.dart';
import 'package:tante/services/session_scope.dart';
import 'package:tante/services/tante_api.dart';

import 'dialogs/create_rental_profile_dialog.dart';
import 'pages/landlord_account_page.dart';
import 'pages/create_property_page.dart';
import 'pages/landlord_leases_page.dart';
import 'pages/landlord_overview_page.dart';
import 'pages/landlord_units_page.dart';
import 'pages/landlord_viewings_page.dart';
import 'pages/property_details_page.dart';
import 'pages/landlord_properties_page.dart';
import 'pages/rental_profile_picker_page.dart';
import 'pages/rental_profile_details_page.dart';
import 'rental_profile_utils.dart';
import 'widgets/rental_profile_switcher.dart';

class LandlordHomePage extends StatefulWidget {
  const LandlordHomePage({super.key, required this.session, this.api});

  final AuthSession session;
  final TanteApi? api;

  @override
  State<LandlordHomePage> createState() => _LandlordHomePageState();
}

class _LandlordHomePageState extends State<LandlordHomePage> {
  late final TanteApi _api = widget.api ?? TanteApi();
  List<Map<String, dynamic>> _profiles = const [];
  List<Map<String, dynamic>> _properties = const [];
  List<Map<String, dynamic>> _leases = const [];
  int _viewingCount = 0;
  String? _viewingCountError;
  int? _unitCount;
  String? _unitCountError;
  int _unitCountGeneration = 0;
  Map<String, dynamic>? _selectedProfile;
  bool _loadingProfiles = true;
  bool _loadingDashboard = false;
  String? _error;
  int _tab = 0;
  final List<int> _tabHistory = [0];

  void _navigateToTab(int index) {
    if (index == _tab) return;
    setState(() {
      _tab = index;
      _tabHistory.add(index);
    });
  }

  void _goBack() {
    if (_tabHistory.length < 2) return;
    setState(() {
      _tabHistory.removeLast();
      _tab = _tabHistory.last;
    });
  }

  @override
  void initState() {
    super.initState();
    _loadProfiles();
  }

  Future<void> _loadProfiles() async {
    setState(() {
      _loadingProfiles = true;
      _error = null;
    });
    try {
      final profiles = await _api.getOwnerProfiles(widget.session);
      if (!mounted) return;
      final selectedId = _selectedProfile?['id']?.toString();
      final selected = profiles
          .where((profile) => profile['id']?.toString() == selectedId)
          .firstOrNull;
      setState(() {
        _profiles = profiles;
        _selectedProfile = selected;
        _loadingProfiles = false;
      });
      if (selected != null) await _loadProfileDashboard(selected);
    } on TanteApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _loadingProfiles = false;
        });
      }
    }
  }

  Future<void> _loadProfileDashboard(Map<String, dynamic> profile) async {
    final id = rentalProfileIdFrom(profile['id']);
    if (id == null) return;
    setState(() {
      _selectedProfile = profile;
      _viewingCount = 0;
      _viewingCountError = null;
      _unitCount = null;
      _unitCountError = null;
      _unitCountGeneration++;
      _loadingDashboard = true;
      _error = null;
    });
    try {
      final properties = await _api.getPropertiesByOwnerId(
        id,
        widget.session.token,
      );
      final leases = await _api.getLandlordLeases(id, widget.session.token);
      var viewingCount = 0;
      String? viewingCountError;
      try {
        final viewings = await _api.getViewingBookings(
          id,
          widget.session.token,
        );
        viewingCount = viewings.length;
      } on TanteApiException catch (error) {
        viewingCountError = error.message;
      }
      if (!mounted) return;
      setState(() {
        _properties = properties;
        _leases = leases;
        _viewingCount = viewingCount;
        _viewingCountError = viewingCountError;
        _loadingDashboard = false;
        _tab = 0;
        _tabHistory
          ..clear()
          ..add(0);
      });
      _refreshUnitCount(id);
    } on TanteApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _loadingDashboard = false;
        });
      }
    }
  }

  Future<void> _refreshUnitCount(int profileId) async {
    final generation = ++_unitCountGeneration;
    setState(() {
      _unitCount = null;
      _unitCountError = null;
    });
    try {
      final units = await _api.getUnitsByOwnerId(
        profileId,
        widget.session.token,
      );
      if (!mounted || generation != _unitCountGeneration) return;
      setState(() => _unitCount = units.length);
    } on TanteApiException catch (error) {
      if (!mounted || generation != _unitCountGeneration) return;
      setState(() => _unitCountError = error.message);
    }
  }

  Future<void> _refreshViewingCount(int profileId) async {
    setState(() => _viewingCountError = null);
    try {
      final bookings = await _api.getViewingBookings(
        profileId,
        widget.session.token,
      );
      if (mounted &&
          rentalProfileIdFrom(_selectedProfile?['id']) == profileId) {
        setState(() {
          _viewingCount = bookings.length;
          _viewingCountError = null;
        });
      }
    } on TanteApiException catch (error) {
      if (mounted) setState(() => _viewingCountError = error.message);
    }
  }

  Future<void> _openUnits(int profileId, String profileName) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => LandlordUnitsPage(
          api: _api,
          session: widget.session,
          rentalProfileId: profileId,
          roleAware: true,
          profileName: profileName,
        ),
      ),
    );
    if (mounted && rentalProfileIdFrom(_selectedProfile?['id']) == profileId) {
      await _refreshUnitCount(profileId);
    }
  }

  Future<void> _openProfileDetails(int profileId) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => RentalProfileDetailsPage(
          api: _api,
          session: widget.session,
          profileId: profileId,
          onProfileUpdated: (profile) {
            if (!mounted) return;
            setState(() {
              _profiles = _profiles.map((item) {
                return rentalProfileIdFrom(item['id']) == profileId
                    ? _mergeProfile(item, profile)
                    : item;
              }).toList();
              if (rentalProfileIdFrom(_selectedProfile?['id']) == profileId) {
                _selectedProfile = _mergeProfile(_selectedProfile!, profile);
              }
            });
          },
        ),
      ),
    );
  }

  Map<String, dynamic> _mergeProfile(
    Map<String, dynamic> previous,
    Map<String, dynamic> fresh,
  ) {
    final merged = {...previous, ...fresh};
    if (fresh.containsKey('organizationId') &&
        previous['organizationId'] != fresh['organizationId'] &&
        !fresh.containsKey('organizationName')) {
      merged.remove('organizationName');
    }
    return merged;
  }

  Future<void> _createProfile() async {
    final profile = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) =>
          CreateRentalProfileDialog(api: _api, session: widget.session),
    );
    if (!mounted || profile == null) return;
    setState(() {
      _profiles = [..._profiles, profile];
      _error = null;
    });
    await _loadProfileDashboard(profile);
  }

  Future<void> _addProperty() async {
    final rentalProfileId = rentalProfileIdFrom(_selectedProfile?['id']);
    if (rentalProfileId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select a rental profile first.')),
      );
      return;
    }
    final property = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (context) => CreatePropertyPage(
          api: _api,
          session: widget.session,
          rentalProfileId: rentalProfileId,
        ),
      ),
    );
    if (!mounted || property == null) return;
    setState(() => _properties = [..._properties, property]);
  }

  Future<void> _openProperty(Map<String, dynamic> property) async {
    final propertyId = rentalProfileIdFrom(property['id']);
    final rentalProfileId = rentalProfileIdFrom(_selectedProfile?['id']);
    if (propertyId == null || rentalProfileId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('The property or rental profile is invalid.'),
        ),
      );
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => PropertyDetailsPage(
          propertyId: propertyId,
          rentalProfileId: rentalProfileId,
          api: _api,
          token: widget.session.token,
          createdByUserId: widget.session.userId,
        ),
      ),
    );
    if (mounted &&
        rentalProfileIdFrom(_selectedProfile?['id']) == rentalProfileId) {
      await _refreshUnitCount(rentalProfileId);
    }
  }

  Future<void> _switchProfile() async {
    final profile = await showRentalProfileSwitcher(
      context: context,
      profiles: _profiles,
      selectedProfileId: _selectedProfile?['id'],
    );
    if (!mounted || profile == null) return;
    if (profile['__create__'] == true) {
      await _createProfile();
    } else {
      await _loadProfileDashboard(profile);
    }
  }

  void _logOut() {
    SessionScope.maybeOf(context)?.clear();
    Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
  }

  void _openServiceSwitcher() {
    showServiceSwitcher(
      context: context,
      session: widget.session,
      currentService: TanteService.owner,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingProfiles) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null && _selectedProfile == null) return _errorState();
    if (_selectedProfile == null) return _profilePicker();

    final profile = _selectedProfile!;
    final selectedRentalProfileId = rentalProfileIdFrom(profile['id']);
    if (selectedRentalProfileId == null) return _profilePicker();
    final pages = [
      LandlordOverviewPage(
        profileName: profile['name']?.toString() ?? 'your rental profile',
        propertyCount: _properties.length,
        unitCount: _unitCount,
        leaseCount: _leases.length,
        viewingCount: _viewingCount,
        viewingCountError: _viewingCountError,
        onOpenProperties: () => _navigateToTab(1),
        onOpenUnits: () => _openUnits(
          selectedRentalProfileId,
          profile['name']?.toString() ?? 'Rental profile',
        ),
        onOpenLeases: () => _navigateToTab(2),
        onOpenViewings: () => _navigateToTab(3),
        api: _api,
        rentalProfileId: selectedRentalProfileId,
        token: widget.session.token,
        unitCountError: _unitCountError,
        onRetryUnitCount: () => _refreshUnitCount(selectedRentalProfileId),
        onRetryViewings: () => _refreshViewingCount(selectedRentalProfileId),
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
        rentalProfileId: selectedRentalProfileId,
        payerUserId: widget.session.userId,
        onLeaseCreated: (lease) {
          if (mounted) setState(() => _leases = [..._leases, lease]);
        },
      ),
      LandlordViewingsPage(
        api: _api,
        rentalProfileId: selectedRentalProfileId,
        rentalProfileName: profile['name']?.toString() ?? 'Rental profile',
        token: widget.session.token,
        onBookingsLoaded: (count) {
          if (rentalProfileIdFrom(_selectedProfile?['id']) ==
              selectedRentalProfileId) {
            setState(() => _viewingCount = count);
          }
        },
      ),
      LandlordAccountPage(
        profile: profile,
        fallbackPhoneNumber: widget.session.phoneNumber,
        onOpenProfileDetails: () =>
            _openProfileDetails(selectedRentalProfileId),
        onSwitchProfile: _switchProfile,
        onSwitchService: _openServiceSwitcher,
        onLogout: _logOut,
      ),
    ];

    return PopScope<Object?>(
      canPop: _tabHistory.length <= 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goBack();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: _tabHistory.length > 1
              ? IconButton(
                  tooltip: 'Back',
                  onPressed: _goBack,
                  icon: const Icon(Icons.arrow_back),
                )
              : null,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'OwnerApp',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  letterSpacing: .5,
                ),
              ),
              Text(
                profile['name']?.toString() ?? 'Rental profile',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Switch service',
              onPressed: _openServiceSwitcher,
              icon: const Icon(Icons.apps_rounded),
            ),
            IconButton(
              tooltip: 'Switch rental profile',
              onPressed: _switchProfile,
              icon: const Icon(Icons.swap_horiz_rounded),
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
            ? _errorState()
            : IndexedStack(index: _tab, children: pages),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _navigateToTab,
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
              icon: Icon(Icons.event_available_outlined),
              label: 'Viewings',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              label: 'Account',
            ),
          ],
        ),
      ),
    );
  }

  Widget _profilePicker() => RentalProfilePickerPage(
    profiles: _profiles,
    onSelectProfile: _loadProfileDashboard,
    onCreateProfile: _createProfile,
    onSwitchService: _openServiceSwitcher,
    onLogout: _logOut,
  );

  Widget _errorState() => Scaffold(
    appBar: AppBar(title: const Text('tante')),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              size: 44,
              color: Color(0xFF3E5674),
            ),
            const SizedBox(height: 12),
            Text(
              _error ?? 'Something went wrong.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _selectedProfile == null
                  ? _loadProfiles
                  : () => _loadProfileDashboard(_selectedProfile!),
              child: const Text('Try again'),
            ),
            if (_selectedProfile != null)
              TextButton(
                onPressed: () => setState(() {
                  _selectedProfile = null;
                  _error = null;
                }),
                child: const Text('Choose another profile'),
              ),
          ],
        ),
      ),
    ),
  );
}
