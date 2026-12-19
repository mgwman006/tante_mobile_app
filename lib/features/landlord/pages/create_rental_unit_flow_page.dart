import 'package:flutter/material.dart';
import 'package:tante/features/landlord/dialogs/create_rental_profile_dialog.dart';
import 'package:tante/features/landlord/pages/create_property_page.dart';
import 'package:tante/features/landlord/pages/create_unit_page.dart';
import 'package:tante/features/landlord/pages/landlord_units_page.dart';
import 'package:tante/features/landlord/rental_profile_utils.dart';
import 'package:tante/features/landlord/widgets/image_manager.dart';
import 'package:tante/features/landlord/widgets/rental_profile_switcher.dart';
import 'package:tante/services/session_scope.dart';
import 'package:tante/services/tante_api.dart';

class CreateRentalUnitFlowPage extends StatefulWidget {
  const CreateRentalUnitFlowPage({
    super.key,
    required this.session,
    required this.api,
    this.pickImages,
    this.initialRentalProfileId,
    this.returnToUnits = false,
  });

  final AuthSession session;
  final TanteApi api;
  final ImageFilesPicker? pickImages;
  final int? initialRentalProfileId;
  final bool returnToUnits;

  @override
  State<CreateRentalUnitFlowPage> createState() =>
      _CreateRentalUnitFlowPageState();
}

class _CreateRentalUnitFlowPageState extends State<CreateRentalUnitFlowPage> {
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _profiles = const [];
  PropertySearchPage? _propertyResults;
  List<Map<String, dynamic>> _buildings = const [];
  Map<String, dynamic>? _profile;
  Map<String, dynamic>? _property;
  Map<String, dynamic>? _building;
  Map<String, dynamic>? _createdUnit;
  String? _error;
  bool _loading = true;
  bool _loadingProperties = false;
  bool _loadingBuildings = false;
  bool _creatingBuilding = false;
  int _step = 0;
  int _searchGeneration = 0;
  int? _floorNumber;

