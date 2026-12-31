import 'package:flutter/material.dart';
import '../../login.dart';
import '../../services/session_scope.dart';
import '../../services/tante_api.dart';
import '../../tante_colors.dart';
import '../landlord/widgets/lease_terms_editor.dart';
import 'agent_details_page.dart';

class UnitDetailsPage extends StatefulWidget {
  const UnitDetailsPage({super.key, required this.unitId, this.api});

  final int unitId;
  final TanteApi? api;

  @override
  State<UnitDetailsPage> createState() => _UnitDetailsPageState();
}

class _UnitDetailsPageState extends State<UnitDetailsPage> {
  late final TanteApi _api;
  late Future<RentalUnitDetails> _unitFuture;
  AuthSession? _session;
  List<Map<String, dynamic>> _agents = const [];
  List<Map<String, dynamic>> _unitBookings = const [];
  bool _profileLoading = false;
  bool _bookingsLoading = false;
  bool _bookingSubmitting = false;
  bool _applicationSubmitting = false;
  String? _profileError;
  String? _bookingsError;
  int _currentImage = 0;
  final PageController _galleryController = PageController();

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? TanteApi();
    _unitFuture = _api.getUnitDetails(widget.unitId);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final globalSession = SessionScope.maybeOf(context)?.session;
    if (_session == null && globalSession != null) {
      _session = globalSession;
    }
    _unitFuture.then((unit) {
      if (!mounted || _agents.isNotEmpty || _profileLoading) return;
      final session = _session;
      if (session == null) {
        _loadAgents(unit);
      } else {
        _loadAgentsAndBookings(unit, session);
      }
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _galleryController.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() {
      _currentImage = 0;
      _unitFuture = _api.getUnitDetails(widget.unitId);
    });
  }

  Future<void> _signInToListing(
    RentalUnitDetails unit, {
    bool continueToBooking = false,
  }) async {
    final session = await Navigator.pushNamed<AuthSession>(
      context,
      '/login',
      arguments: const LoginRouteArgs(returnToPreviousRoute: true),
    );
    if (!mounted || session == null) return;
    setState(() {
      _session = session;
      _agents = const [];
      _unitBookings = const [];
      _profileError = null;
      _bookingsError = null;
      _profileLoading = true;
    });
    await _loadAgentsAndBookings(unit, session);
    if (continueToBooking && mounted && _agents.isNotEmpty) {
      await _showViewingRequestDialog(unit);
    }
  }

  Future<void> _loadAgentsAndBookings(
    RentalUnitDetails unit,
    AuthSession session,
  ) async {
    await Future.wait([
      _loadAgents(unit, token: session.token),
      _loadUnitBookings(unit, session),
    ]);
  }

  Future<void> _loadAgents(RentalUnitDetails unit, {String? token}) async {
    setState(() {
      _agents = const [];
      _profileError = null;
      _profileLoading = true;
    });
    try {
      final loaded = <Map<String, dynamic>>[];
      TanteApiException? lastError;
      for (final agentId in unit.effectiveAgentIds) {
        try {
          loaded.add(await _api.getAgentProfileDetails(agentId, token));
        } on TanteApiException catch (error) {
          lastError = error;
        }
      }
      if (!mounted) return;
      setState(() {
        _agents = loaded;
        _profileError = lastError?.message;
      });
    } finally {
      if (mounted) setState(() => _profileLoading = false);
    }
  }

  Future<void> _loadUnitBookings(
    RentalUnitDetails unit,
    AuthSession session,
  ) async {
    if (!mounted) return;
    setState(() {
      _bookingsLoading = true;
      _bookingsError = null;
    });
    try {
      final allBookings = await _api.getTenantViewingBookings(
        session.userId,
        session.token,
      );
      if (!mounted) return;
      setState(() {
        _unitBookings = allBookings
            .where((b) => _agentIntId(b['unitId']) == unit.id)
            .toList();
      });
    } on TanteApiException catch (error) {
      if (mounted) setState(() => _bookingsError = error.message);
    } finally {
      if (mounted) setState(() => _bookingsLoading = false);
    }
  }

  Future<void> _scheduleViewing(RentalUnitDetails unit) async {
    if (_session == null) {
      await _signInToListing(unit, continueToBooking: true);
      return;
    }
    if (_agents.isEmpty) {
      await _showErrorPopup(
        'Unable to schedule viewing',
        _profileError ?? 'Agent details are still loading.',
      );
      return;
    }
    await _showViewingRequestDialog(unit);
  }

