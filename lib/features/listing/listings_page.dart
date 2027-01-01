import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../login.dart';
import '../../services/session_scope.dart';
import '../../services/tante_api.dart';
import '../../tante_colors.dart';

class ListingsPage extends StatefulWidget {
  const ListingsPage({super.key, this.initialFilters = const {}, this.api});

  final Map<String, String> initialFilters;
  final TanteApi? api;

  @override
  State<ListingsPage> createState() => _ListingsPageState();
}

class _ListingsPageState extends State<ListingsPage> {
  late final TanteApi _api;
  late final TextEditingController _locationController;
  late final TextEditingController _minRentController;
  late final TextEditingController _maxRentController;
  late String _type;
  late String _minBedrooms;
  String _direction = 'asc';
  List<RentalListing> _listings = const [];
  int _totalElements = 0;
  int _pageNumber = 0;
  int _loadRequestId = 0;
  bool _isLoading = true;
  bool _showAdvancedFilters = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? TanteApi();
    _locationController = TextEditingController(
      text:
          widget.initialFilters['location'] ??
          widget.initialFilters['city'] ??
          '',
    );
    _minRentController = TextEditingController(
      text: widget.initialFilters['minRent'] ?? '',
    );
    _maxRentController = TextEditingController(
      text: widget.initialFilters['maxRent'] ?? '',
    );
    _type = widget.initialFilters['type'] ?? '';
    _minBedrooms = '';
    _loadListings();
  }

  @override
  void dispose() {
    _locationController.dispose();
    _minRentController.dispose();
    _maxRentController.dispose();
    super.dispose();
  }

  Future<void> _loadListings() async {
    final requestId = ++_loadRequestId;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final page = await _api.getListedUnits(
        page: _pageNumber,
        location: _locationController.text,
        type: _type,
        minBedrooms: int.tryParse(_minBedrooms) ?? 0,
        minRent: _minRentController.text.trim(),
        maxRent: _maxRentController.text.trim(),
        direction: _direction,
      );
      if (!mounted || requestId != _loadRequestId) return;
      setState(() {
        _listings = page.items;
        _totalElements = page.totalElements;
      });
    } on TanteApiException catch (error) {
      if (mounted && requestId == _loadRequestId) {
        setState(() => _errorMessage = error.message);
      }
    } finally {
      if (mounted && requestId == _loadRequestId) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _applyFilters() {
    setState(() => _pageNumber = 0);
    _loadListings();
  }

  void _clearFilters() {
    _locationController.clear();
    _minRentController.clear();
    _maxRentController.clear();
    setState(() {
      _type = '';
      _minBedrooms = '';
      _direction = 'asc';
      _pageNumber = 0;
    });
    _loadListings();
  }

  void _changePage(int offset) {
    setState(() => _pageNumber += offset);
    _loadListings();
  }

  Future<void> _startRentalUnitFlow() async {
    final role = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Who are you?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: TanteColors.navy,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              onPressed: () => Navigator.pop(dialogContext, 'Agent'),
              icon: const Icon(Icons.support_agent_rounded),
              label: const Text('Agent'),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF147A43),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              onPressed: () => Navigator.pop(dialogContext, 'Landlord'),
              icon: const Icon(Icons.home_work_outlined),
              label: const Text('Owner'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (!mounted || role == null) return;
    final controller = SessionScope.maybeOf(context);
    final session = controller?.session;
    if (session == null) {
      Navigator.pushNamed(
        context,
        '/login',
        arguments: LoginRouteArgs(
          redirectRole: role,
          redirectRoute: '/create-rental-unit',
        ),
      );
      return;
    }
    final selectedSession = sessionWithRole(session, role);
    controller?.setSession(selectedSession);
    Navigator.pushNamed(
      context,
      '/create-rental-unit',
      arguments: selectedSession,
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalPages = (_totalElements / 12).ceil();
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: TanteColors.navy,
        leading: ModalRoute.of(context)?.canPop == true
            ? IconButton(
                tooltip: 'Back',
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.arrow_back_rounded),
              )
            : null,
        title: const Text(
          'ListingApp',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          TextButton.icon(
            onPressed: _startRentalUnitFlow,
            icon: const Icon(Icons.add_home_work_outlined),
            label: const Text('Add home'),
          ),
          Builder(
            builder: (context) {
              final session = SessionScope.maybeOf(context)?.session;
              return IconButton(
                tooltip: 'Switch service',
                onPressed: () {
                  if (session != null) {
                    showServiceSwitcher(
                      context: context,
                      session: session,
                      currentService: TanteService.listing,
                    );
                  } else {
                    Navigator.pushNamed(
                      context,
                      '/login',
                      arguments: const LoginRouteArgs(),
                    );
                  }
                },
                icon: const Icon(Icons.apps_rounded),
              );
            },
          ),
          if (SessionScope.maybeOf(context)?.session == null)
            IconButton(
              tooltip: 'Login',
              onPressed: () => Navigator.pushNamed(
                context,
                '/login',
                arguments: const LoginRouteArgs(),
              ),
              icon: const Icon(Icons.login_rounded),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
        children: [
          Text(
            'Homes for rent',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          _buildFilters(),
          const SizedBox(height: 18),
          if (_isLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_errorMessage != null)
            _buildError()
          else if (_listings.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 36),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.home_outlined,
                      size: 44,
                      color: TanteColors.mutedText,
                    ),
                    SizedBox(height: 8),
                    Text(
                      'No homes match those filters yet. Try adjusting your search.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          else ...[
            ..._listings.asMap().entries.map(
              (entry) => ListingCard(
                listing: entry.value,
                index: entry.key,
                onOpen: () => Navigator.pushNamed(
                  context,
                  '/unit-details',
                  arguments: entry.value.id,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton(
                  onPressed: _pageNumber > 0 ? () => _changePage(-1) : null,
                  child: const Text('Previous'),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Text(
                    '${_pageNumber + 1} of ${totalPages == 0 ? 1 : totalPages}',
                  ),
                ),
                OutlinedButton(
                  onPressed: _pageNumber + 1 < totalPages
                      ? () => _changePage(1)
                      : null,
                  child: const Text('Next'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFilters() {
    final theme = Theme.of(context);
    final fieldStyle = theme.textTheme.bodyMedium;
    return Theme(
      data: theme.copyWith(
        inputDecorationTheme: theme.inputDecorationTheme.copyWith(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 8,
          ),
          labelStyle: const TextStyle(fontSize: 13),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 40,
            minHeight: 40,
          ),
        ),
      ),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            children: [
              TextField(
                controller: _locationController,
                style: fieldStyle,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _applyFilters(),
                decoration: const InputDecoration(
                  labelText: 'Location',
                  hintText: 'Any location',
                  prefixIcon: Icon(Icons.location_on_outlined, size: 18),
                ),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: _type,
                style: fieldStyle,
                decoration: const InputDecoration(labelText: 'Unit type'),
                items: const [
                  DropdownMenuItem(value: '', child: Text('Any type')),
                  DropdownMenuItem(value: 'FLAT', child: Text('Flat')),
                  DropdownMenuItem(value: 'HOUSE', child: Text('House')),
                  DropdownMenuItem(value: 'ROOM', child: Text('Room')),
                  DropdownMenuItem(value: 'OFFICE', child: Text('Office')),
                  DropdownMenuItem(value: 'SHOP', child: Text('Shop')),
                ],
                onChanged: (value) => setState(() => _type = value ?? ''),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    textStyle: const TextStyle(fontSize: 13),
                    iconSize: 18,
                  ),
                  onPressed: () => setState(
                    () => _showAdvancedFilters = !_showAdvancedFilters,
                  ),
                  icon: Icon(
                    _showAdvancedFilters
                        ? Icons.filter_list_off_rounded
                        : Icons.filter_list_rounded,
                  ),
                  label: Text(
                    _showAdvancedFilters ? 'Fewer filters' : 'More filters',
                  ),
                ),
              ),
              if (_showAdvancedFilters) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _minBedrooms,
                  style: fieldStyle,
                  decoration: const InputDecoration(labelText: 'Bedrooms'),
                  items: const [
                    DropdownMenuItem(value: '', child: Text('Any')),
                    DropdownMenuItem(value: '1', child: Text('1+')),
                    DropdownMenuItem(value: '2', child: Text('2+')),
                    DropdownMenuItem(value: '3', child: Text('3+')),
                    DropdownMenuItem(value: '4', child: Text('4+')),
                    DropdownMenuItem(value: '5', child: Text('5+')),
                  ],
                  onChanged: (value) =>
                      setState(() => _minBedrooms = value ?? ''),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _minRentController,
                        style: fieldStyle,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Min. rent (TZS)',
                          hintText: '0',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _maxRentController,
                        style: fieldStyle,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Max. rent (TZS)',
                          hintText: 'No limit',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _direction,
                  style: fieldStyle,
                  decoration: const InputDecoration(labelText: 'Sort by'),
                  items: const [
                    DropdownMenuItem(
                      value: 'asc',
                      child: Text('Rent: low to high'),
                    ),
                    DropdownMenuItem(
                      value: 'desc',
                      child: Text('Rent: high to low'),
                    ),
                  ],
                  onChanged: (value) =>
                      setState(() => _direction = value ?? 'asc'),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    flex: 1,
                    child: OutlinedButton(
                      onPressed: _isLoading ? null : _clearFilters,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        visualDensity: VisualDensity.compact,
                        textStyle: const TextStyle(fontSize: 12),
                      ),
                      child: const Text('Clear filters'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _isLoading ? null : _applyFilters,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        visualDensity: VisualDensity.compact,
                        textStyle: const TextStyle(fontSize: 13),
                      ),
                      icon: const Icon(Icons.search_rounded, size: 18),
                      label: const Text('Search homes'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildError() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Icon(
              Icons.wifi_off_rounded,
              color: TanteColors.mutedText,
              size: 36,
            ),
            const SizedBox(height: 10),
            Text(_errorMessage!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _loadListings,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class ListingCard extends StatelessWidget {
  const ListingCard({
    super.key,
    required this.listing,
    required this.index,
    required this.onOpen,
  });

  final RentalListing listing;
  final int index;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final location = [
      listing.streetName,
      listing.city,
      listing.region,
    ].where((part) => part.isNotEmpty).join(', ');
    final title = '${listing.propertyName} | Unit ${listing.unitNumber}';
    final coverImage = listing.coverImage;
    final colors = [
      const [Color(0xFFCCFBF1), Color(0xFF99F6E4)],
      const [Color(0xFFFEF3C7), Color(0xFFFCD34D)],
      const [Color(0xFFDBEAFE), Color(0xFFBFDBFE)],
      const [Color(0xFFF1F5F9), Color(0xFFCBD5E1)],
    ][index % 4];
    final placeholder = Container(
      height: 180,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            left: 28,
            bottom: -34,
            child: Container(
              width: 145,
              height: 145,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .45),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(100),
                ),
              ),
            ),
          ),
          Positioned(
            right: 24,
            bottom: 8,
            child: Text(
              listing.unitNumber,
              style: TextStyle(
                color: TanteColors.navy.withValues(alpha: .55),
                fontSize: 56,
                fontWeight: FontWeight.w300,
              ),
            ),
          ),
          Center(
            child: Icon(
              Icons.apartment_rounded,
              size: 58,
              color: TanteColors.navy.withValues(alpha: .25),
            ),
          ),
        ],
      ),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 180,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (coverImage != null)
                    Image.network(
                      coverImage.url,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => placeholder,
                    )
                  else
                    placeholder,
                  Positioned(
                    left: 14,
                    top: 14,
                    child: Chip(
                      label: Text(_formatLabel(listing.status)),
                      backgroundColor: Colors.white.withValues(alpha: .9),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Chip(
                        label: Text(_formatLabel(listing.type)),
                        backgroundColor: const Color(0xFFCCFBF1),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 17,
                        color: TanteColors.mutedText,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          location.isEmpty
                              ? 'Location available on request'
                              : location,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: TanteColors.mutedText),
                        ),
                      ),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Divider(height: 1),
                  ),
                  Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      _listingStat(
                        Icons.bed_outlined,
                        '${listing.bedrooms} bed',
                      ),
                      _listingStat(
                        Icons.bathtub_outlined,
                        '${listing.bathrooms} bath',
                      ),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.only(top: 14),
                    child: Divider(height: 1),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              text: _formatRent(listing.rentAmount),
                              style: const TextStyle(
                                color: TanteColors.green,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                              children: const [
                                TextSpan(
                                  text: ' / month',
                                  style: TextStyle(
                                    color: TanteColors.mutedText,
                                    fontSize: 12,
                                    fontWeight: FontWeight.normal,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: onOpen,
                          icon: const Icon(Icons.arrow_forward_rounded),
                          label: const Text('Details'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _listingStat(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17, color: TanteColors.mutedText),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(color: TanteColors.mutedText)),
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

  String _formatLabel(String value) {
    return value
        .replaceAll('_', ' ')
        .split(' ')
        .where((word) => word.isNotEmpty)
        .map(
          (word) =>
              '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}',
        )
        .join(' ');
  }
}
