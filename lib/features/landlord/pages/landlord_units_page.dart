import 'package:flutter/material.dart';
import 'package:tante/services/session_scope.dart';
import 'package:tante/services/tante_api.dart';

import '../widgets/image_manager.dart';
import '../widgets/unit_share_dialog.dart';
import 'create_rental_unit_flow_page.dart';

class LandlordUnitsPage extends StatefulWidget {
  const LandlordUnitsPage({
    super.key,
    required this.api,
    required this.session,
    required this.rentalProfileId,
    required this.profileName,
    this.pickImages,
    this.listingAppBaseUrl = listingAppUrl,
    this.roleAware = false,
    this.isAgent,
    this.embedded = false,
    this.onUnitsChanged,
    this.onPropertyCreated,
  });

  final TanteApi api;
  final AuthSession session;
  final int rentalProfileId;
  final String profileName;
  final ImageFilesPicker? pickImages;
  final String listingAppBaseUrl;
  final bool roleAware;
  final bool? isAgent;
  final bool embedded;
  final VoidCallback? onUnitsChanged;
  final ValueChanged<int>? onPropertyCreated;

  @override
  State<LandlordUnitsPage> createState() => _LandlordUnitsPageState();
}

class _LandlordUnitsPageState extends State<LandlordUnitsPage> {
  bool get _isAgent =>
      widget.isAgent ?? widget.session.role.toLowerCase() == 'agent';
  List<Map<String, dynamic>> _units = [];
  final Set<int> _updating = {};
  String _search = '';
  String? _error;
  bool _loading = true;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant LandlordUnitsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rentalProfileId != widget.rentalProfileId ||
        oldWidget.session.token != widget.session.token ||
        oldWidget.api != widget.api ||
        oldWidget.isAgent != widget.isAgent ||
        oldWidget.roleAware != widget.roleAware ||
        oldWidget.session.role != widget.session.role) {
      _units = [];
      _updating.clear();
      _load();
    }
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final units = _isAgent
          ? await widget.api.getAgentWorkspaceUnits(
              widget.rentalProfileId,
              widget.session.token,
            )
          : widget.roleAware
          ? await widget.api.getUnitsByOwnerId(
              widget.rentalProfileId,
              widget.session.token,
            )
          : await widget.api.getRentalProfileUnits(
              widget.rentalProfileId,
              widget.session.token,
            );
      if (!mounted || generation != _generation) return;
      setState(() {
        _units = units;
        _loading = false;
      });
    } on TanteApiException catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  Future<void> _addUnit() async {
    final generation = _generation;
    var changed = false;
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CreateRentalUnitFlowPage(
          api: widget.api,
          session:
              widget.session.role.toLowerCase() ==
                  (_isAgent ? 'agent' : 'landlord')
              ? widget.session
              : sessionWithRole(
                  widget.session,
                  _isAgent ? 'Agent' : 'Landlord',
                ),
          initialRentalProfileId: widget.rentalProfileId,
          returnToUnits: true,
          pickImages: widget.pickImages,
          onPropertyCreated: widget.onPropertyCreated,
          onUnitCreated: (profileId) {
            if (mounted &&
                generation == _generation &&
                profileId == widget.rentalProfileId) {
              changed = true;
              widget.onUnitsChanged?.call();
            }
          },
        ),
      ),
    );
    if (created == true && !changed && mounted && generation == _generation) {
      changed = true;
      widget.onUnitsChanged?.call();
    }
    if (mounted && generation == _generation && changed) {
      await _load();
    }
  }

  Future<void> _advertise(Map<String, dynamic> unit) async {
    final id = _id(unit['id']);
    if (id == null || _updating.contains(id)) return;
    final generation = _generation;
    setState(() => _updating.add(id));
    try {
      final listed = await widget.api.advertiseUnit(
        unitId: id,
        token: widget.session.token,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _units = _units.map((item) {
          return _id(item['id']) == id ? {...item, 'isListed': listed} : item;
        }).toList();
      });
      widget.onUnitsChanged?.call();
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            listed ? 'Unit is now advertised.' : 'Unit was not advertised.',
          ),
        ),
      );
    } on TanteApiException catch (error) {
      if (!mounted || generation != _generation) return;
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _updating.remove(id));
      }
    }
  }

  Future<void> _manageImages(Map<String, dynamic> unit) async {
    final id = _id(unit['id']);
    if (id == null) return;
    final generation = _generation;
    final api = widget.api;
    final session = widget.session;
    await showDialog<void>(
      context: context,
      builder: (_) => ImageManagerDialog(
        title: 'Unit ${unit['unitNumber']} images',
        images: _images(unit),
        pickImages: widget.pickImages,
        onUpload: (file) => api.uploadUnitImage(
          unitId: id,
          bytes: file.bytes,
          fileName: file.name,
          contentType: file.mimeType,
          createdByUserId: session.userId,
          token: session.token,
        ),
        onDelete: (imageId) => api.deleteUnitImage(
          unitId: id,
          imageId: imageId,
          token: session.token,
        ),
        onImagesChanged: (images) {
          if (!mounted || generation != _generation) return;
          setState(() {
            _units = _units.map((item) {
              return _id(item['id']) == id ? {...item, 'images': images} : item;
            }).toList();
          });
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.trim().toLowerCase();
    final filtered = _units.where((unit) {
      return [
        unit['unitNumber']?.toString() ?? '',
        unit['propertyName']?.toString() ?? '',
        _formatType(unit['type']),
        _address(unit),
      ].any((value) => value.toLowerCase().contains(query));
    }).toList();

    return Scaffold(
      appBar: widget.embedded
          ? null
          : AppBar(
              title: const Text('Rental units'),
              actions: [
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: _loading || _updating.isNotEmpty ? null : _load,
                  icon: _loading
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded),
                ),
                IconButton(
                  tooltip: 'Switch service',
                  onPressed: () => showServiceSwitcher(
                    context: context,
                    session: widget.session,
                    currentService: TanteService.owner,
                  ),
                  icon: const Icon(Icons.apps_rounded),
                ),
              ],
            ),
      body: RefreshIndicator(
        onRefresh: () => _updating.isEmpty ? _load() : Future.value(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: [
            if (widget.embedded) ...[
              Text(
                'Rental units',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 16),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: _updating.isNotEmpty ? null : _addUnit,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  visualDensity: VisualDensity.compact,
                  textStyle: const TextStyle(fontSize: 13),
                ),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add rental unit'),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              decoration: const InputDecoration(
                labelText: 'Search units',
                hintText: 'Unit, property, type, or location',
                prefixIcon: Icon(Icons.search, size: 20),
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                border: OutlineInputBorder(),
              ),
              onChanged: (value) => setState(() => _search = value),
            ),
            const SizedBox(height: 20),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else if (_error != null)
              Column(
                children: [
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  OutlinedButton(onPressed: _load, child: const Text('Retry')),
                ],
              )
            else if (_units.isEmpty)
              const Center(
                child: Text('You have not added any rental units yet.'),
              )
            else if (filtered.isEmpty)
              const Center(child: Text('No rental units match your search.'))
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 1000
                      ? 3
                      : constraints.maxWidth >= 600
                      ? 2
                      : 1;
                  final width =
                      (constraints.maxWidth - 16 * (columns - 1)) / columns;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: filtered
                        .map(
                          (unit) => SizedBox(width: width, child: _card(unit)),
                        )
                        .toList(),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _card(Map<String, dynamic> unit) {
    final images = _images(unit);
    final validImages = images.where((image) => imageUrlFromMap(image) != null);
    final primary = validImages.where((image) => image['primaryImage'] == true);
    final cover = primary.isNotEmpty
        ? imageUrlFromMap(primary.first)
        : validImages.isNotEmpty
        ? imageUrlFromMap(validImages.first)
        : null;
    final id = _id(unit['id']);
    final shareUrl = id == null
        ? null
        : unitListingUrl(id, baseUrl: widget.listingAppBaseUrl);
    final status = unit['status']?.toString() ?? 'Unknown';
    final statusColor = status == 'AVAILABLE'
        ? Colors.green.shade700
        : status == 'OCCUPIED'
        ? Colors.red.shade700
        : Colors.orange.shade800;
    final size = num.tryParse(unit['roomSize']?.toString() ?? '');
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              SizedBox(
                height: 180,
                width: double.infinity,
                child: cover == null
                    ? _imagePlaceholder()
                    : Image.network(
                        cover,
                        fit: BoxFit.cover,
                        semanticLabel: 'Unit ${unit['unitNumber']}',
                        errorBuilder: (_, _, _) => _imagePlaceholder(),
                      ),
              ),
              Positioned(
                top: 12,
                left: 12,
                child: Chip(
                  label: Text(status.replaceAll('_', ' ')),
                  labelStyle: const TextStyle(color: Colors.white),
                  backgroundColor: statusColor,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${unit['propertyName'] ?? 'Property'} | Unit ${unit['unitNumber'] ?? '—'}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(_address(unit)),
                const SizedBox(height: 8),
                Text(_formatType(unit['type'])),
                const SizedBox(height: 12),
                Text(
                  '${unit['numberOfBedrooms'] ?? '—'} bed · '
                  '${unit['numberOfBathrooms'] ?? '—'} bath'
                  '${size != null && size > 0 ? ' · $size ${unit['sizeUnit'] ?? ''}' : ''}',
                ),
                const Divider(height: 24),
                Text(
                  'TZS ${_formatRent(unit['rentAmount'])} / month',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  unit['isListed'] == true ? 'Advertised' : 'Not advertised',
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton.icon(
                      onPressed: id == null ? null : () => _manageImages(unit),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Photos'),
                    ),
                    Tooltip(
                      message: shareUrl == null
                          ? 'Configure LISTING_APP_URL to share units.'
                          : 'Share unit',
                      child: TextButton.icon(
                        onPressed: shareUrl == null
                            ? null
                            : () => showDialog<void>(
                                context: context,
                                builder: (_) => UnitShareDialog(
                                  unit: unit,
                                  address: _address(unit),
                                  url: shareUrl,
                                ),
                              ),
                        icon: const Icon(Icons.share_outlined),
                        label: const Text('Share'),
                      ),
                    ),
                    if (unit['isListed'] != true)
                      TextButton(
                        onPressed: id == null || _updating.contains(id)
                            ? null
                            : () => _advertise(unit),
                        child: Text(
                          _updating.contains(id) ? 'Advertising…' : 'Advertise',
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Widget _imagePlaceholder() => Container(
  color: const Color(0xFFCCFBF1),
  child: const Icon(Icons.home_outlined, size: 48, color: Color(0xFF0F766E)),
);

int? _id(Object? value) =>
    value is int ? value : int.tryParse(value?.toString() ?? '');

List<Map<String, dynamic>> _images(Map<String, dynamic> unit) {
  final images = unit['images'];
  if (images is! List) return [];
  return images.whereType<Map>().map((image) {
    final copy = Map<String, dynamic>.from(image);
    if ((copy['url']?.toString().trim() ?? '').isEmpty) {
      copy.remove('url');
    }
    return copy;
  }).toList();
}

String _formatType(Object? value) {
  final type = value?.toString().trim() ?? '';
  return type.isEmpty
      ? 'Unknown type'
      : type.toLowerCase().replaceAll('_', ' ');
}

String _address(Map<String, dynamic> unit) {
  final location = unit['location'];
  final address = location is Map ? location['address'] : null;
  if (address is! Map) return 'Location not provided';
  final parts =
      [
            address['houseNumber'],
            address['streetName'],
            address['ward'],
            address['district'],
            address['city'],
            address['region'],
          ]
          .whereType<Object>()
          .map((value) => value.toString().trim())
          .where((value) => value.isNotEmpty);
  return parts.isEmpty ? 'Location not provided' : parts.join(', ');
}

String _formatRent(Object? value) {
  final amount = num.tryParse(value?.toString() ?? '');
  if (amount == null) return '—';
  final text = amount.toStringAsFixed(0);
  return text.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
}
