import 'package:flutter/material.dart';
import '../../services/tante_api.dart';

class TenantProfilePage extends StatefulWidget {
  const TenantProfilePage({
    super.key,
    required this.api,
    required this.session,
    this.tenant,
  });

  final TanteApi api;
  final AuthSession session;
  final Map<String, dynamic>? tenant;

  @override
  State<TenantProfilePage> createState() => _TenantProfilePageState();
}

class _TenantProfilePageState extends State<TenantProfilePage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _firstName;
  late final TextEditingController _lastName;
  late final TextEditingController _email;
  bool _saving = false;
  String? _error;

  bool get _editing => widget.tenant != null;

  @override
  void initState() {
    super.initState();
    _firstName = TextEditingController(
      text: widget.tenant?['firstName']?.toString() ?? '',
    );
    _lastName = TextEditingController(
      text: widget.tenant?['lastName']?.toString() ?? '',
    );
    _email = TextEditingController(
      text: widget.tenant?['email']?.toString() ?? widget.session.email ?? '',
    );
  }

  @override
  void dispose() {
    _firstName.dispose();
    _lastName.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final Map<String, dynamic> profile;
      if (_editing) {
        final tenantId = _intValue(widget.tenant!['id']);
        if (tenantId == null) {
          throw const TanteApiException(
            'The tenant profile is missing its identifier.',
          );
        }
        final firstName = _firstName.text.trim();
        final lastName = _lastName.text.trim();
        final email = _email.text.trim();
        final priorEmail = widget.tenant!['email']?.toString() ?? '';
        profile = await widget.api.updateTenantProfile(
          tenantId: tenantId,
          userId: widget.session.userId,
          firstName: firstName == widget.tenant!['firstName']
              ? null
              : firstName,
          lastName: lastName == widget.tenant!['lastName'] ? null : lastName,
          email: email == priorEmail ? null : email,
          token: widget.session.token,
        );
      } else {
        profile = await widget.api.createTenantProfile(
          userId: widget.session.userId,
          firstName: _firstName.text,
          lastName: _lastName.text,
          phoneNumber: widget.session.phoneNumber,
          email: _email.text,
          token: widget.session.token,
        );
      }
      if (mounted) Navigator.pop(context, profile);
    } on TanteApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_editing ? 'Tenant profile' : 'Create profile')),
    body: Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            _editing ? 'Edit your profile' : 'Create your tenant profile',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: const Color(0xFF102F4C),
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Your profile details are used when you apply for a home or manage a lease.',
          ),
          const SizedBox(height: 22),
          TextFormField(
            controller: _firstName,
            textCapitalization: TextCapitalization.words,
            maxLength: 255,
            decoration: const InputDecoration(labelText: 'First name'),
            validator: (value) => _requiredName(value, 'first name'),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _lastName,
            textCapitalization: TextCapitalization.words,
            maxLength: 255,
            decoration: const InputDecoration(labelText: 'Last name'),
            validator: (value) => _requiredName(value, 'last name'),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            maxLength: 255,
            decoration: const InputDecoration(
              labelText: 'Email',
              hintText: 'Optional',
            ),
            validator: (value) {
              final email = value?.trim() ?? '';
              if (email.isNotEmpty &&
                  !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                return 'Enter a valid email address.';
              }
              return null;
            },
          ),
          const SizedBox(height: 8),
          TextFormField(
            initialValue: widget.session.phoneNumber,
            readOnly: true,
            decoration: const InputDecoration(
              labelText: 'Phone number',
              helperText: 'Your sign-in phone number cannot be changed here.',
              suffixIcon: Icon(Icons.lock_outline),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(
              _saving
                  ? 'Saving…'
                  : _editing
                  ? 'Save changes'
                  : 'Create profile',
            ),
          ),
        ],
      ),
    ),
  );

  String? _requiredName(String? value, String label) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Enter your $label.';
    if (trimmed.length > 255) return 'Use 255 characters or fewer.';
    return null;
  }
}

int? _intValue(Object? value) =>
    value is num ? value.toInt() : int.tryParse(value?.toString() ?? '');