  Future<void> _applyForLease(RentalUnitDetails unit) async {
    if (_session == null) {
      await _signInToListing(unit);
      return;
    }
    if (_agents.isEmpty) {
      await _showErrorPopup(
        'Unable to apply',
        _profileError ?? 'Agent details are still loading.',
      );
      return;
    }
    late final List<Map<String, dynamic>> applications;
    try {
      applications = await _api.getLeaseApplicationsByRequester(
        _session!.userId,
        _session!.token,
      );
    } on TanteApiException catch (error) {
      await _showErrorPopup('Unable to check applications', error.message);
      return;
    }
    if (!mounted) return;
    final current = applications.where(
      (application) =>
          application['unitId']?.toString() == unit.id.toString() &&
          const {
            'DRAFT',
            'AWAITING_PAYMENT',
            'PAID',
          }.contains(application['status']),
    );
    if (current.isNotEmpty) {
      await _showErrorPopup(
        'Application already submitted',
        'You already have an active application for this unit.',
      );
      return;
    }
    final firstName = TextEditingController();
    final lastName = TextEditingController();
    final idNumber = TextEditingController();
    final notes = TextEditingController();
    int? selectedAgentId;
    final result = await showDialog<_LeaseApplicationForm>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Apply for lease'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: selectedAgentId,
                  decoration: const InputDecoration(
                    labelText: 'Choose an agent',
                  ),
                  items: _agents
                      .map((agent) {
                        final id = _agentIntId(agent['id']);
                        return DropdownMenuItem<int>(
                          value: id,
                          child: Text(agent['name']?.toString() ?? 'Agent'),
                        );
                      })
                      .where((item) => item.value != null)
                      .toList(),
                  onChanged: (value) => update(() => selectedAgentId = value),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: firstName,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'First name'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: lastName,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Last name'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: idNumber,
                  decoration: const InputDecoration(
                    labelText: 'ID number (optional)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notes,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
                  ),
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
              onPressed: () {
                if (selectedAgentId == null ||
                    firstName.text.trim().isEmpty ||
                    lastName.text.trim().isEmpty) {
                  return;
                }
                Navigator.pop(
                  context,
                  _LeaseApplicationForm(
                    agentId: selectedAgentId!,
                    firstName: firstName.text.trim(),
                    lastName: lastName.text.trim(),
                    idNumber: idNumber.text.trim(),
                    notes: notes.text.trim(),
                  ),
                );
              },
              child: const Text('Submit application'),
            ),
          ],
        ),
      ),
    );
    firstName.dispose();
    lastName.dispose();
    idNumber.dispose();
    notes.dispose();
    if (result == null || !mounted) return;
    setState(() => _applicationSubmitting = true);
    try {
      await _api.createLeaseApplication(
        rentalProfileId: result.agentId,
        unitId: unit.id,
        requesterUserAccountId: _session!.userId,
        requesterPhoneNumber: _session!.phoneNumber,
        firstName: result.firstName,
        lastName: result.lastName,
        idNumber: result.idNumber,
        notes: result.notes,
        token: _session!.token,
      );
      if (mounted) {
        await _showErrorPopup(
          'Application submitted',
          'Your application was sent to the agent for review.',
        );
      }
    } on TanteApiException catch (error) {
      await _showErrorPopup('Application failed', error.message);
    } finally {
      if (mounted) setState(() => _applicationSubmitting = false);
    }
  }

  Future<void> _showErrorPopup(String title, String message) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.error_outline, color: Colors.red),
        title: Text(title),
        content: SelectableText(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _showViewingRequestDialog(RentalUnitDetails unit) async {
    final selectableAgents = _agents
        .where((agent) => _agentServiceFee(agent) != null)
        .toList();
    if (selectableAgents.isEmpty) {
      await _showErrorPopup(
        'Viewing fee unavailable',
        'The viewing fee is unavailable. Please try again later.',
      );
      return;
    }

    var selectedAgent = selectableAgents.length == 1
        ? selectableAgents.first
        : null;
    DateTime? startTime;
    var notes = '';
    String? dialogError;
    final phoneNumber = _session?.phoneNumber.trim() ?? '';
    final formKey = GlobalKey<FormState>();
    final shouldSubmit = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final fee = selectedAgent == null
              ? null
              : _agentServiceFee(selectedAgent!);
          return AlertDialog(
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 24,
            ),
            title: const Text('Request a viewing'),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (dialogError != null) ...[
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFFCA5A5)),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.error_outline,
                                color: Colors.red,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  dialogError!,
                                  style: const TextStyle(color: Colors.red),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      Text('Request a time to see Unit ${unit.unitNumber}.'),
                      const SizedBox(height: 12),
                      const Text(
                        'Choose an agent',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      ...selectableAgents.map((agent) {
                        final agentId = _agentIntId(agent['id']);
                        final agentFee = _agentServiceFee(agent)!;
                        final selectedId = selectedAgent == null
                            ? null
                            : _agentIntId(selectedAgent!['id']);
                        final isSelected =
                            agentId != null && agentId == selectedId;
                        return Card(
                          margin: const EdgeInsets.only(bottom: 6),
                          child: ListTile(
                            dense: true,
                            leading: Icon(
                              isSelected
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_off,
                              color: isSelected
                                  ? TanteColors.green
                                  : TanteColors.mutedText,
                            ),
                            title: Text(
                              agent['name']?.toString() ?? 'Agent',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(_formatRent(agentFee)),
                            onTap: () => setDialogState(() {
                              selectedAgent = agent;
                              dialogError = null;
                            }),
                          ),
                        );
                      }),
                      if (fee != null) ...[
                        const SizedBox(height: 4),
                        Text('Viewing fee: ${_formatRent(fee)}'),
                      ],
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: phoneNumber,
                        readOnly: true,
                        decoration: const InputDecoration(
                          labelText: 'Phone number',
                          prefixIcon: Icon(Icons.phone_outlined),
                        ),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? 'Phone number is required.'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final now = DateTime.now();
                          final date = await showDatePicker(
                            context: context,
                            initialDate: startTime ?? now,
                            firstDate: DateTime(now.year, now.month, now.day),
                            lastDate: DateTime(now.year + 2),
                          );
                          if (date == null || !context.mounted) return;
                          final time = await showTimePicker(
                            context: context,
                            initialTime: startTime == null
                                ? const TimeOfDay(hour: 10, minute: 0)
                                : TimeOfDay.fromDateTime(startTime!),
                          );
                          if (time == null) return;
                          setDialogState(() {
                            startTime = DateTime(
                              date.year,
                              date.month,
                              date.day,
                              time.hour,
                              time.minute,
                            );
                            dialogError = null;
                          });
                        },
                        icon: const Icon(Icons.calendar_month_outlined),
                        label: Text(
                          startTime == null
                              ? 'Choose date and time'
                              : _formatDateTime(startTime!),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        maxLength: 500,
                        maxLines: 3,
                        onChanged: (value) => notes = value,
                        decoration: const InputDecoration(
                          labelText: 'Note to the property manager (optional)',
                          alignLabelWithHint: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _bookingSubmitting
                                  ? null
                                  : () => Navigator.pop(dialogContext, false),
                              child: const Text('Cancel'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton(
                              onPressed: _bookingSubmitting
                                  ? null
                                  : () {
                                      if (selectedAgent == null) {
                                        setDialogState(
                                          () => dialogError =
                                              'Choose an agent first.',
                                        );
                                        return;
                                      }
                                      if (startTime == null) {
                                        setDialogState(
                                          () => dialogError =
                                              'Choose a date and time.',
                                        );
                                        return;
                                      }
                                      if (startTime!.isBefore(DateTime.now())) {
                                        setDialogState(
                                          () => dialogError =
                                              'Choose a future date and time.',
                                        );
                                        return;
                                      }
                                      if (formKey.currentState!.validate()) {
                                        Navigator.pop(dialogContext, true);
                                      }
                                    },
                              child: const Text('Send request'),
                            ),
                          ),
                        ],
                      ),
                      if (_bookingsLoading ||
                          _bookingsError != null ||
                          _unitBookings.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        const Text(
                          'Your viewing requests',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        if (_bookingsLoading)
                          const Center(
                            child: Padding(
                              padding: EdgeInsets.all(8),
                              child: CircularProgressIndicator(),
                            ),
                          )
                        else if (_bookingsError != null) ...[
                          Text(
                            _bookingsError!,
                            style: const TextStyle(color: Colors.red),
                          ),
                          TextButton(
                            onPressed: _session == null
                                ? null
                                : () => _loadUnitBookings(unit, _session!),
                            child: const Text('Retry bookings'),
                          ),
                        ] else
                          ..._unitBookings.map((booking) {
                            final status =
                                booking['status']?.toString() ?? 'PENDING';
                            final paymentStatus =
                                booking['paymentStatus']?.toString() ?? '';
                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.grey.shade200),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    booking['reference']?.toString() ??
                                        'Viewing request',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Time: ${_formatIsoDateTime(booking['startTime'])}',
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      _coloredStatusChip(status),
                                      if (paymentStatus.isNotEmpty &&
                                          paymentStatus != 'NOT_REQUIRED')
                                        _coloredStatusChip(paymentStatus),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
    final chosenAgent = selectedAgent;
    if (shouldSubmit != true ||
        startTime == null ||
        chosenAgent == null ||
        !mounted) {
      return;
    }

    final session = _session;
    if (session == null) return;
    final chosenAgentId = _agentIntId(chosenAgent['id']);
    final chosenServiceFee = _agentServiceFee(chosenAgent);
    if (chosenServiceFee == null ||
        chosenAgentId == null ||
        !unit.effectiveAgentIds.contains(chosenAgentId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a valid listing agent.')),
      );
      return;
    }

    setState(() => _bookingSubmitting = true);
    try {
      final booking = await _api.createViewingBooking(
        rentalProfileId: chosenAgentId,
        unitId: unit.id,
        startTime: startTime!,
        requesterUserAccountId: session.userId,
        requesterPhoneNumber: session.phoneNumber,
        serviceFee: chosenServiceFee,
        token: session.token,
        notes: notes,
      );
      if (!mounted) return;
      final reference = booking['reference']?.toString();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            reference == null || reference.isEmpty
                ? 'Viewing request sent. The property manager will follow up.'
                : 'Viewing request sent. Reference: $reference',
          ),
        ),
      );
      await _loadUnitBookings(unit, session);
    } on TanteApiException catch (error) {
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(Icons.error_outline, color: Colors.red),
            title: const Text('Viewing request failed'),
            content: SelectableText(error.message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
            ],
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _bookingSubmitting = false);
    }
  }

  int? _agentIntId(Object? value) =>
      value is num ? value.toInt() : int.tryParse(value?.toString() ?? '');

  double? _agentServiceFee(Map<String, dynamic> agent) {
    final value = agent['viewingServiceFee'];
    if (value is num) return value.toDouble();
    return value == null ? null : double.tryParse(value.toString());
  }

  String _formatIsoDateTime(Object? raw) {
    final text = raw?.toString() ?? '';
    final parsed = DateTime.tryParse(text);
    if (parsed == null) return text.isEmpty ? 'Not provided' : text;
    return _formatDateTime(parsed.toLocal());
  }

  String _formatDateTime(DateTime value) {
    final date = MaterialLocalizations.of(context).formatMediumDate(value);
    final time = MaterialLocalizations.of(
      context,
    ).formatTimeOfDay(TimeOfDay.fromDateTime(value));
    return '$date at $time';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Home details'),
        leading: ModalRoute.of(context)?.canPop == true
            ? IconButton(
                tooltip: 'Back',
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.arrow_back_rounded),
              )
            : null,
      ),
      body: FutureBuilder<RentalUnitDetails>(
        future: _unitFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _buildError(snapshot.error);
          }
          final unit = snapshot.data;
          if (unit == null) {
            return _buildUnavailable();
          }
          return _buildDetails(unit);
        },
      ),
    );
  }

  Widget _buildError(Object? error) {
    final message = error is TanteApiException
        ? error.message
        : 'Could not load this listing. Check your connection and try again.';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.wifi_off_rounded,
              color: TanteColors.mutedText,
              size: 44,
            ),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _reload,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUnavailable() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.home_outlined,
              color: TanteColors.mutedText,
              size: 44,
            ),
            const SizedBox(height: 12),
            const Text('This listing is no longer available.'),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => Navigator.maybePop(context),
              child: const Text('Back to listings'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetails(RentalUnitDetails unit) {
    final address = unit.address.isEmpty
        ? 'Location available on request'
        : unit.address.join(', ');
    final title = '${unit.propertyName} | Unit ${unit.unitNumber}';
    final description = unit.propertyDescription?.trim();
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 32),
      children: [
        _buildGallery(unit),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        '${_formatRent(unit.rentAmount)} / month',
                        style: const TextStyle(
                          color: TanteColors.green,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    _statusBadge(unit.status),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: TanteColors.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 19,
                      color: TanteColors.mutedText,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        address,
                        style: const TextStyle(color: TanteColors.mutedText),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (description == null || description.isEmpty)
                  const Text(
                    'Contact the rental manager to learn more about this home.',
                    style: TextStyle(height: 1.5),
                  )
                else
                  RichHtmlContent(html: sanitizeRichHtml(description)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Unit details',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                _detailRow('Unit type', _formatLabel(unit.type)),
                _detailRow('Bedrooms', '${unit.bedrooms}'),
                _detailRow('Bathrooms', '${unit.bathrooms}'),
                _detailRow('Parking spaces', '${unit.parkingSpaces}'),
                _detailRow(
                  'Room size',
                  unit.roomSize == null
                      ? 'Not provided'
                      : '${unit.roomSize} ${unit.sizeUnit ?? ''}'.trim(),
                ),
                _detailRow('Building / block number', '${unit.buildingNumber}'),
                if (unit.buildingName.isNotEmpty)
                  _detailRow('Building', unit.buildingName),
                _detailRow('Floor number', '${unit.floorNumber}', last: true),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.storefront_outlined,
                      color: TanteColors.green,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Available agents',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_session == null &&
                    !_profileLoading &&
                    _agents.isEmpty) ...[
                  OutlinedButton(
                    onPressed: () => _signInToListing(unit),
                    child: const Text('Sign in'),
                  ),
                ] else if (_profileLoading) ...[
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: CircularProgressIndicator(),
                    ),
                  ),
                ] else if (_profileError != null) ...[
                  Text(
                    _profileError!,
                    style: const TextStyle(color: Colors.red),
                  ),
                  TextButton(
                    onPressed: () => _loadAgents(unit, token: _session?.token),
                    child: const Text('Try loading agent details again'),
                  ),
                ],
                if (_agents.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F9FF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBAE6FD)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_agents.length} agent${_agents.length == 1 ? '' : 's'} available',
                          style: const TextStyle(
                            color: TanteColors.navy,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ..._agents.map((agent) {
                          final agentId = _agentIntId(agent['id']);
                          final name = agent['name']?.toString() ?? 'Agent';
                          final fee = _agentServiceFee(agent);
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(
                              child: Text(
                                name.trim().isEmpty
                                    ? '?'
                                    : name.trim()[0].toUpperCase(),
                              ),
                            ),
                            title: Text(name),
                            subtitle: Text(
                              'Viewing fee: ${fee == null ? 'Not available' : _formatRent(fee)}'
                              '${(agent['phoneNumber']?.toString() ?? '').isEmpty ? '' : '\n${agent['phoneNumber']}'}',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: agentId == null
                                ? null
                                : () => Navigator.of(context).push<void>(
                                    MaterialPageRoute(
                                      builder: (_) => AgentDetailsPage(
                                        agentId: agentId,
                                        api: _api,
                                        token: _session?.token,
                                      ),
                                    ),
                                  ),
                          );
                        }),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _bookingSubmitting
                        ? null
                        : () => _scheduleViewing(unit),
                    icon: const Icon(Icons.event_available_outlined),
                    label: Text(
                      _bookingSubmitting
                          ? 'Sending request...'
                          : 'Book viewing',
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _applicationSubmitting
                        ? null
                        : () => _applyForLease(unit),
                    icon: const Icon(Icons.assignment_outlined),
                    label: Text(
                      _applicationSubmitting
                          ? 'Submitting application...'
                          : _session == null
                          ? 'Sign in to apply for lease'
                          : 'Apply for lease',
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Virtual viewing is coming soon.'),
                      ),
                    ),
                    child: const Text('Virtual viewing'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGallery(RentalUnitDetails unit) {
    final images = unit.orderedImages;
    if (images.isEmpty) {
      return Container(
        height: 230,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: const LinearGradient(
            colors: [Color(0xFFCCFBF1), Color(0xFF99F6E4)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.apartment_rounded,
                size: 54,
                color: TanteColors.navy,
              ),
              const SizedBox(height: 8),
              Text(
                'No images available for Unit ${unit.unitNumber}',
                style: const TextStyle(
                  color: TanteColors.navy,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final activeIndex = _currentImage.clamp(0, images.length - 1);
    final selectedImage = images[activeIndex];
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                height: 260,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PageView.builder(
                      controller: _galleryController,
                      itemCount: images.length,
                      onPageChanged: (index) =>
                          setState(() => _currentImage = index),
                      itemBuilder: (context, index) => GestureDetector(
                        onTap: () => _openFullScreenGallery(images, index),
                        child: Image.network(
                          images[index].url,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              Container(
                                color: const Color(0xFFE2E8F0),
                                child: const Center(
                                  child: Icon(
                                    Icons.broken_image_outlined,
                                    color: TanteColors.mutedText,
                                    size: 44,
                                  ),
                                ),
                              ),
                        ),
                      ),
                    ),
                    if (images.length > 1)
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            child: Text(
                              '${activeIndex + 1} / ${images.length}',
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (images.length > 1) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 64,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: images.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final isSelected = index == activeIndex;
                    return GestureDetector(
                      key: ValueKey('unit-gallery-thumb-$index'),
                      onTap: () {
                        setState(() => _currentImage = index);
                        _galleryController.animateToPage(
                          index,
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOut,
                        );
                      },
                      child: Container(
                        width: 72,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isSelected
                                ? TanteColors.green
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(7),
                          child: Image.network(
                            images[index].url,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              color: const Color(0xFFE2E8F0),
                              child: const Icon(
                                Icons.broken_image_outlined,
                                size: 20,
                                color: TanteColors.mutedText,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  selectedImage.primaryImage
                      ? 'Primary photo'
                      : 'Property photo',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Chip(
                  label: Text(
                    '${images.length} photo${images.length == 1 ? '' : 's'}',
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openFullScreenGallery(
    List<RentalUnitImage> images,
    int initialIndex,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        var currentIndex = initialIndex;
        return StatefulBuilder(
          builder: (context, setDialogState) => Dialog.fullscreen(
            backgroundColor: Colors.black,
            child: Stack(
              children: [
                PageView.builder(
                  controller: PageController(initialPage: initialIndex),
                  itemCount: images.length,
                  onPageChanged: (index) =>
                      setDialogState(() => currentIndex = index),
                  itemBuilder: (context, index) => InteractiveViewer(
                    child: Center(
                      child: Image.network(
                        images[index].url,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.broken_image_outlined,
                          color: Colors.white54,
                          size: 56,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 16,
                  right: 16,
                  child: IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black54,
                    ),
                    onPressed: () => Navigator.pop(dialogContext),
                    icon: const Icon(Icons.close, color: Colors.white),
                  ),
                ),
                Positioned(
                  bottom: 24,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: Text(
                          '${currentIndex + 1} / ${images.length}',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _coloredStatusChip(String status) {
    final color = switch (status.toUpperCase()) {
      'PENDING' || 'AWAITING_PAYMENT' => Colors.orange,
      'CONFIRMED' => Colors.blue,
      'CLOSED' || 'PAID' => Colors.green,
      'RESCHEDULED' || 'REFUNDED' => Colors.purple,
      'REJECTED' || 'FAILED' => Colors.red,
      _ => Colors.blueGrey,
    };
    return Chip(
      label: Text(_formatLabel(status)),
      visualDensity: VisualDensity.compact,
      side: BorderSide(color: color.withValues(alpha: 0.3)),
      backgroundColor: color.withValues(alpha: 0.12),
      labelStyle: TextStyle(color: color.shade800, fontWeight: FontWeight.w600),
    );
  }

  Widget _statusBadge(String? status) {
    final available = status == 'AVAILABLE';
    return Chip(
      label: Text(_formatLabel(status)),
      backgroundColor: available
          ? const Color(0xFFE7F7ED)
          : const Color(0xFFFFF3D6),
      labelStyle: TextStyle(
        color: available ? const Color(0xFF147A43) : const Color(0xFF805A00),
        fontWeight: FontWeight.w600,
      ),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _detailRow(String label, String value, {bool last = false}) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(color: TanteColors.mutedText),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    color: TanteColors.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!last) const Divider(height: 1),
      ],
    );
  }

  String _formatRent(double amount) {
    final digits = amount.round().toString();
    final grouped = digits.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return 'TSh $grouped';
  }

  String _formatLabel(String? value) {
    if (value == null || value.isEmpty) return 'Not provided';
    return value
        .toLowerCase()
        .split('_')
        .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
        .join(' ');
  }
}

class _LeaseApplicationForm {
  const _LeaseApplicationForm({
    required this.agentId,
    required this.firstName,
    required this.lastName,
    required this.idNumber,
    required this.notes,
  });

  final int agentId;
  final String firstName;
  final String lastName;
  final String idNumber;
  final String notes;
}