  @override
  void initState() {
    super.initState();
    _loadProfiles();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadProfiles() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profiles = await widget.api.getRentalProfiles(widget.session);
      if (!mounted) return;
      _profiles = profiles;
      if (widget.initialRentalProfileId != null) {
        _profile = profiles
            .where(
              (profile) =>
                  rentalProfileIdFrom(profile['id']) ==
                  widget.initialRentalProfileId,
            )
            .firstOrNull;
        if (_profile == null) {
          throw const TanteApiException(
            'The selected rental profile is no longer available.',
          );
        }
      } else if (profiles.isNotEmpty) {
        _profile = profiles.first;
      }
      if (mounted) setState(() => _loading = false);
    } on TanteApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    }
  }

  Future<void> _searchProperties({int page = 0}) async {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      setState(() => _error = 'Enter a property name or location to search.');
      return;
    }
    final generation = ++_searchGeneration;
    setState(() {
      _loadingProperties = true;
      _error = null;
    });
    try {
      final results = await widget.api.searchProperties(
        query: query,
        page: page,
        token: widget.session.token,
      );
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _propertyResults = results;
        _loadingProperties = false;
      });
    } on TanteApiException catch (error) {
      if (mounted && generation == _searchGeneration) {
        setState(() {
          _error = error.message;
          _loadingProperties = false;
        });
      }
    }
  }

  void _searchChanged(String value) {
    _searchGeneration++;
    setState(() {
      _propertyResults = null;
      _loadingProperties = false;
      _error = null;
    });
  }

  void _resetLocation() {
    _searchGeneration++;
    _searchController.clear();
    _propertyResults = null;
    _property = null;
    _building = null;
    _buildings = const [];
    _floorNumber = null;
    _loadingProperties = false;
    _step = 0;
    _error = null;
  }

  Future<void> _createProfile() async {
    final profile = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) =>
          CreateRentalProfileDialog(api: widget.api, session: widget.session),
    );
    if (!mounted || profile == null) return;
    setState(() {
      _profiles = [..._profiles, profile];
      _profile = profile;
      _resetLocation();
    });
  }

  Future<void> _switchProfile() async {
    final profile = await showRentalProfileSwitcher(
      context: context,
      profiles: _profiles,
      selectedProfileId: _profile?['id'],
    );
    if (!mounted || profile == null) return;
    if (profile['__create__'] == true) {
      await _createProfile();
      return;
    }
    setState(() {
      _profile = profile;
      _resetLocation();
    });
  }

  Future<void> _createProperty() async {
    final profileId = rentalProfileIdFrom(_profile?['id']);
    if (profileId == null) {
      _showError('Select a rental profile before creating a property.');
      return;
    }
    final property = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) => CreatePropertyPage(
          api: widget.api,
          session: widget.session,
          rentalProfileId: profileId,
          pickImages: widget.pickImages,
        ),
      ),
    );
    if (!mounted || property == null) return;
    if (rentalProfileIdFrom(property['id']) == null) {
      _showError('The property service did not return a valid property ID.');
      return;
    }
    setState(() {
      _resetLocation();
      _property = property;
    });
  }

  Future<void> _selectProperty(Map<String, dynamic> property) async {
    if (rentalProfileIdFrom(property['id']) == null) {
      _showError('This property has no valid ID. Choose another property.');
      return;
    }
    setState(() {
      _property = property;
      _building = null;
      _buildings = const [];
      _floorNumber = null;
      _error = null;
    });
  }

  Future<void> _openBuildingStep() async {
    if (_property == null) {
      _showError('Choose a property to continue.');
      return;
    }
    final propertyId = rentalProfileIdFrom(_property!['id']);
    if (propertyId == null) {
      _showError('The selected property is invalid.');
      return;
    }
    setState(() {
      _loadingBuildings = true;
      _error = null;
    });
    try {
      final property = await widget.api.getPropertyDetails(
        propertyId,
        widget.session.token,
      );
      final rawBuildings = property['buildings'];
      if (rawBuildings != null &&
          (rawBuildings is! List || rawBuildings.any((item) => item is! Map))) {
        throw const TanteApiException(
          'The property service returned invalid building details.',
        );
      }
      final buildings = rawBuildings == null
          ? <Map<String, dynamic>>[]
          : <Map<String, dynamic>>[
              for (final item in rawBuildings)
                Map<String, dynamic>.from(item as Map),
            ];
      if (!mounted) return;
      setState(() {
        _property = property;
        _buildings = buildings;
        _building = null;
        _floorNumber = null;
        _step = 1;
        _loadingBuildings = false;
      });
    } on TanteApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _loadingBuildings = false;
        });
      }
    }
  }

  void _selectBuilding(Map<String, dynamic> building) {
    if (rentalProfileIdFrom(building['id']) == null) {
      _showError('This building has no valid ID. Choose another building.');
      return;
    }
    final floors = _numberOfFloors(building);
    setState(() {
      _building = building;
      _floorNumber = floors == 0 ? 0 : null;
      _error = null;
    });
  }

  Future<void> _addBuilding() async {
    if (_creatingBuilding) return;
    final formKey = GlobalKey<FormState>();
    var name = '';
    var number = _buildings.length + 1;
    var floors = 0;
    final values = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add building or block'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Building or block name',
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a building name.'
                      : null,
                  onSaved: (value) => name = value?.trim() ?? '',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: '$number',
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Number'),
                  validator: (value) {
                    final parsed = int.tryParse(value?.trim() ?? '');
                    return parsed == null || parsed < 1
                        ? 'Enter a valid building number.'
                        : null;
                  },
                  onSaved: (value) => number = int.parse(value!.trim()),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: '$floors',
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Floors above ground',
                  ),
                  validator: (value) {
                    final parsed = int.tryParse(value?.trim() ?? '');
                    return parsed == null || parsed < 0
                        ? 'Enter a valid floor count.'
                        : null;
                  },
                  onSaved: (value) => floors = int.parse(value!.trim()),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              formKey.currentState!.save();
              Navigator.pop(dialogContext, {
                'name': name,
                'number': number,
                'floors': floors,
              });
            },
            child: const Text('Add building'),
          ),
        ],
      ),
    );
    if (!mounted || values == null) return;
    final propertyId = rentalProfileIdFrom(_property?['id']);
    if (propertyId == null) {
      _showError('Choose a valid property before adding a building.');
      return;
    }
    setState(() {
      _creatingBuilding = true;
      _error = null;
    });
    try {
      final created = await widget.api.createBuilding(
        propertyId: propertyId,
        token: widget.session.token,
        name: values['name']! as String,
        number: values['number']! as int,
        numberOfFloors: values['floors']! as int,
        createdByUserId: widget.session.userId,
      );
      final refreshed = await widget.api.getPropertyDetails(
        propertyId,
        widget.session.token,
      );
      final rawBuildings = refreshed['buildings'];
      if (rawBuildings != null &&
          (rawBuildings is! List || rawBuildings.any((item) => item is! Map))) {
        throw const TanteApiException(
          'The property service returned invalid building details.',
        );
      }
      final buildings = rawBuildings == null
          ? <Map<String, dynamic>>[]
          : <Map<String, dynamic>>[
              for (final item in rawBuildings)
                Map<String, dynamic>.from(item as Map),
            ];
      if (!buildings.any((item) => item['id'] == created['id'])) {
        buildings.add(created);
      }
      if (!mounted) return;
      setState(() {
        _property = refreshed;
        _buildings = buildings;
        _building = buildings.firstWhere(
          (item) => item['id'] == created['id'],
          orElse: () => created,
        );
        _floorNumber = _numberOfFloors(_building!) == 0 ? 0 : null;
        _creatingBuilding = false;
      });
    } on TanteApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _creatingBuilding = false;
        });
      }
    }
  }

  Future<void> _openUnitStep() async {
    final building = _building;
    if (building == null) {
      _showError('Choose a building or block to continue.');
      return;
    }
    if (_numberOfFloors(building) > 0 && _floorNumber == null) {
      _showError('Select a floor before continuing.');
      return;
    }
    final buildingId = rentalProfileIdFrom(building['id']);
    final profileId = rentalProfileIdFrom(_profile?['id']);
    if (buildingId == null || profileId == null) {
      _showError('The selected rental location is invalid.');
      return;
    }
    final unit = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) => CreateUnitPage(
          api: widget.api,
          buildingId: buildingId,
          rentalProfileId: profileId,
          token: widget.session.token,
          createdByUserId: widget.session.userId,
          numberOfFloors: _numberOfFloors(building),
          initialFloorNumber: _floorNumber,
          pickImages: widget.pickImages,
        ),
      ),
    );
    if (!mounted || unit == null) return;
    setState(() {
      _createdUnit = unit;
      _step = 2;
      _error = null;
    });
  }

  void _showError(String message) {
    setState(() => _error = message);
  }

  int _numberOfFloors(Map<String, dynamic> building) {
    final value = building['numberOfFloors'];
    if (value is num) return value.toInt().clamp(0, 100);
    return int.tryParse(value?.toString() ?? '')?.clamp(0, 100) ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Add home'),
        actions: [
          IconButton(
            tooltip: 'Switch service',
            onPressed: () => showServiceSwitcher(
              context: context,
              session: widget.session,
              currentService: TanteService.manager,
            ),
            icon: const Icon(Icons.apps_rounded),
          ),
          if (_profiles.length > 1 && !widget.returnToUnits)
            IconButton(
              tooltip: 'Switch rental profile',
              onPressed: _switchProfile,
              icon: const Icon(Icons.swap_horiz_rounded),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _profile == null
          ? _errorPanel()
          : _profile == null
          ? _noProfilePanel()
          : _completedUnit()
          ? _successPanel()
          : Column(
              children: [
                _progressHeader(),
                if (_error != null) _inlineError(),
                Expanded(child: _stepContent()),
                _bottomBar(),
              ],
            ),
    );
  }

  Widget _progressHeader() {
    const titles = ['Choose property', 'Choose building', 'Unit details'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Step ${_step + 1} of 3 · ${titles[_step]}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(value: (_step + 1) / 3),
        ],
      ),
    );
  }

  Widget _stepContent() {
    if (_step == 0) return _propertyStep();
    if (_step == 1) return _buildingStep();
    return const SizedBox.shrink();
  }

  Widget _propertyStep() {
    final results = _propertyResults;
    final selectedOutsideResults =
        _property != null &&
        !(results?.items.any((item) => item['id'] == _property!['id']) ??
            false);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      children: [
        Text(
          'Choose an existing property or create a new one.',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _searchController,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            labelText: 'Search properties',
            hintText: 'Property name or location',
            prefixIcon: Icon(Icons.search_rounded),
          ),
          onChanged: _searchChanged,
          onSubmitted: (_) => _searchProperties(),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _loadingProperties ? null : _searchProperties,
          icon: const Icon(Icons.search),
          label: const Text('Search'),
        ),
        const SizedBox(height: 12),
        if (selectedOutsideResults) ...[
          const Text('Selected property'),
          _propertyTile(_property!),
          const SizedBox(height: 8),
        ],
        if (_loadingProperties)
          const Center(child: CircularProgressIndicator())
        else if (results != null && results.items.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: Text('No properties match your search.'),
            ),
          )
        else if (results != null)
          ...results.items.map(_propertyTile),
        if (results != null && results.totalPages > 1)
          Row(
            children: [
              TextButton(
                onPressed: !_loadingProperties && results.hasPrevious
                    ? () => _searchProperties(page: results.page - 1)
                    : null,
                child: const Text('Previous'),
              ),
              Expanded(
                child: Text(
                  'Page ${results.page + 1} of ${results.totalPages}',
                  textAlign: TextAlign.center,
                ),
              ),
              TextButton(
                onPressed: !_loadingProperties && results.hasNext
                    ? () => _searchProperties(page: results.page + 1)
                    : null,
                child: const Text('Next'),
              ),
            ],
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _createProperty,
          icon: const Icon(Icons.add_home_work_outlined),
          label: const Text('Create property'),
        ),
      ],
    );
  }

  Widget _propertyTile(Map<String, dynamic> property) {
    final selected = _property?['id'] == property['id'];
    return Card(
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.apartment_rounded)),
        title: Text(property['name']?.toString() ?? 'Property'),
        subtitle: Text(_propertyAddress(property)),
        trailing: selected
            ? const Icon(Icons.check_circle, color: Colors.green)
            : const Icon(Icons.chevron_right),
        selected: selected,
        onTap: () => _selectProperty(property),
      ),
    );
  }

  Widget _buildingStep() {
    final loading = _loadingBuildings;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      children: [
        Text(
          _property?['name']?.toString() ?? 'Selected property',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        const Text('Choose or add a building or block for this home.'),
        const SizedBox(height: 14),
        if (loading)
          const Center(child: CircularProgressIndicator())
        else if (_buildings.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: Text(
                'There are no buildings yet. Add a block to continue.',
              ),
            ),
          )
        else
          ..._buildings.map((building) {
            final selected = _building?['id'] == building['id'];
            return Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.domain_rounded)),
                title: Text(building['name']?.toString() ?? 'Building'),
                subtitle: Text(
                  _numberOfFloors(building) == 0
                      ? 'Ground floor only'
                      : '${_numberOfFloors(building)} floor(s) above ground',
                ),
                trailing: selected
                    ? const Icon(Icons.check_circle, color: Colors.green)
                    : const Icon(Icons.chevron_right),
                onTap: () => _selectBuilding(building),
              ),
            );
          }),
        OutlinedButton.icon(
          onPressed: loading || _creatingBuilding ? null : _addBuilding,
          icon: _creatingBuilding
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.add_rounded),
          label: const Text('Add building or block'),
        ),
        if (_building != null && _numberOfFloors(_building!) > 0) ...[
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            key: ValueKey('wizard-floor-${_building!['id']}'),
            initialValue: _floorNumber,
            decoration: const InputDecoration(
              labelText: 'Select floor',
              helperText: 'Choose the floor where this rental unit is located.',
            ),
            items: List.generate(
              _numberOfFloors(_building!) + 1,
              (floor) => DropdownMenuItem(
                value: floor,
                child: Text(floor == 0 ? 'Ground floor' : 'Floor $floor'),
              ),
            ),
            onChanged: (value) => setState(() {
              _floorNumber = value;
              _error = null;
            }),
          ),
        ],
      ],
    );
  }

  Widget _bottomBar() {
    if (_step == 2) return const SizedBox.shrink();
    final canContinue =
        !_loadingProperties &&
        !_loadingBuildings &&
        (_step == 0
            ? _property != null
            : _building != null &&
                  (_numberOfFloors(_building!) == 0 || _floorNumber != null));
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Row(
        children: [
          if (_step > 0) ...[
            OutlinedButton(
              onPressed: () => setState(() {
                _step = 0;
                _error = null;
              }),
              child: const Text('Back'),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: FilledButton(
              onPressed: !canContinue
                  ? null
                  : _step == 0
                  ? _openBuildingStep
                  : _openUnitStep,
              child: const Text('Continue'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _noProfilePanel() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.business_outlined, size: 44),
            const SizedBox(height: 12),
            const Text(
              'Create a rental profile to get started.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _createProfile,
              child: const Text('Create rental profile'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorPanel() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: _loadProfiles, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }

  Widget _inlineError() {
    return Material(
      color: Theme.of(context).colorScheme.errorContainer,
      child: ListTile(
        leading: const Icon(Icons.error_outline),
        title: Text(_error!),
        trailing: IconButton(
          tooltip: 'Dismiss',
          onPressed: () => setState(() => _error = null),
          icon: const Icon(Icons.close),
        ),
      ),
    );
  }

  bool _completedUnit() => _createdUnit != null;

  Widget _successPanel() {
    final unitNumber = _createdUnit?['unitNumber']?.toString() ?? 'Your home';
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircleAvatar(
              radius: 34,
              child: Icon(Icons.check_rounded, size: 40),
            ),
            const SizedBox(height: 16),
            Text(
              'Home added',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              'Unit $unitNumber is ready in '
              '${_property?['name'] ?? 'your property'}.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () {
                if (widget.returnToUnits) {
                  Navigator.of(context).pop(true);
                  return;
                }
                final profileId = rentalProfileIdFrom(_profile?['id']);
                if (profileId == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('The selected rental profile is invalid.'),
                    ),
                  );
                  return;
                }
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute<void>(
                    builder: (_) => LandlordUnitsPage(
                      api: widget.api,
                      session: widget.session,
                      rentalProfileId: profileId,
                      profileName:
                          _profile?['name']?.toString() ?? 'Rental profile',
                      pickImages: widget.pickImages,
                    ),
                  ),
                );
              },
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }

  String _propertyAddress(Map<String, dynamic> property) {
    final location = property['location'];
    final address = location is Map ? location['address'] : null;
    if (address is String && address.trim().isNotEmpty) return address;
    if (address is Map) {
      final parts =
          [
                address['houseNumber'],
                address['streetName'],
                address['ward'],
                address['city'],
                address['region'],
              ]
              .whereType<Object>()
              .map((part) => part.toString().trim())
              .where((part) => part.isNotEmpty);
      final value = parts.join(', ');
      if (value.isNotEmpty) return value;
    }
    return location is Map && location['name'] != null
        ? location['name'].toString()
        : 'Address not provided';
  }
}
