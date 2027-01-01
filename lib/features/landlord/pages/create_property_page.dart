import 'package:flutter/material.dart';
import 'package:tante/features/landlord/widgets/image_manager.dart';
import 'package:tante/features/landlord/widgets/lease_terms_editor.dart';
import 'package:tante/services/tante_api.dart';

class CreatePropertyPage extends StatefulWidget {
  const CreatePropertyPage({
    super.key,
    required this.api,
    required this.session,
    required this.rentalProfileId,
    this.pickImages,
  });

  final TanteApi api;
  final AuthSession session;
  final int rentalProfileId;
  final ImageFilesPicker? pickImages;

  @override
  State<CreatePropertyPage> createState() => _CreatePropertyPageState();
}

class _CreatePropertyPageState extends State<CreatePropertyPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _locationNameController = TextEditingController();
  final _postalCodeController = TextEditingController();
  final _houseNumberController = TextEditingController();
  final _streetController = TextEditingController();
  final _wardController = TextEditingController();
  final _districtController = TextEditingController();
  final _regionController = TextEditingController();
  final _countryController = TextEditingController();
  final _buildingsController = TextEditingController(text: '1');
  String _type = 'STAND_ALONE_HOUSE';
  final String _developmentStatus = 'OPERATIONAL';
  List<PickedImageFile> _imageFiles = const [];
  bool _saving = false;
  bool _completed = false;

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _locationNameController.dispose();
    _postalCodeController.dispose();
    _houseNumberController.dispose();
    _streetController.dispose();
    _wardController.dispose();
    _districtController.dispose();
    _regionController.dispose();
    _countryController.dispose();
    _buildingsController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !_formKey.currentState!.validate()) return;

    final address = <String, dynamic>{
      if (_postalCodeController.text.trim().isNotEmpty)
        'postalCode': int.tryParse(_postalCodeController.text.trim()),
      if (_houseNumberController.text.trim().isNotEmpty)
        'houseNumber': int.tryParse(_houseNumberController.text.trim()),
      'streetName': _streetController.text.trim(),
      'ward': _wardController.text.trim(),
      if (_districtController.text.trim().isNotEmpty)
        'district': _districtController.text.trim(),
      'region': _regionController.text.trim(),
      'country': _countryController.text.trim(),
    };

    setState(() => _saving = true);
    try {
      final create = widget.session.role.toLowerCase() == 'agent'
          ? widget.api.createAgentProperty
          : widget.api.createProperty;
      final property = await create(
        rentalProfileId: widget.rentalProfileId,
        createdByUserId: widget.session.userId,
        token: widget.session.token,
        name: _nameController.text,
        type: _type,
        numberOfBuildings: int.parse(_buildingsController.text.trim()),
        address: address,
        locationName: _locationNameController.text.trim(),
        description: sanitizeRichHtml(_descriptionController.text),
        developmentStatus: _developmentStatus,
      );
      final propertyId = property['id'] is num
          ? (property['id'] as num).toInt()
          : int.tryParse(property['id']?.toString() ?? '');
      final uploadedImages = <Map<String, dynamic>>[];
      if (propertyId != null && _imageFiles.isNotEmpty) {
        String? uploadError;
        for (final file in _imageFiles) {
          try {
            final uploaded = await widget.api.uploadPropertyImage(
              propertyId: propertyId,
              bytes: file.bytes,
              fileName: file.name,
              contentType: file.mimeType,
              createdByUserId: widget.session.userId,
              token: widget.session.token,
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
      if (mounted) {
        _completed = true;
        FocusManager.instance.primaryFocus?.unfocus();
        Navigator.pop(context, {...property, 'images': uploadedImages});
      }
    } on TanteApiException catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      } else {
        rethrow;
      }
    } finally {
      if (mounted && !_completed && _saving) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _editDescription() async {
    final description = await showDialog<String>(
      context: context,
      builder: (context) => RichHtmlEditorDialog(
        title: 'Edit property description',
        hintText: 'Describe this property...',
        html: _descriptionController.text,
      ),
    );
    if (description != null && mounted) {
      setState(() => _descriptionController.text = description);
    }
  }

  String? _required(String? value, String label) {
    return value == null || value.trim().isEmpty ? 'Enter $label.' : null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Add property'),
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
                'Property details',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const ValueKey('property-name-field'),
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Property Name'),
                validator: (value) => _required(value, 'a property name'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Property Type'),
                items: const [
                  DropdownMenuItem(value: 'LAND', child: Text('Land')),
                  DropdownMenuItem(
                    value: 'STAND_ALONE_HOUSE',
                    child: Text('Stand Alone House'),
                  ),
                  DropdownMenuItem(
                    value: 'APARTMENTS_BUILDING',
                    child: Text('Apartments Building'),
                  ),
                  DropdownMenuItem(value: 'COMPOUND', child: Text('Compound')),
                  DropdownMenuItem(value: 'COMPLEX', child: Text('Complex')),
                ],
                onChanged: _saving
                    ? null
                    : (value) {
                        final type = value ?? 'STAND_ALONE_HOUSE';
                        setState(() {
                          _type = type;
                          if (type == 'STAND_ALONE_HOUSE') {
                            _buildingsController.text = '1';
                          }
                        });
                      },
              ),
              const SizedBox(height: 12),
              const SizedBox(height: 12),
              TextFormField(
                controller: _buildingsController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Number of Buildings/Blocks',
                ),
                validator: (value) {
                  final count = int.tryParse(value?.trim() ?? '');
                  return count == null || count < 1
                      ? 'Enter at least 1 building.'
                      : null;
                },
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Description (optional)',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _saving ? null : _editDescription,
                        icon: const Icon(Icons.edit_outlined),
                        label: Text(
                          _descriptionController.text.trim().isEmpty
                              ? 'Add description'
                              : 'Edit description',
                        ),
                      ),
                      if (_descriptionController.text.trim().isNotEmpty) ...[
                        const Divider(),
                        RichHtmlContent(html: _descriptionController.text),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Property address',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                key: const ValueKey('property-location-name-field'),
                controller: _locationNameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Location Name (Popular name for the area)',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('property-postal-code-field'),
                controller: _postalCodeController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Postal Code'),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) return null;
                  return int.tryParse(value.trim()) == null
                      ? 'Enter a valid postal code.'
                      : null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('property-house-number-field'),
                controller: _houseNumberController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'House Number'),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) return null;
                  return int.tryParse(value.trim()) == null
                      ? 'Enter a valid house number.'
                      : null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('property-street-field'),
                controller: _streetController,
                decoration: const InputDecoration(labelText: 'Street Name'),
                validator: (value) => _required(value, 'the street name'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('property-ward-field'),
                controller: _wardController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Ward'),
                validator: (value) => _required(value, 'the ward'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('property-district-field'),
                controller: _districtController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'District'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('property-region-field'),
                controller: _regionController,
                decoration: const InputDecoration(labelText: 'Region'),
                validator: (value) => _required(value, 'a region'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('property-country-field'),
                controller: _countryController,
                decoration: const InputDecoration(labelText: 'Country'),
                validator: (value) => _required(value, 'a country'),
              ),
              const SizedBox(height: 16),
              ImageFilePickerSection(
                files: _imageFiles,
                onChanged: (files) => setState(() => _imageFiles = files),
                disabled: _saving,
                pickImages: widget.pickImages,
                label: 'Property images',
              ),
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
              : const Text('Create property'),
        ),
      ),
    );
  }
}
