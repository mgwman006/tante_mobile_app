import 'package:flutter/material.dart';
import 'package:tante/services/tante_api.dart';

import 'create_unit_page.dart';
import '../widgets/image_manager.dart';
import '../widgets/lease_terms_editor.dart';

class PropertyDetailsPage extends StatefulWidget {
  const PropertyDetailsPage({
    super.key,
    required this.propertyId,
    required this.rentalProfileId,
    required this.api,
    required this.token,
    this.createdByUserId = 0,
    this.pickImages,
  });

  final int propertyId;
  final int rentalProfileId;
  final TanteApi api;
  final String token;
  final int createdByUserId;
  final ImageFilesPicker? pickImages;

  @override
  State<PropertyDetailsPage> createState() => _PropertyDetailsPageState();
}

class _PropertyDetailsPageState extends State<PropertyDetailsPage> {
  late Future<Map<String, dynamic>> _propertyFuture;
  final Set<int> _updatingUnitIds = {};
  final Map<int, bool> _unitListingOverrides = {};
  final Map<int, List<Map<String, dynamic>>> _addedUnitsByBuilding = {};
  final List<Map<String, dynamic>> _addedBuildings = [];
  bool _creatingBuilding = false;
  List<Map<String, dynamic>>? _propertyImageOverrides;
  final Map<int, List<Map<String, dynamic>>> _unitImageOverrides = {};

  @override
  void initState() {
    super.initState();
    _propertyFuture = _loadProperty();
  }

  Future<Map<String, dynamic>> _loadProperty() {
    return widget.api.getPropertyDetails(widget.propertyId, widget.token);
  }

  void _retry() {
    setState(() {
      _propertyFuture = _loadProperty();
    });
  }

