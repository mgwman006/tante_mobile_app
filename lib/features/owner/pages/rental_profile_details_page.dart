import 'package:flutter/material.dart';
import 'package:tante/services/tante_api.dart';

import '../rental_profile_utils.dart';

class RentalProfileDetailsPage extends StatefulWidget {
  const RentalProfileDetailsPage({
    super.key,
    required this.api,
    required this.session,
    required this.profileId,
    required this.onProfileUpdated,
  });

  final TanteApi api;
  final AuthSession session;
  final int profileId;
  final ValueChanged<Map<String, dynamic>> onProfileUpdated;

  @override
  State<RentalProfileDetailsPage> createState() =>
      _RentalProfileDetailsPageState();
}

class _RentalProfileDetailsPageState extends State<RentalProfileDetailsPage> {
  Map<String, dynamic>? _profile;
  Map<String, dynamic>? _account;
  String? _profileError;
  String? _accountError;
  bool _loading = true;
  bool _loadingAccount = false;
  bool _creating = false;
  bool _creationUncertain = false;
  int? _confirmedAccountId;
  int _accountGeneration = 0;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  void _saveProfile(Map<String, dynamic> fresh) {
    final confirmed = _confirmedAccountId;
    final returnedId = rentalProfileIdFrom(fresh['virtualAccountId']);
    if (confirmed != null && returnedId != confirmed) {
      fresh = {...fresh, 'virtualAccountId': confirmed};
      _profileError =
          'Ewallet created, but the profile has not yet reflected it. Retry profile.';
    } else {
      _confirmedAccountId = null;
    }
    _profile = fresh;
    widget.onProfileUpdated(fresh);
  }

