import 'package:flutter/material.dart';

import '../landlord/landlord_home.dart';
import '../../services/tante_api.dart';

/// OwnerApp is the Landlord-backed service; its management screens remain
/// shared with the existing rental-profile implementation.
class OwnerHomePage extends StatelessWidget {
  const OwnerHomePage({super.key, required this.session, this.api});

  final AuthSession session;
  final TanteApi? api;

  @override
  Widget build(BuildContext context) =>
      LandlordHomePage(session: session, api: api);
}
