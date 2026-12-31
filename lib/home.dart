import 'package:flutter/material.dart';
import 'package:tante/features/agent/agent_home.dart';
import 'package:tante/features/owner/owner_home.dart';
import 'package:tante/features/tenant/tenant_home.dart';
import 'package:tante/services/tante_api.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, this.api});

  final TanteApi? api;

  @override
  Widget build(BuildContext context) {
    final session = ModalRoute.of(context)?.settings.arguments;
    if (session is! AuthSession) {
      return const Scaffold(
        body: Center(child: Text('Please sign in to continue.')),
      );
    }
    return switch (session.role) {
      'Landlord' => OwnerHomePage(session: session, api: api),
      'Agent' => AgentHomePage(session: session, api: api),
      _ => TenantHomePage(session: session, api: api),
    };
  }
}
