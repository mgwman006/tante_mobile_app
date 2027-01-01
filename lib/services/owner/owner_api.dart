part of '../tante_api.dart';

/// App-specific API surface.
mixin OwnerApi on TanteApiBase {
  Future<List<Map<String, dynamic>>> getOwnerProfiles(
    AuthSession session,
  ) async {
    final organizationIds = <int>{0};
    for (final membership in session.memberships) {
      final id = _int(membership['organizationId']);
      if (id != null && id > 0) organizationIds.add(id);
    }
    final profiles = <int, Map<String, dynamic>>{};
    for (final organizationId in organizationIds) {
      final result = await _request(
        'GET',
        '$rentApiBaseUrl/v1/owners/${session.userId}/$organizationId',
        token: session.token,
      );
      if (result is! List || result.any((profile) => profile is! Map)) {
        throw const TanteApiException(
          'The rent service returned an invalid owner profile list.',
        );
      }
      for (final raw in result) {
        final profile = Map<String, dynamic>.from(raw as Map);
        final id = _int(profile['id']);
        final userId = _int(profile['userAccountId']);
        final orgId = _int(profile['organizationId']);
        final type = profile['type']?.toString().toUpperCase();
        if (id == null ||
            id <= 0 ||
            type == null ||
            type.isEmpty ||
            (userId == null && orgId == null)) {
          throw const TanteApiException(
            'The rent service returned an invalid owner profile.',
          );
        }
        if (type != 'OWNER' ||
            (userId != session.userId &&
                (orgId == null ||
                    orgId <= 0 ||
                    !organizationIds.contains(orgId)))) {
          continue;
        }
        profiles[id] = profile;
      }
    }
    return profiles.values.toList();
  }

  Future<Map<String, dynamic>> createOwnerProfile({
    required AuthSession session,
    required String name,
    required String phoneNumber,
    required String subscriptionPackage,
    required double viewingServiceFee,
    int? organizationId,
    String? email,
  }) async {
    if (name.trim().isEmpty ||
        phoneNumber.trim().isEmpty ||
        !viewingServiceFee.isFinite ||
        viewingServiceFee < 0) {
      throw const TanteApiException('Enter a valid owner profile and fee.');
    }
    final result = await _request(
      'POST',
      '$rentApiBaseUrl/v1/owners',
      token: session.token,
      body: {
        'phoneNumber': phoneNumber.trim(),
        'email': ?_nonEmpty(email),
        'userAccountId': session.userId,
        'organizationId': ?organizationId,
        'viewingServiceFee': viewingServiceFee,
        'name': name.trim(),
        'subscriptionPackage': subscriptionPackage,
      },
    );
    if (result is! Map || _positiveResponseId(result['id']) == null) {
      throw const TanteApiException(
        'The rent service returned an invalid owner profile.',
      );
    }
    return Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>> getOwnerProfileDetails(
    int ownerId,
    String token,
  ) async {
    final result = await _request(
      'GET',
      '$rentApiBaseUrl/v1/owners/$ownerId',
      token: token,
    );
    if (!_isRentalProfile(result, ownerId) ||
        result['type']?.toString().toUpperCase() != 'OWNER' ||
        result['subscriptionPackage'] is! String) {
      throw const TanteApiException(
        'The rent service returned invalid owner details.',
      );
    }
    return Map<String, dynamic>.from(result as Map);
  }

  Future<Map<String, dynamic>> updateViewingServiceFee({
    required int rentalProfileId,
    required double viewingServiceFee,
    required String token,
  }) async {
    if (!viewingServiceFee.isFinite ||
        viewingServiceFee < 0 ||
        viewingServiceFee >= 10000000000 ||
        (viewingServiceFee * 100 - (viewingServiceFee * 100).round()).abs() >
            0.0001) {
      throw const TanteApiException('Enter a valid viewing service fee.');
    }
    final result = await _request(
      'PATCH',
      '$rentApiBaseUrl/v1/rentalprofiles/$rentalProfileId/viewing-service-fee',
      token: token,
      body: {'viewingServiceFee': viewingServiceFee},
    );
    return _updatedRentalProfile(result, rentalProfileId);
  }

  Future<Map<String, dynamic>> updateRentalProfileType({
    required int rentalProfileId,
    required String rentalProfileType,
    int? organizationId,
    required String token,
  }) async {
    if (!const [
          'INDIVIDUAL',
          'BASIC',
          'BUSINESS',
          'ENTERPRISE',
        ].contains(rentalProfileType) ||
        (rentalProfileType == 'INDIVIDUAL'
            ? organizationId != null
            : organizationId == null || organizationId <= 0)) {
      throw const TanteApiException('Select a valid package and organization.');
    }
    final result = await _request(
      'PATCH',
      '$rentApiBaseUrl/v1/rentalprofiles/$rentalProfileId/type',
      token: token,
      body: {
        'subscriptionPackage': rentalProfileType,
        'organizationId': ?organizationId,
      },
    );
    return _updatedRentalProfile(result, rentalProfileId);
  }

  Future<Map<String, dynamic>> createRentalProfileVirtualAccount(
    int rentalProfileId,
    String token,
  ) async {
    final result = await _request(
      'POST',
      '$rentApiBaseUrl/v1/rentalprofiles/$rentalProfileId/virtual-account',
      token: token,
    );
    return _rentalVirtualAccount(result, rentalProfileId);
  }

  Future<Map<String, dynamic>> getRentalProfileVirtualAccount(
    int rentalProfileId,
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
      '$base/v1/virtual-accounts/rental-profile/$rentalProfileId',
      token: token,
    );
    return _rentalVirtualAccount(result, rentalProfileId);
  }

  Future<Map<String, dynamic>> createRentalProfile({
    required AuthSession session,
    required String name,
    required String phoneNumber,
    required String type,
    required double viewingServiceFee,
    String? email,
    int? organizationId,
  }) async {
    if (!viewingServiceFee.isFinite || viewingServiceFee < 0) {
      throw const TanteApiException(
        'Enter a valid non-negative viewing service fee.',
      );
    }
    final result = await _request(
      'POST',
      '$rentApiBaseUrl/v1/rentalprofiles',
      token: session.token,
      body: {
        'name': name.trim(),
        'phoneNumber': phoneNumber.trim(),
        'email': email?.trim().isEmpty ?? true ? null : email!.trim(),
        'type': type,
        'viewingServiceFee': viewingServiceFee,
        'userId': session.userId,
        'organizationId': ?organizationId,
      },
    );
    if (result is Map) return Map<String, dynamic>.from(result);
    throw const TanteApiException(
      'The server did not return the new rental profile.',
    );
  }

  Future<List<Map<String, dynamic>>> getPropertiesByOwnerId(
    int ownerId,
    String token,
  ) async {
    final result = await _request(
      'GET',
      '$propertyApiBaseUrl/v1/properties/owners/$ownerId',
      token: token,
    );
    if (result is! List || result.any((property) => property is! Map)) {
      throw const TanteApiException(
        'The property service returned an invalid property list.',
      );
    }
    return result
        .cast<Map>()
        .map((property) => Map<String, dynamic>.from(property))
        .toList();
  }

  Future<List<Map<String, dynamic>>> getUnitsByOwnerId(
    int ownerId,
    String token,
  ) => _getOwnerUnits(ownerId, token, legacy: false);

  Future<List<Map<String, dynamic>>> getOwnerLeases(
    int rentalProfileId,
    String token,
  ) => getLeasesByRentalProfile(rentalProfileId, token);

  Future<Map<String, dynamic>> createOwnerLease({
    required int rentalProfileId,
    required String tenantFirstName,
    required String tenantLastName,
    required String tenantPhoneNumber,
    required String startDate,
    required String endDate,
    required double rentAmount,
    required String rentFrequency,
    required bool fullLeasePaymentRequired,
    required String token,
    int? unitId,
    String leaseTerms = '',
  }) => createLandlordLease(
    rentalProfileId: rentalProfileId,
    tenantFirstName: tenantFirstName,
    tenantLastName: tenantLastName,
    tenantPhoneNumber: tenantPhoneNumber,
    startDate: startDate,
    endDate: endDate,
    rentAmount: rentAmount,
    rentFrequency: rentFrequency,
    fullLeasePaymentRequired: fullLeasePaymentRequired,
    token: token,
    unitId: unitId,
    leaseTerms: leaseTerms,
  );
}
