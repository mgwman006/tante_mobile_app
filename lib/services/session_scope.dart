import 'package:flutter/material.dart';
import 'package:tante/services/tante_api.dart';

enum TanteService { listing, agent, owner, tenant }

class SessionController extends ChangeNotifier {
  AuthSession? _session;

  AuthSession? get session => _session;

  void setSession(AuthSession? session) {
    _session = session;
    notifyListeners();
  }

  void clear() {
    if (_session == null) return;
    _session = null;
    notifyListeners();
  }
}

class SessionScope extends InheritedNotifier<SessionController> {
  const SessionScope({
    super.key,
    required SessionController controller,
    required super.child,
  }) : super(notifier: controller);

  static SessionController? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<SessionScope>()?.notifier;
  }
}

AuthSession sessionWithRole(AuthSession session, String role) {
  return AuthSession(
    phoneNumber: session.phoneNumber,
    token: session.token,
    userId: session.userId,
    role: role,
    email: session.email,
    memberships: session.memberships,
  );
}

Future<void> showServiceSwitcher({
  required BuildContext context,
  required AuthSession session,
  required TanteService currentService,
}) async {
  final selected = await showModalBottomSheet<TanteService>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Switch service',
              style: Theme.of(
                sheetContext,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              session.phoneNumber,
              style: Theme.of(sheetContext).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            _serviceTile(
              sheetContext,
              service: TanteService.listing,
              currentService: currentService,
              icon: Icons.search_rounded,
              title: 'ListingApp',
              subtitle: 'Browse available properties and book viewings',
            ),
            _serviceTile(
              sheetContext,
              service: TanteService.agent,
              currentService: currentService,
              icon: Icons.badge_outlined,
              title: 'AgentApp',
              subtitle:
                  'Manage agent properties, leases, applications, and viewings',
            ),
            _serviceTile(
              sheetContext,
              service: TanteService.tenant,
              currentService: currentService,
              icon: Icons.key_rounded,
              title: 'TenantApp',
              subtitle: 'Leases, invitations, payments, and viewings',
            ),
            _serviceTile(
              sheetContext,
              service: TanteService.owner,
              currentService: currentService,
              icon: Icons.apartment_rounded,
              title: 'OwnerApp',
              subtitle:
                  'Manage your rental properties, units, leases, and viewings',
            ),
          ],
        ),
      ),
    ),
  );

  if (!context.mounted || selected == null || selected == currentService) {
    return;
  }

  switch (selected) {
    case TanteService.listing:
      Navigator.pushNamed(context, '/listings');
    case TanteService.agent:
      final agentSession = sessionWithRole(session, 'Agent');
      SessionScope.maybeOf(context)?.setSession(agentSession);
      Navigator.pushNamedAndRemoveUntil(
        context,
        '/home',
        (route) => false,
        arguments: agentSession,
      );
    case TanteService.tenant:
      final tenantSession = sessionWithRole(session, 'Tenant');
      SessionScope.maybeOf(context)?.setSession(tenantSession);
      Navigator.pushNamedAndRemoveUntil(
        context,
        '/home',
        (route) => false,
        arguments: tenantSession,
      );
    case TanteService.owner:
      final ownerSession = sessionWithRole(session, 'Landlord');
      SessionScope.maybeOf(context)?.setSession(ownerSession);
      Navigator.pushNamedAndRemoveUntil(
        context,
        '/home',
        (route) => false,
        arguments: ownerSession,
      );
  }
}

Widget _serviceTile(
  BuildContext context, {
  required TanteService service,
  required TanteService currentService,
  required IconData icon,
  required String title,
  required String subtitle,
}) {
  final isCurrent = service == currentService;
  return Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      leading: CircleAvatar(
        backgroundColor: isCurrent
            ? const Color(0xFFE7F8E7)
            : const Color(0xFFF1F5F9),
        child: Icon(
          icon,
          color: isCurrent ? const Color(0xFF19A75C) : const Color(0xFF102F4C),
        ),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle),
      trailing: isCurrent
          ? const Icon(Icons.check_circle_rounded, color: Color(0xFF19A75C))
          : const Icon(Icons.chevron_right_rounded),
      onTap: () => Navigator.pop(context, service),
    ),
  );
}

class ServicePickerPage extends StatelessWidget {
  const ServicePickerPage({super.key, required this.session});

  final AuthSession session;

  void _openService(BuildContext context, TanteService service) {
    switch (service) {
      case TanteService.listing:
        Navigator.pushNamedAndRemoveUntil(
          context,
          '/listings',
          (route) => false,
        );
      case TanteService.agent:
        final agentSession = sessionWithRole(session, 'Agent');
        SessionScope.maybeOf(context)?.setSession(agentSession);
        Navigator.pushNamedAndRemoveUntil(
          context,
          '/home',
          (route) => false,
          arguments: agentSession,
        );
      case TanteService.tenant:
        final tenantSession = sessionWithRole(session, 'Tenant');
        SessionScope.maybeOf(context)?.setSession(tenantSession);
        Navigator.pushNamedAndRemoveUntil(
          context,
          '/home',
          (route) => false,
          arguments: tenantSession,
        );
      case TanteService.owner:
        final ownerSession = sessionWithRole(session, 'Landlord');
        SessionScope.maybeOf(context)?.setSession(ownerSession);
        Navigator.pushNamedAndRemoveUntil(
          context,
          '/home',
          (route) => false,
          arguments: ownerSession,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'tante',
          style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: .5),
        ),
        actions: [
          IconButton(
            tooltip: 'Log out',
            onPressed: () {
              SessionScope.maybeOf(context)?.clear();
              Navigator.pushNamedAndRemoveUntil(
                context,
                '/login',
                (route) => false,
              );
            },
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Choose a service',
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w800,
              color: Color(0xFF102F4C),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Signed in as ${session.phoneNumber}. Where would you like to go?',
            style: const TextStyle(color: Color(0xFF3E5674)),
          ),
          const SizedBox(height: 20),
          _pickerCard(
            context,
            icon: Icons.search_rounded,
            title: 'ListingApp',
            subtitle: 'Browse available properties and book viewings',
            onTap: () => _openService(context, TanteService.listing),
          ),
          _pickerCard(
            context,
            icon: Icons.badge_outlined,
            title: 'AgentApp',
            subtitle:
                'Manage agent properties, leases, applications, and viewings',
            onTap: () => _openService(context, TanteService.agent),
          ),
          _pickerCard(
            context,
            icon: Icons.key_rounded,
            title: 'TenantApp',
            subtitle: 'Leases, invitations, payments, and viewings',
            onTap: () => _openService(context, TanteService.tenant),
          ),
          _pickerCard(
            context,
            icon: Icons.apartment_rounded,
            title: 'OwnerApp',
            subtitle:
                'Manage your rental properties, units, leases, and viewings',
            onTap: () => _openService(context, TanteService.owner),
          ),
        ],
      ),
    );
  }

  Widget _pickerCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: const CircleAvatar(
          backgroundColor: Color(0xFFE7F8E7),
          child: Icon(Icons.arrow_forward_rounded, color: Color(0xFF19A75C)),
        ),
        title: Row(
          children: [
            Icon(icon, size: 18, color: const Color(0xFF102F4C)),
            const SizedBox(width: 8),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(subtitle),
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}
