import 'package:flutter/material.dart';

class BuildingFormValues {
  const BuildingFormValues({
    required this.name,
    required this.number,
    required this.numberOfFloors,
    required this.description,
  });

  final String name;
  final int number;
  final int numberOfFloors;
  final String description;
}

class CreateBuildingDialog extends StatefulWidget {
  const CreateBuildingDialog({super.key, required this.initialNumber});

  final int initialNumber;

  @override
  State<CreateBuildingDialog> createState() => _CreateBuildingDialogState();
}

class _CreateBuildingDialogState extends State<CreateBuildingDialog> {
  final _formKey = GlobalKey<FormState>();
  String _name = '';
  int _number = 1;
  int _numberOfFloors = 0;
  String _description = '';

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    _formKey.currentState!.save();
    Navigator.pop(
      context,
      BuildingFormValues(
        name: _name,
        number: _number,
        numberOfFloors: _numberOfFloors,
        description: _description,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: const Text('Add building or block'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Building or block name',
                    hintText: 'e.g. Block A',
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a name.'
                      : null,
                  onSaved: (value) => _name = value!.trim(),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: '${widget.initialNumber}',
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Building or block number',
                  ),
                  validator: (value) {
                    final number = int.tryParse(value?.trim() ?? '');
                    return number == null || number < 1
                        ? 'Enter a valid building number.'
                        : null;
                  },
                  onSaved: (value) => _number = int.parse(value!.trim()),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: '0',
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
                  onSaved: (value) =>
                      _numberOfFloors = int.parse(value!.trim()),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  minLines: 3,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Description'),
                  onSaved: (value) => _description = value?.trim() ?? '',
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Add building or block'),
        ),
      ],
    );
  }
}
