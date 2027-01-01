part of '../tante_api.dart';

/// App-specific API surface.
mixin TenantApi on TanteApiBase {
  Future<List<Map<String, dynamic>>> getLeaseApplicationsByRequester(
    int requesterUserId,
    String token,
  ) async {
    final result = await _request(
      'GET',
      '$rentApiBaseUrl/v1/lease-applications/requester/$requesterUserId',
      token: token,
    );
    return _validatedLeaseApplications(result);
  }

  Future<Map<String, dynamic>> createLeaseApplication({
    required int rentalProfileId,
    required int unitId,
    required int requesterUserAccountId,
    required String requesterPhoneNumber,
    required String firstName,
    required String lastName,
    required String token,
    String? idNumber,
    String? notes,
  }) async {
    final result = await _request(
      'POST',
      '$rentApiBaseUrl/v1/lease-applications',
      token: token,
      body: {
        'rentalProfileId': rentalProfileId,
        'unitId': unitId,
        'requesterUserAccountId': requesterUserAccountId,
        'requesterPhoneNumber': requesterPhoneNumber,
        'firstName': firstName.trim(),
        'lastName': lastName.trim(),
        'idNumber': ?_nonEmpty(idNumber),
        'notes': ?_nonEmpty(notes),
      },
    );
    if (result is! Map ||
        _int(result['id']) == null ||
        result['status'] is! String) {
      throw const TanteApiException(
        'The rent service returned an invalid lease application.',
      );
    }
    return Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>> updateLeaseApplication({
    required int applicationId,
    required String action,
    required String token,
  }) async {
    if (!const {'approve', 'reject', 'complete'}.contains(action)) {
      throw const TanteApiException('Invalid lease application action.');
    }
    final result = await _request(
      'PATCH',
      '$rentApiBaseUrl/v1/lease-applications/$applicationId/$action',
      token: token,
      body: const {},
    );
    if (result is! Map ||
        _int(result['id']) == null ||
        result['status'] is! String) {
      throw const TanteApiException(
        'The rent service returned an invalid updated lease application.',
      );
    }
    return Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>> getTenantVirtualAccount(
    int tenantId,
    String token,
  ) async {
    final base = _payApiBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(base);
    if (uri == null ||
        !['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty) {
      throw const TanteApiException(
        'Tante Pay is not configured. Set TANTE_PAY_API_BASE_URL.',
      );
    }
    final result = await _request(
      'GET',
      '$base/v1/virtual-accounts/tenant/$tenantId',
      token: token,
    );
    return _tenantVirtualAccount(result, tenantId);
  }

  Future<Map<String, dynamic>> createTenantVirtualAccount(
    int tenantId,
    String token,
  ) async {
    final base = _payApiBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(base);
    if (uri == null ||
        !['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty) {
      throw const TanteApiException(
        'Tante Pay is not configured. Set TANTE_PAY_API_BASE_URL.',
      );
    }
    final result = await _request(
      'POST',
      '$base/v1/virtual-accounts/tenant/$tenantId',
      token: token,
    );
    return _tenantVirtualAccount(result, tenantId);
  }

  Future<Map<String, dynamic>?> getTenantDetails(
    int userId,
    String token,
  ) async {
    try {
      final result = await _request(
        'GET',
        Uri.parse(
          '$rentApiBaseUrl/v1/tenants',
        ).replace(queryParameters: {'userAccountId': '$userId'}).toString(),
        token: token,
      );
      if (result is! Map ||
          _positiveResponseId(result['id']) == null ||
          _positiveResponseId(result['userId']) != userId ||
          result['firstName'] is! String ||
          result['lastName'] is! String ||
          result['phoneNumber'] is! String ||
          (result['email'] != null && result['email'] is! String)) {
        throw const TanteApiException(
          'The rent service returned an invalid tenant profile.',
        );
      }
      return Map<String, dynamic>.from(result);
    } on TanteApiException catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createTenantProfile({
    required int userId,
    required String firstName,
    required String lastName,
    required String phoneNumber,
    String? email,
    required String token,
  }) async {
    final first = firstName.trim();
    final last = lastName.trim();
    final phone = phoneNumber.trim();
    final normalizedEmail = email?.trim();
    if (userId <= 0 || first.isEmpty || last.isEmpty || phone.isEmpty) {
      throw const TanteApiException(
        'Enter your first name, last name, and phone number.',
      );
    }
    if (first.length > 255 ||
        last.length > 255 ||
        phone.length > 255 ||
        (normalizedEmail?.length ?? 0) > 255 ||
        (normalizedEmail != null &&
            normalizedEmail.isNotEmpty &&
            !_validEmail(normalizedEmail))) {
      throw const TanteApiException('Enter valid tenant profile details.');
    }
    final result = await _request(
      'POST',
      '$rentApiBaseUrl/v1/tenants',
      token: token,
      body: {
        'userAccountId': userId,
        'firstName': first,
        'lastName': last,
        'phoneNumber': phone,
        'email': normalizedEmail == null || normalizedEmail.isEmpty
            ? null
            : normalizedEmail,
      },
    );
    return _validateTenantProfile(result, userId);
  }

  Future<Map<String, dynamic>> updateTenantProfile({
    required int tenantId,
    required int userId,
    String? firstName,
    String? lastName,
    String? email,
    required String token,
  }) async {
    final body = <String, dynamic>{};
    if (firstName != null) {
      final value = firstName.trim();
      if (value.isEmpty || value.length > 255) {
        throw const TanteApiException('Enter a valid first name.');
      }
      body['firstName'] = value;
    }
    if (lastName != null) {
      final value = lastName.trim();
      if (value.isEmpty || value.length > 255) {
        throw const TanteApiException('Enter a valid last name.');
      }
      body['lastName'] = value;
    }
    if (email != null) {
      final value = email.trim();
      if (value.length > 255 || (value.isNotEmpty && !_validEmail(value))) {
        throw const TanteApiException('Enter a valid email address.');
      }
      body['email'] = value.isEmpty ? null : value;
    }
    if (tenantId <= 0 || body.isEmpty) {
      throw const TanteApiException('Select a profile field to update.');
    }
    final result = await _request(
      'PATCH',
      '$rentApiBaseUrl/v1/tenants/$tenantId',
      token: token,
      body: body,
    );
    return _validateTenantProfile(result, userId, tenantId: tenantId);
  }

  Future<List<Map<String, dynamic>>> getTenantLeases(
    int tenantId,
    String token,
  ) async {
    final result = await _request(
      'GET',
      '$rentApiBaseUrl/v1/leases/tenant/$tenantId',
      token: token,
    );
    if (result is! List || result.any((lease) => lease is! Map)) {
      throw const TanteApiException(
        'The rent service returned invalid tenant leases.',
      );
    }
    return result
        .map((lease) => Map<String, dynamic>.from(lease as Map))
        .toList();
  }

  Future<List<Map<String, dynamic>>> getTenantInvitations(
    String phoneNumber,
    String token,
  ) async {
    final result = await _request(
      'GET',
      '$rentApiBaseUrl/v1/lease-invitations/phone/${Uri.encodeComponent(phoneNumber)}',
      token: token,
    );
    if (result is! List || result.any((invitation) => invitation is! Map)) {
      throw const TanteApiException(
        'The rent service returned invalid lease invitations.',
      );
    }
    return result.map((invitation) {
      final parsed = Map<String, dynamic>.from(invitation as Map);
      if (!_isNumber(parsed['id']) ||
          !_isNumber(parsed['leaseId']) ||
          parsed['invitationToken'] is! String ||
          (parsed['invitationToken'] as String).trim().isEmpty ||
          parsed['status'] is! String ||
          (parsed['status'] as String).trim().isEmpty) {
        throw const TanteApiException(
          'The rent service returned an invalid lease invitation.',
        );
      }
      return parsed;
    }).toList();
  }

  Future<Map<String, dynamic>> getTenantInvitation(
    String invitationToken,
    String token,
  ) async {
    final result = await _request(
      'GET',
      '$rentApiBaseUrl/v1/lease-invitations/${Uri.encodeComponent(invitationToken)}',
      token: token,
    );
    if (result is! Map) {
      throw const TanteApiException(
        'The rent service returned invalid invitation details.',
      );
    }
    final invitation = Map<String, dynamic>.from(result);
    if (!_isNumber(invitation['id']) ||
        !_isNumber(invitation['leaseId']) ||
        invitation['invitationToken'] is! String ||
        invitation['status'] is! String) {
      throw const TanteApiException(
        'The rent service returned an invalid lease invitation.',
      );
    }
    return invitation;
  }

  Future<void> acceptTenantLeaseInvitation({
    required String invitationToken,
    required int userId,
    required String token,
  }) async {
    await _request(
      'POST',
      '$rentApiBaseUrl/v1/lease-invitations/${Uri.encodeComponent(invitationToken)}/tenant/accept?userId=$userId',
      token: token,
    );
  }

  Future<List<Map<String, dynamic>>> getTenantViewingBookings(
    int requesterUserId,
    String token,
  ) async {
    final result = await _request(
      'GET',
      '$rentApiBaseUrl/v1/viewings/bookings/by-requester/$requesterUserId',
      token: token,
    );
    if (result is! List || result.any((booking) => booking is! Map)) {
      throw const TanteApiException(
        'The rent service returned invalid viewing bookings.',
      );
    }

    return result.map((booking) {
      final parsed = Map<String, dynamic>.from(booking as Map);
      _validateViewingBooking(parsed);
      return parsed;
    }).toList();
  }
}
