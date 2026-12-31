import 'package:flutter/material.dart';

import '../rental_profile_utils.dart';
import '../widgets/landlord_dashboard_widgets.dart';

class LandlordAccountPage extends StatelessWidget {
  const LandlordAccountPage({
    super.key,
    required this.profile,
    required this.fallbackPhoneNumber,
    required this.onSwitchProfile,
    required this.onOpenProfileDetails,
    this.onSwitchService,
    required this.onLogout,
  });

  final Map<String, dynamic> profile;
  final String fallbackPhoneNumber;
  final VoidCallback onSwitchProfile;
  final VoidCallback onOpenProfileDetails;
  final VoidCallback? onSwitchService;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final email = profile['email']?.toString() ?? '';
    final name = profile['name']?.toString() ?? 'Rental profile';
    return LandlordPageLayout(
      title: 'Account',
      subtitle: 'Your Tante manager account.',
      children: [
        LandlordInfoCard(
          icon: Icons.business_outlined,
          title: name,
          detail:
              '${rentalProfileTypeLabel(profile['subscriptionPackage'] ?? profile['type'])} rental profile',
          trailing: TextButton(
            onPressed: onOpenProfileDetails,
            child: const Text('Details'),
          ),
        ),
        LandlordInfoCard(
          icon: Icons.phone_outlined,
          title: 'Phone number',
          detail: profile['phoneNumber']?.toString() ?? fallbackPhoneNumber,
        ),
        if (email.isNotEmpty)
          LandlordInfoCard(
            icon: Icons.email_outlined,
            title: 'Email',
            detail: email,
          ),
        OutlinedButton.icon(
          onPressed: onSwitchProfile,
          icon: const Icon(Icons.swap_horiz_rounded),
          label: const Text('Switch rental profile'),
        ),
        if (onSwitchService != null) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: onSwitchService,
            icon: const Icon(Icons.apps_rounded),
            label: const Text('Switch service'),
          ),
        ],
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: onLogout,
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Log out'),
        ),
      ],
    );
  }
}
