import 'package:flutter/material.dart';
import 'package:tante/services/tante_api.dart';

enum TanteService { explore, tenant, manager }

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
              service: TanteService.explore,
              currentService: currentService,
              icon: Icons.search_rounded,
              title: 'Explore',
              subtitle: 'Browse available properties and book viewings',
            ),
            _serviceTile(
              sheetContext,
              service: TanteService.tenant,
              currentService: currentService,
              icon: Icons.key_rounded,
              title: 'Tenant',
              subtitle: 'Leases, invitations, payments, and viewings',
            ),
            _serviceTile(
              sheetContext,
              service: TanteService.manager,
              currentService: currentService,
              icon: Icons.apartment_rounded,
              title: 'Manager',
              subtitle: 'Properties, units, leases, and incoming viewings',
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
    case TanteService.explore:
      Navigator.pushNamed(context, '/listings');
    case TanteService.tenant:
      final tenantSession = sessionWithRole(session, 'Tenant');
      SessionScope.maybeOf(context)?.setSession(tenantSession);
      Navigator.pushNamedAndRemoveUntil(
        context,
        '/home',
        (route) => false,
        arguments: tenantSession,
      );
    case TanteService.manager:
      final managerSession = sessionWithRole(session, 'Landlord');
      SessionScope.maybeOf(context)?.setSession(managerSession);
      Navigator.pushNamedAndRemoveUntil(
        context,
        '/home',
        (route) => false,
        arguments: managerSession,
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