  Future<void> _advertiseUnit(Map<String, dynamic> unit) async {
    final unitId = _intValue(unit['id']);
    if (unitId == null || _updatingUnitIds.contains(unitId)) return;
    if (unit['isListed'] == true || _unitListingOverrides[unitId] == true) {
      return;
    }
    setState(() => _updatingUnitIds.add(unitId));
    try {
      final isListed = await widget.api.advertiseUnit(
        unitId: unitId,
        token: widget.token,
      );
      if (!mounted) return;
      setState(() {
        _unitListingOverrides[unitId] = isListed;
        _updatingUnitIds.remove(unitId);
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Unit is now advertised.')));
    } on TanteApiException catch (error) {
      if (!mounted) return;
      setState(() => _updatingUnitIds.remove(unitId));
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _addUnit(Map<String, dynamic> building) async {
    final buildingId = _intValue(building['id']);
    if (buildingId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This building has no valid ID.')),
      );
      return;
    }
    final unit = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (context) => CreateUnitPage(
          api: widget.api,
          buildingId: buildingId,
          rentalProfileId: widget.rentalProfileId,
          token: widget.token,
          createdByUserId: widget.createdByUserId,
          numberOfFloors: _intValue(building['numberOfFloors']) ?? 0,
          pickImages: widget.pickImages,
        ),
      ),
    );
    if (!mounted || unit == null) return;
    setState(() {
      _addedUnitsByBuilding.putIfAbsent(buildingId, () => []).add(unit);
    });
  }

  Future<void> _addBuilding() async {
    if (_creatingBuilding) return;
    final formKey = GlobalKey<FormState>();
    var name = '';
    var number = _addedBuildings.length + 1;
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
                    final number = int.tryParse(value?.trim() ?? '');
                    return number == null || number < 1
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
                    final floors = int.tryParse(value?.trim() ?? '');
                    return floors == null || floors < 0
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

    setState(() => _creatingBuilding = true);
    try {
      final building = await widget.api.createBuilding(
        propertyId: widget.propertyId,
        token: widget.token,
        name: values['name']! as String,
        number: values['number']! as int,
        numberOfFloors: values['floors']! as int,
        createdByUserId: widget.createdByUserId,
      );
      if (!mounted) return;
      setState(() => _addedBuildings.add(building));
    } on TanteApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _creatingBuilding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Property details')),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _propertyFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            final error = snapshot.error;
            final message = error is TanteApiException
                ? error.message
                : 'Could not load property details. Please try again.';
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(message, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _retry,
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            );
          }
          final property = snapshot.data;
          if (property == null) {
            return const Center(
              child: Text('Property details are unavailable.'),
            );
          }
          return _buildProperty(property);
        },
      ),
    );
  }

  Future<void> _managePropertyImages(
    String propertyName,
    List<Map<String, dynamic>> currentImages,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (context) => ImageManagerDialog(
        title: '$propertyName images',
        images: currentImages,
        pickImages: widget.pickImages,
        onUpload: (file) => widget.api.uploadPropertyImage(
          propertyId: widget.propertyId,
          bytes: file.bytes,
          fileName: file.name,
          contentType: file.mimeType,
          createdByUserId: widget.createdByUserId,
          token: widget.token,
        ),
        onDelete: (imageId) => widget.api.deletePropertyImage(
          propertyId: widget.propertyId,
          imageId: imageId,
          token: widget.token,
        ),
        onImagesChanged: (images) {
          if (mounted) setState(() => _propertyImageOverrides = images);
        },
      ),
    );
  }

  Future<void> _manageUnitImages(
    int unitId,
    String unitNumber,
    List<Map<String, dynamic>> currentImages,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (context) => ImageManagerDialog(
        title: 'Unit $unitNumber images',
        images: currentImages,
        pickImages: widget.pickImages,
        onUpload: (file) => widget.api.uploadUnitImage(
          unitId: unitId,
          bytes: file.bytes,
          fileName: file.name,
          contentType: file.mimeType,
          createdByUserId: widget.createdByUserId,
          token: widget.token,
        ),
        onDelete: (imageId) => widget.api.deleteUnitImage(
          unitId: unitId,
          imageId: imageId,
          token: widget.token,
        ),
        onImagesChanged: (images) {
          if (mounted) setState(() => _unitImageOverrides[unitId] = images);
        },
      ),
    );
  }

  Future<void> _previewUnit(
    Map<String, dynamic> unit,
    Map<String, dynamic> property,
    List<Map<String, dynamic>> unitImages,
  ) async {
    final address = _formatPropertyAddress(property);
    await showDialog<void>(
      context: context,
      builder: (context) => UnitAdvertisementPreviewDialog(
        unit: {...unit, 'images': unitImages},
        propertyName: property['name']?.toString() ?? '',
        address: address,
      ),
    );
  }

  Widget _buildProperty(Map<String, dynamic> property) {
    final description = sanitizeRichHtml(
      property['description']?.toString() ?? '',
    );
    final buildings = [
      ..._objectList(
        property['buildings'],
        'The property service returned invalid building details.',
      ),
      ..._addedBuildings,
    ];
    final propertyImages =
        _propertyImageOverrides ??
        _objectList(
          property['images'],
          'The property service returned invalid property images.',
        );
    final propertyName = property['name']?.toString() ?? 'Property';
    final visibleImages = propertyImages
        .where((image) => imageUrlFromMap(image) != null)
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 32),
      children: [
        Text(
          propertyName,
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          _readableEnum(property['type']),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '${visibleImages.length} property image${visibleImages.length == 1 ? '' : 's'}',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            OutlinedButton.icon(
              onPressed: () =>
                  _managePropertyImages(propertyName, propertyImages),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Manage images'),
            ),
          ],
        ),
        if (visibleImages.isNotEmpty) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 84,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: visibleImages.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) => GestureDetector(
                onTap: () => showImagePreviewDialog(
                  context,
                  images: visibleImages,
                  initialIndex: index,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 112,
                    height: 84,
                    child: Image.network(
                      imageUrlFromMap(visibleImages[index])!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        color: const Color(0xFFE2E8F0),
                        child: const Icon(Icons.broken_image_outlined),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
        if (description.trim().isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Description',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          RichHtmlContent(html: description),
        ],
        const SizedBox(height: 20),
        if (buildings.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Add a building or block before adding a unit.'),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _creatingBuilding ? null : _addBuilding,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add building or block'),
                  ),
                ],
              ),
            ),
          )
        else ...[
          ...buildings.map((building) => _buildBuilding(building, property)),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _creatingBuilding ? null : _addBuilding,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add building or block'),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBuilding(
    Map<String, dynamic> building,
    Map<String, dynamic> property,
  ) {
    final units = [
      ..._objectList(
        building['units'],
        'The property service returned invalid units for a building.',
      ),
      ...?_addedUnitsByBuilding[_intValue(building['id'])],
    ];
    final number = building['number']?.toString();
    final name = building['name']?.toString();
    final title = name?.isNotEmpty == true
        ? name!
        : 'Building ${number ?? ''}'.trim();
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (building['numberOfFloors'] != null)
              Text('${building['numberOfFloors']} floors'),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => _addUnit(building),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add unit'),
              ),
            ),
            if (units.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('No units in this building yet.'),
              )
            else
              ...units.map((unit) => _buildUnit(unit, property)),
          ],
        ),
      ),
    );
  }

  Widget _buildUnit(Map<String, dynamic> unit, Map<String, dynamic> property) {
    final unitId = _intValue(unit['id']);
    final isListed =
        _unitListingOverrides[unitId] ?? (unit['isListed'] == true);
    final unitImages =
        (unitId != null ? _unitImageOverrides[unitId] : null) ??
        _objectList(
          unit['images'],
          'The property service returned invalid unit images.',
        );
    final visibleUnitImages = unitImages
        .where((image) => imageUrlFromMap(image) != null)
        .toList();
    final rent = unit['rentAmount'];
    final detailParts = <String>[
      if (unit['type'] != null) _readableEnum(unit['type']),
      '${unit['numberOfBedrooms'] ?? 0} bed',
      '${unit['numberOfBathrooms'] ?? 0} bath',
      if (rent != null) 'TSh ${_formatNumber(rent)} / month',
      if (unit['status'] != null) _readableEnum(unit['status']),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Card(
        color: const Color(0xFFF7F9FC),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Unit ${unit['unitNumber'] ?? ''}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(detailParts.join(' · ')),
              if (visibleUnitImages.isNotEmpty) ...[
                const SizedBox(height: 8),
                SizedBox(
                  height: 64,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: visibleUnitImages.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) => GestureDetector(
                      onTap: () => showImagePreviewDialog(
                        context,
                        images: visibleUnitImages,
                        initialIndex: index,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 86,
                          height: 64,
                          child: Image.network(
                            imageUrlFromMap(visibleUnitImages[index])!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              color: const Color(0xFFE2E8F0),
                              child: const Icon(Icons.broken_image_outlined),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: unitId == null
                        ? null
                        : () => _manageUnitImages(
                            unitId,
                            unit['unitNumber']?.toString() ?? '',
                            unitImages,
                          ),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(
                      unitImages.isEmpty
                          ? 'Images'
                          : 'Images (${unitImages.length})',
                    ),
                  ),
                  if (isListed) ...[
                    Chip(
                      avatar: const Icon(
                        Icons.campaign_outlined,
                        size: 18,
                        color: Color(0xFF16864A),
                      ),
                      label: const Text('Advertised'),
                      backgroundColor: const Color(0xFFE7F8E7),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _previewUnit(unit, property, unitImages),
                      icon: const Icon(Icons.visibility_outlined),
                      label: const Text('Preview'),
                    ),
                  ] else
                    OutlinedButton.icon(
                      onPressed:
                          unitId == null || _updatingUnitIds.contains(unitId)
                          ? null
                          : () => _advertiseUnit(unit),
                      icon: _updatingUnitIds.contains(unitId)
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.campaign_outlined),
                      label: const Text('Advertise'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _formatPropertyAddress(Map<String, dynamic> property) {
  final location = property['location'];
  if (location is! Map) return '';
  final address = location['address'];
  if (address is String) return address;
  if (address is! Map) return '';
  return [
        address['houseNumber'],
        address['streetName'],
        address['ward'],
        address['city'],
        address['region'],
        address['country'],
      ]
      .whereType<Object>()
      .map((part) => part.toString().trim())
      .where((part) => part.isNotEmpty)
      .join(', ');
}

List<Map<String, dynamic>> _objectList(Object? value, String errorMessage) {
  if (value == null) return const [];
  if (value is! List || value.any((item) => item is! Map)) {
    throw TanteApiException(errorMessage);
  }
  return value.map((item) => Map<String, dynamic>.from(item as Map)).toList();
}

int? _intValue(Object? value) {
  return value is num ? value.toInt() : int.tryParse(value?.toString() ?? '');
}

String _readableEnum(Object? value) {
  final normalized = value?.toString().trim() ?? '';
  if (normalized.isEmpty) return 'Unknown';
  return normalized
      .split('_')
      .where((word) => word.isNotEmpty)
      .map(
        (word) => '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}',
      )
      .join(' ');
}

String _formatNumber(Object value) {
  final number = num.tryParse(value.toString());
  if (number == null) return value.toString();
  final whole = number.round().toString();
  return whole.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (match) => ',',
  );
}
