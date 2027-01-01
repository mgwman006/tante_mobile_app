part of '../tante_api.dart';

/// App-specific API surface.
mixin AgentApi on TanteApiBase {
  Future<Map<String, dynamic>> createAgentUnit({
    required int buildingId,
    required int agentId,
    required String token,
    required String unitNumber,
    required int numberOfBedrooms,
    required int numberOfBathrooms,
    required int numberParkingSpots,
    required double rentAmount,
    required String type,
    int? roomSize,
    String? sizeUnit,
    int? floorNumber,
  }) => _createUnit(
    buildingId: buildingId,
    profileId: agentId,
    isAgent: true,
    token: token,
    unitNumber: unitNumber,
    numberOfBedrooms: numberOfBedrooms,
    numberOfBathrooms: numberOfBathrooms,
    numberParkingSpots: numberParkingSpots,
    rentAmount: rentAmount,
    type: type,
    roomSize: roomSize,
    sizeUnit: sizeUnit,
    floorNumber: floorNumber,
  );

  Future<List<Map<String, dynamic>>> getAgentProfiles(
    AuthSession session,
  ) async {
    final organizationIds = <int>{0};
    for (final membership in session.memberships) {
      final id = _int(membership['organizationId']);
      if (id != null && id > 0) organizationIds.add(id);
    }
    final profiles = <String, Map<String, dynamic>>{};
    for (final organizationId in organizationIds) {
      final result = await _request(
        'GET',
        '$rentApiBaseUrl/v1/agents/${session.userId}/$organizationId',
        token: session.token,
      );
      if (result is! List || result.any((profile) => profile is! Map)) {
        throw const TanteApiException(
          'The rent service returned an invalid agent profile list.',
        );
      }
      for (final rawProfile in result) {
        final profile = Map<String, dynamic>.from(rawProfile as Map);
        final id = _int(profile['id']);
        final type = profile['type']?.toString().toUpperCase();
        final userId = _int(profile['userAccountId']);
        final profileOrganizationId = _int(profile['organizationId']);
        if (id == null ||
            id <= 0 ||
            type == null ||
            type.isEmpty ||
            (userId == null && profileOrganizationId == null)) {
          throw const TanteApiException(
            'The rent service returned an invalid agent profile.',
          );
        }
        if (type != 'AGENT' ||
            (userId != session.userId &&
                (profileOrganizationId == null ||
                    profileOrganizationId <= 0 ||
                    !organizationIds.contains(profileOrganizationId)))) {
          continue;
        }
        profiles['$id'] = profile;
      }
    }
    return profiles.values.toList();
  }

  Future<Map<String, dynamic>> createAgentProfile({
    required AuthSession session,
    required String name,
    required String subscriptionPackage,
    required double viewingServiceFee,
    int? organizationId,
    String? email,
  }) async {
    if (name.trim().isEmpty ||
        !viewingServiceFee.isFinite ||
        viewingServiceFee < 0) {
      throw const TanteApiException('Enter a valid agent profile and fee.');
    }
    final result = await _request(
      'POST',
      '$rentApiBaseUrl/v1/agents',
      token: session.token,
      body: {
        'phoneNumber': session.phoneNumber,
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
        'The rent service returned an invalid agent profile.',
      );
    }
    return Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>> getAgentProfileDetails(
    int agentId, [
    String? token,
  ]) async {
    final result = await _request(
      'GET',
      '$rentApiBaseUrl/v1/agents/$agentId',
      token: token,
    );
    if (result is! Map ||
        _int(result['id']) != agentId ||
        result['type']?.toString().toUpperCase() != 'AGENT') {
      throw const TanteApiException(
        'The rent service returned invalid agent details.',
      );
    }
    return Map<String, dynamic>.from(result);
  }

  Future<List<Map<String, dynamic>>> getAgentWorkspaceUnits(
    int agentId,
    String token,
  ) async {
    final result = await _request(
      'GET',
      '$propertyApiBaseUrl/v1/units/agent/$agentId',
      token: token,
    );
    final units = _requiredMaps(
      result,
      'The property service returned invalid agent units.',
    );
    if (units.any(
      (unit) =>
          _positiveResponseId(unit['id']) == null || unit['status'] is! String,
    )) {
      throw const TanteApiException(
        'The property service returned invalid agent units.',
      );
    }
    return units;
  }

  Future<Map<String, dynamic>> updateAgentProfilePackage({
    required int agentId,
    required String subscriptionPackage,
    int? organizationId,
    required String token,
  }) async {
    if (!const [
          'INDIVIDUAL',
          'BASIC',
          'BUSINESS',
          'ENTERPRISE',
        ].contains(subscriptionPackage) ||
        (subscriptionPackage == 'INDIVIDUAL'
            ? organizationId != null
            : organizationId == null || organizationId <= 0)) {
      throw const TanteApiException('Select a valid package and organization.');
    }
    final result = await _request(
      'PATCH',
      '$rentApiBaseUrl/v1/rentalprofiles/$agentId/type',
      token: token,
      body: {
        'subscriptionPackage': subscriptionPackage,
        'organizationId': ?organizationId,
      },
    );
    if (!_isRentalProfile(result, agentId) ||
        (result['profileSubtype'] ?? result['type'])
                ?.toString()
                .toUpperCase() !=
            'AGENT') {
      throw const TanteApiException(
        'The rent service returned invalid updated agent details.',
      );
    }
    return Map<String, dynamic>.from(result as Map);
  }

  Future<Map<String, dynamic>> createAgentProperty({
    required int rentalProfileId,
    required int createdByUserId,
    required String token,
    required String name,
    required String type,
    required int numberOfBuildings,
    required Map<String, dynamic> address,
    String? description,
    String? developmentStatus,
    double? landSize,
    String? landSizeUnit,
    String? locationName,
    double latitude = 0,
    double longitude = 0,
  }) => _createProperty(
    rentalProfileId: rentalProfileId,
    createdByUserId: createdByUserId,
    token: token,
    name: name,
    type: type,
    numberOfBuildings: numberOfBuildings,
    address: address,
    description: description,
    developmentStatus: developmentStatus,
    landSize: landSize,
    landSizeUnit: landSizeUnit,
    locationName: locationName,
    latitude: latitude,
    longitude: longitude,
    registeredBy: 'AGENT',
  );

  Future<List<Map<String, dynamic>>> getAgentWorkspaceProperties(
    int agentId,
    String token,
  ) async {
    final result = await _request(
      'GET',
      '$propertyApiBaseUrl/v1/properties/agents/$agentId',
      token: token,
    );
    final properties = _requiredMaps(
      result,
      'The property service returned an invalid property list.',
    );
    if (properties.any(
      (property) => _positiveResponseId(property['id']) == null,
    )) {
      throw const TanteApiException(
        'The property service returned an invalid property list.',
      );
    }
    return properties;
  }

  Future<void> acceptAgentLeaseInvitation({
    required String invitationToken,
    required int agentProfileId,
    required String token,
  }) async {
    if (invitationToken.trim().isEmpty || agentProfileId <= 0) {
      throw const TanteApiException(
        'The invitation or agent profile is invalid.',
      );
    }
    await _request(
      'POST',
      '$rentApiBaseUrl/v1/lease-invitations/${Uri.encodeComponent(invitationToken)}/owner/accept?ownerId=$agentProfileId',
      token: token,
    );
  }
}
