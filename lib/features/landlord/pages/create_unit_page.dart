import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tante/features/landlord/widgets/image_manager.dart';
import 'package:tante/services/tante_api.dart';

class CreateUnitPage extends StatefulWidget {
  const CreateUnitPage({
    super.key,
    required this.api,
    required this.buildingId,
    required this.rentalProfileId,
    required this.token,
    this.createdByUserId = 0,
    this.pickImages,
    this.numberOfFloors = 0,
    this.initialFloorNumber,
    this.isAgent = false,
  });

  final TanteApi api;
  final int buildingId;
  final int rentalProfileId;
  final String token;
  final int createdByUserId;
  final ImageFilesPicker? pickImages;
  final int numberOfFloors;
  final int? initialFloorNumber;
  final bool isAgent;

  @override
  State<CreateUnitPage> createState() => _CreateUnitPageState();
}

class _CreateUnitPageState extends State<CreateUnitPage> {
  final _formKey = GlobalKey<FormState>();
  final _unitNumberController = TextEditingController();
  final _bedroomsController = TextEditingController(text: '0');
  final _bathroomsController = TextEditingController(text: '1');
  final _parkingController = TextEditingController(text: '0');
  final _rentController = TextEditingController();
  final _roomSizeController = TextEditingController();
  String _type = 'FLAT';
  late int? _floorNumber;
  List<PickedImageFile> _imageFiles = const [];
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _floorNumber =
        widget.initialFloorNumber ?? (widget.numberOfFloors == 0 ? 0 : null);
  }

  @override
  void dispose() {
    _unitNumberController.dispose();
    _bedroomsController.dispose();
    _bathroomsController.dispose();
    _parkingController.dispose();
    _rentController.dispose();
    _roomSizeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final create = widget.isAgent
          ? ({
              required int buildingId,
              required int rentalProfileId,
              required String token,
              required String unitNumber,
              required int numberOfBedrooms,
              required int numberOfBathrooms,
              required int numberParkingSpots,
              required double rentAmount,
              required String type,
              int? roomSize,
              String? sizeUnit,
              int? floorNumber,
            }) => widget.api.createAgentUnit(
              buildingId: buildingId,
              agentId: rentalProfileId,
              token: token,
              unitNumber: unitNumber,
              numberOfBedrooms: numberOfBedrooms,
              numberOfBathrooms: numberOfBathrooms,
              numberParkingSpots: numberParkingSpots,
              rentAmount: rentAmount,
              type: type,
              roomSize: roomSize,
              sizeUnit: sizeUnit,
              floorNumber: floorNumber,
            )
          : widget.api.createUnit;
      final unit = await create(
        buildingId: widget.buildingId,
        rentalProfileId: widget.rentalProfileId,
        token: widget.token,
        unitNumber: _unitNumberController.text,
        numberOfBedrooms: int.parse(_bedroomsController.text),
        numberOfBathrooms: int.parse(_bathroomsController.text),
        numberParkingSpots: int.parse(_parkingController.text),
        rentAmount: double.parse(_rentController.text.replaceAll(',', '')),
        type: _type,
        roomSize: _roomSizeController.text.trim().isEmpty
            ? null
            : int.parse(_roomSizeController.text.trim()),
        sizeUnit: _roomSizeController.text.trim().isEmpty ? null : 'SQM',
        floorNumber: _floorNumber ?? 0,
      );
      final unitId = unit['id'] is num
          ? (unit['id'] as num).toInt()
          : int.tryParse(unit['id']?.toString() ?? '');
      final uploadedImages = <Map<String, dynamic>>[];
      if (unitId != null && _imageFiles.isNotEmpty) {
        String? uploadError;
        for (final file in _imageFiles) {
          try {
            final uploaded = await widget.api.uploadUnitImage(
              unitId: unitId,
              bytes: file.bytes,
              fileName: file.name,
              contentType: file.mimeType,
              createdByUserId: widget.createdByUserId,
              token: widget.token,
            );
            uploadedImages.add(uploaded);
          } on TanteApiException catch (error) {
            uploadError = error.message;
          }
        }
        if (uploadError != null && mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(uploadError)));
        }
      }
      if (!mounted) return;
      FocusManager.instance.primaryFocus?.unfocus();
      Navigator.pop(context, {...unit, 'images': uploadedImages});
    } on TanteApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _nonNegativeInteger(String? value, String label) {
    final number = int.tryParse(value?.trim() ?? '');
    if (number == null || number < 0) return 'Enter a valid $label.';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Add unit'),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: _saving ? null : () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Unit details',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const ValueKey('new-unit-number'),
                controller: _unitNumberController,
                decoration: const InputDecoration(labelText: 'Unit number'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a unit number.'
                    : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Unit type'),
                items: const [
                  DropdownMenuItem(value: 'FLAT', child: Text('Flat')),
                  DropdownMenuItem(value: 'HOUSE', child: Text('House')),
                  DropdownMenuItem(value: 'ROOM', child: Text('Room')),
                  DropdownMenuItem(value: 'OFFICE', child: Text('Office')),
                  DropdownMenuItem(value: 'SHOP', child: Text('Shop')),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _type = value ?? 'FLAT'),
              ),
              if (widget.numberOfFloors > 0) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: _floorNumber,
                  decoration: const InputDecoration(labelText: 'Floor'),
                  items: List.generate(
                    widget.numberOfFloors + 1,
                    (floor) => DropdownMenuItem(
                      value: floor,
                      child: Text(floor == 0 ? 'Ground floor' : 'Floor $floor'),
                    ),
                  ),
                  validator: (value) =>
                      value == null ? 'Select a floor.' : null,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _floorNumber = value),
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('new-unit-bedrooms'),
                controller: _bedroomsController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Bedrooms'),
                validator: (value) =>
                    _nonNegativeInteger(value, 'bedroom count'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('new-unit-bathrooms'),
                controller: _bathroomsController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Bathrooms'),
                validator: (value) =>
                    _nonNegativeInteger(value, 'bathroom count'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('new-unit-parking'),
                controller: _parkingController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Parking spaces'),
                validator: (value) =>
                    _nonNegativeInteger(value, 'parking count'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('new-unit-rent'),
                controller: _rentController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Monthly rent (TSh)',
                ),
                validator: (value) {
                  final amount = double.tryParse(
                    (value ?? '').replaceAll(',', '').trim(),
                  );
                  return amount == null || amount <= 0
                      ? 'Enter a rent amount greater than zero.'
                      : null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('new-unit-room-size'),
                controller: _roomSizeController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Room size in square metres (optional)',
                ),
              ),
              const SizedBox(height: 16),
              ImageFilePickerSection(
                files: _imageFiles,
                onChanged: (files) => setState(() => _imageFiles = files),
                disabled: _saving,
                pickImages: widget.pickImages,
                label: 'Unit images',
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: Colors.red)),
              ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: FilledButton(
          onPressed: _saving ? null : _submit,
          child: _saving
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Create unit'),
        ),
      ),
    );
  }
}