  Future<void> _loadProfile() async {
    if (_loading && _profile != null) return;
    setState(() {
      _loading = true;
      _profileError = null;
    });
    try {
      final fresh = await widget.api.getOwnerProfileDetails(
        widget.profileId,
        widget.session.token,
      );
      if (!mounted) return;
      setState(() {
        _saveProfile(fresh);
        _creationUncertain = false;
      });
      if (_profile?['virtualAccountId'] != null) {
        await _loadAccount();
      } else {
        _accountGeneration++;
        _account = null;
        _accountError = null;
      }
    } on TanteApiException catch (error) {
      if (mounted) {
        setState(() {
          _profileError = _confirmedAccountId == null
              ? error.message
              : 'Ewallet created, but the profile could not be refreshed: ${error.message}';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadAccount() async {
    final generation = ++_accountGeneration;
    setState(() {
      _loadingAccount = true;
      _accountError = null;
    });
    try {
      final account = await widget.api.getRentalProfileVirtualAccount(
        widget.profileId,
        widget.session.token,
      );
      if (!mounted || generation != _accountGeneration) return;
      if (rentalProfileIdFrom(account['id']) !=
          rentalProfileIdFrom(_profile?['virtualAccountId'])) {
        throw const TanteApiException(
          'The Ewallet does not match this rental profile.',
        );
      }
      setState(() => _account = account);
    } on TanteApiException catch (error) {
      if (mounted && generation == _accountGeneration) {
        setState(() {
          _account = null;
          _accountError = error.message;
        });
      }
    } finally {
      if (mounted && generation == _accountGeneration) {
        setState(() => _loadingAccount = false);
      }
    }
  }

  Future<void> _createAccount() async {
    if (_creating ||
        _creationUncertain ||
        _profile?['virtualAccountId'] != null) {
      return;
    }
    setState(() {
      _creating = true;
      _accountError = null;
    });
    try {
      final account = await widget.api.createRentalProfileVirtualAccount(
        widget.profileId,
        widget.session.token,
      );
      if (!mounted) return;
      setState(() {
        _account = account;
        _saveProfile({..._profile!, 'virtualAccountId': account['id']});
        // Keep the confirmed ID until the server profile has been reloaded.
        _confirmedAccountId = rentalProfileIdFrom(account['id']);
      });
      await _loadProfile();
    } on TanteApiException catch (error) {
      if (mounted) {
        setState(() {
          _creationUncertain = true;
          _accountError =
              'Ewallet creation could not be confirmed: ${error.message}. Reload the profile before trying again.';
        });
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _edit({required bool package}) async {
    final updated = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ProfileEditDialog(
        api: widget.api,
        session: widget.session,
        profile: _profile!,
        package: package,
      ),
    );
    if (!mounted || updated == null) return;
    final oldAccountId = rentalProfileIdFrom(_profile?['virtualAccountId']);
    setState(() {
      _profileError = null;
      _saveProfile(updated);
    });
    final newAccountId = rentalProfileIdFrom(_profile?['virtualAccountId']);
    if (newAccountId != oldAccountId) {
      _accountGeneration++;
      setState(() {
        _account = null;
        _accountError = null;
      });
      if (newAccountId != null) await _loadAccount();
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          package ? 'Package updated.' : 'Viewing service fee updated.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    final busy = _loading || _creating;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Rental profile details'),
        actions: [
          IconButton(
            tooltip: 'Refresh profile',
            onPressed: busy ? null : _loadProfile,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading && profile == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (_profileError != null) ...[
                  Text(
                    _profileError!,
                    style: const TextStyle(color: Colors.red),
                  ),
                  TextButton(
                    onPressed: busy ? null : _loadProfile,
                    child: const Text('Retry profile'),
                  ),
                ],
                if (profile != null) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Tante Ewallet',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                              ),
                              if (profile['virtualAccountId'] != null) ...[
                                if (!_loadingAccount && _account != null)
                                  Text(
                                    _account!['active'] == true
                                        ? 'Active'
                                        : 'Inactive',
                                  ),
                                IconButton(
                                  tooltip: 'Refresh Ewallet',
                                  onPressed: busy || _loadingAccount
                                      ? null
                                      : _loadAccount,
                                  icon: const Icon(Icons.refresh),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (_accountError != null)
                            Text(
                              _accountError!,
                              style: const TextStyle(color: Colors.red),
                            ),
                          if (profile['virtualAccountId'] == null) ...[
                            const Text(
                              'Create an Ewallet to view and manage its balance here.',
                            ),
                            if (_creationUncertain)
                              TextButton(
                                onPressed: busy ? null : _loadProfile,
                                child: const Text('Reload profile'),
                              ),
                            FilledButton(
                              onPressed: busy || _creationUncertain
                                  ? null
                                  : _createAccount,
                              child: Text(
                                _creating
                                    ? 'Creating Ewallet…'
                                    : 'Create Ewallet',
                              ),
                            ),
                          ] else ...[
                            if (_loadingAccount)
                              const CircularProgressIndicator()
                            else if (_account != null) ...[
                              const Text('Available balance'),
                              Text(
                                _money(
                                  _account!['balance'],
                                  _account!['currency'].toString(),
                                ),
                                style: Theme.of(
                                  context,
                                ).textTheme.headlineSmall,
                              ),
                              const Tooltip(
                                message: 'Withdrawals are not available yet.',
                                child: OutlinedButton(
                                  onPressed: null,
                                  child: Text('Withdraw'),
                                ),
                              ),
                            ] else
                              const Text('Ewallet details are unavailable.'),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Profile',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          _detail('Name', profile['name']),
                          _detail('Profile ID', profile['id']),
                          _detail('Email', profile['email']),
                          _detail('Phone', profile['phoneNumber']),
                          _detail(
                            'Type',
                            rentalProfileTypeLabel(
                              profile['subscriptionPackage'] ?? profile['type'],
                            ),
                          ),
                          _detail(
                            'Organization',
                            profile['organizationName'] ??
                                _organizationName(profile['organizationId']),
                          ),
                          _detail(
                            'Viewing service fee',
                            profile['viewingServiceFee'] == null
                                ? 'Not set'
                                : _money(profile['viewingServiceFee'], 'TZS'),
                          ),
                          const SizedBox(height: 12),
                          IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: FilledButton(
                                    style: FilledButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 8,
                                      ),
                                    ),
                                    onPressed: busy
                                        ? null
                                        : () => _edit(package: true),
                                    child: const Text(
                                      'Change package',
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 8,
                                      ),
                                    ),
                                    onPressed: busy
                                        ? null
                                        : () => _edit(package: false),
                                    child: const Text(
                                      'Change viewing fee',
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  String? _organizationName(Object? id) {
    for (final membership in widget.session.memberships) {
      if (rentalProfileIdFrom(membership['organizationId']) ==
              rentalProfileIdFrom(id) &&
          id != null) {
        return membership['organizationName']?.toString();
      }
    }
    return id == null ? null : 'Organization $id';
  }
}

Widget _detail(String label, Object? value) => Padding(
  padding: const EdgeInsets.only(top: 10),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label),
      Text(
        value == null || value.toString().isEmpty ? '—' : value.toString(),
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ],
  ),
);

String _money(Object? value, String currency) {
  final number = value is num ? value : num.tryParse(value.toString());
  if (number == null || !number.isFinite) return 'Unavailable';
  final parts = number.toStringAsFixed(2).split('.');
  final integer = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '$currency $integer.${parts[1]}';
}

class _ProfileEditDialog extends StatefulWidget {
  const _ProfileEditDialog({
    required this.api,
    required this.session,
    required this.profile,
    required this.package,
  });
  final TanteApi api;
  final AuthSession session;
  final Map<String, dynamic> profile;
  final bool package;

  @override
  State<_ProfileEditDialog> createState() => _ProfileEditDialogState();
}

class _ProfileEditDialogState extends State<_ProfileEditDialog> {
  final _form = GlobalKey<FormState>();
  late final _fee = TextEditingController(
    text: widget.profile['viewingServiceFee']?.toString() ?? '',
  );
  String? _type;
  int? _organizationId;
  bool _saving = false;
  String? _error;

  // Changing the type does not transfer ownership on the server. Until there
  // is a supported transfer flow, keep organization access intact.
  bool get _sharedProfile =>
      (widget.profile['subscriptionPackage'] ?? widget.profile['type']) !=
          'INDIVIDUAL' ||
      widget.profile['organizationId'] != null;

  int? get _currentOrganizationId =>
      rentalProfileIdFrom(widget.profile['organizationId']);

  static const _packages = {
    'INDIVIDUAL': 'Individual · Free',
    'BASIC': 'Basic · TZS 100,000 / month',
    'BUSINESS': 'Business · TZS 300,000 / month',
    'ENTERPRISE': 'Enterprise · TZS 500,000 / month',
  };

  @override
  void dispose() {
    _fee.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !_form.currentState!.validate()) return;
    if (widget.package &&
        _sharedProfile &&
        (_type == 'INDIVIDUAL' ||
            _currentOrganizationId == null ||
            _organizationId != _currentOrganizationId)) {
      setState(() {
        _error =
            'Changing or removing the organization is not supported here because it could remove access to this profile.';
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final id = rentalProfileIdFrom(widget.profile['id'])!;
      final result = widget.package
          ? await widget.api.updateRentalProfileType(
              rentalProfileId: id,
              rentalProfileType: _type!,
              organizationId: _type == 'INDIVIDUAL' ? null : _organizationId,
              token: widget.session.token,
            )
          : await widget.api.updateViewingServiceFee(
              rentalProfileId: id,
              viewingServiceFee: double.parse(_fee.text.trim()),
              token: widget.session.token,
            );
      if (mounted) Navigator.pop(context, result);
    } on TanteApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final memberships = <int, String>{};
    for (final member in widget.session.memberships) {
      final id = rentalProfileIdFrom(member['organizationId']);
      if (id != null &&
          id > 0 &&
          (!_sharedProfile || id == _currentOrganizationId)) {
        memberships[id] =
            member['organizationName']?.toString() ?? 'Organization $id';
      }
    }
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        title: Text(
          widget.package
              ? 'Choose a rental profile package'
              : 'Change viewing service fee',
        ),
        content: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.package) ...[
                  if (_sharedProfile) ...[
                    const Text(
                      'Changing to Individual or another organization is not supported here. Removing the organization could prevent its members from accessing this profile; ownership is not transferred.',
                    ),
                    const SizedBox(height: 12),
                  ],
                  DropdownButtonFormField<String>(
                    initialValue: _type,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Package'),
                    items: _packages.entries
                        .map(
                          (entry) => DropdownMenuItem(
                            value: entry.key,
                            enabled:
                                entry.key !=
                                    (widget.profile['subscriptionPackage'] ??
                                        widget.profile['type']) &&
                                !(_sharedProfile && entry.key == 'INDIVIDUAL'),
                            child: Text(
                              entry.key ==
                                      (widget.profile['subscriptionPackage'] ??
                                          widget.profile['type'])
                                  ? '${entry.value} (Current)'
                                  : entry.value,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: _saving
                        ? null
                        : (value) => setState(() {
                            _type = value;
                            _organizationId = null;
                          }),
                    validator: (value) =>
                        value == null ? 'Choose a package' : null,
                  ),
                  if (_type != null && _type != 'INDIVIDUAL') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      initialValue: _organizationId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Organization',
                      ),
                      items: memberships.entries
                          .map(
                            (entry) => DropdownMenuItem(
                              value: entry.key,
                              child: Text(entry.value),
                            ),
                          )
                          .toList(),
                      onChanged: _saving
                          ? null
                          : (value) => setState(() => _organizationId = value),
                      validator: (value) =>
                          value == null || !memberships.containsKey(value)
                          ? 'Select an organization'
                          : null,
                    ),
                    if (memberships.isEmpty)
                      Text(
                        _sharedProfile
                            ? 'The current organization is unavailable. Package changes require membership in that organization.'
                            : 'Basic, Business, and Enterprise packages require an organization membership. Create an organization first.',
                      ),
                  ],
                ] else
                  TextFormField(
                    controller: _fee,
                    enabled: !_saving,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Fee (TZS)'),
                    validator: (value) =>
                        RegExp(
                          r'^\d{1,10}(?:\.\d{1,2})?$',
                        ).hasMatch(value?.trim() ?? '')
                        ? null
                        : 'Enter a non-negative amount with up to 10 digits and two decimal places.',
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: Colors.red)),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _saving ? null : _submit,
            child: Text(
              _saving
                  ? 'Saving…'
                  : widget.package
                  ? 'Update package'
                  : 'Save viewing fee',
            ),
          ),
        ],
      ),
    );
  }
}
