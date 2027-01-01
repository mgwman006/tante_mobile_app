import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

const authApiBaseUrl = String.fromEnvironment(
  'AUTH_API_BASE_URL',
  defaultValue: 'http://localhost:8081/auth-manager',
);
const rentApiBaseUrl = String.fromEnvironment(
  'RENT_API_BASE_URL',
  defaultValue: 'http://localhost:8083/rent-manager',
);
const propertyApiBaseUrl = String.fromEnvironment(
  'PROPERTY_API_BASE_URL',
  defaultValue: 'http://localhost:8082/property-manager',
);
const tantePayApiBaseUrl = String.fromEnvironment('TANTE_PAY_API_BASE_URL');

class TanteApiException implements Exception {
  const TanteApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class TanteUserProfileMissingException extends TanteApiException {
  const TanteUserProfileMissingException({
    required this.phoneNumber,
    required this.token,
    required this.role,
  }) : super('Complete your user profile to continue.');

  final String phoneNumber;
  final String token;
  final String role;
}

class AuthSession {
  const AuthSession({
    required this.phoneNumber,
    required this.token,
    required this.userId,
    required this.role,
    this.email,
    this.memberships = const [],
  });

  final String phoneNumber;
  final String token;
  final int userId;
  final String role;
  final String? email;
  final List<Map<String, dynamic>> memberships;
}

class RentalListing {
  const RentalListing({
    required this.id,
    required this.unitNumber,
    required this.bedrooms,
    required this.bathrooms,
    required this.rentAmount,
    required this.type,
    required this.status,
    required this.propertyName,
    required this.streetName,
    required this.city,
    required this.region,
    this.images = const [],
  });

  final int id;
  final String unitNumber;
  final int bedrooms;
  final int bathrooms;
  final double rentAmount;
  final String type;
  final String status;
  final String propertyName;
  final String streetName;
  final String city;
  final String region;
  final List<RentalUnitImage> images;

  RentalUnitImage? get coverImage {
    for (final image in images) {
      if (image.primaryImage && image.url.isNotEmpty) return image;
    }
    for (final image in images) {
      if (image.url.isNotEmpty) return image;
    }
    return null;
  }

  factory RentalListing.fromJson(Map<String, dynamic> json) {
    final location = json['location'];
    final address = location is Map ? location['address'] : null;
    final addressMap = address is Map ? address : const <String, dynamic>{};
    final imageValues = json['images'];
    if (imageValues != null && imageValues is! List) {
      throw const TanteApiException(
        'The property service returned invalid listing images.',
      );
    }
    return RentalListing(
      id: _requiredInt(json, 'id'),
      unitNumber: _requiredString(json, 'unitNumber'),
      bedrooms: _requiredInt(json, 'numberOfBedrooms'),
      bathrooms: _requiredInt(json, 'numberOfBathrooms'),
      rentAmount: _requiredDouble(json, 'rentAmount'),
      type: _requiredString(json, 'type'),
      status: json['status']?.toString() ?? 'AVAILABLE',
      propertyName: _requiredString(json, 'propertyName'),
      streetName: addressMap['streetName']?.toString() ?? '',
      city: addressMap['city']?.toString() ?? '',
      region: addressMap['region']?.toString() ?? '',
      images: (imageValues as List? ?? const []).map((image) {
        if (image is! Map) {
          throw const TanteApiException(
            'The property service returned an invalid listing image.',
          );
        }
        return RentalUnitImage.fromJson(Map<String, dynamic>.from(image));
      }).toList(),
    );
  }
}

class RentalListingsPage {
  const RentalListingsPage({required this.items, required this.totalElements});

  final List<RentalListing> items;
  final int totalElements;
}

class PropertySearchPage {
  const PropertySearchPage({
    required this.items,
    required this.page,
    required this.totalPages,
    required this.totalElements,
    required this.hasNext,
    required this.hasPrevious,
  });

  final List<Map<String, dynamic>> items;
  final int page;
  final int totalPages;
  final int totalElements;
  final bool hasNext;
  final bool hasPrevious;
}

class RentalUnitImage {
  const RentalUnitImage({
    required this.id,
    required this.url,
    this.fileName,
    this.primaryImage = false,
  });

  final int id;
  final String url;
  final String? fileName;
  final bool primaryImage;

  factory RentalUnitImage.fromJson(Map<String, dynamic> json) {
    final rawUrl = json['url'] ?? json['imageUrl'];
    final url = rawUrl?.toString().trim() ?? '';
    if (url.isEmpty) {
      throw const TanteApiException(
        'The property service returned an image without a URL.',
      );
    }
    return RentalUnitImage(
      id: _requiredInt(json, 'id'),
      url: url,
      fileName: json['fileName']?.toString(),
      primaryImage: json['primaryImage'] == true,
    );
  }
}

class RentalUnitDetails {
  const RentalUnitDetails({
    required this.id,
    required this.unitNumber,
    required this.bedrooms,
    required this.bathrooms,
    required this.parkingSpaces,
    required this.rentAmount,
    required this.type,
    required this.status,
    required this.roomSize,
    required this.sizeUnit,
    required this.floorNumber,
    required this.buildingNumber,
    required this.buildingName,
    required this.propertyName,
    required this.propertyDescription,
    required this.address,
    required this.images,
    this.agents = const [],
    this.owners = const [],
  });

  final int id;
  final String unitNumber;
  final int bedrooms;
  final int bathrooms;
  final int parkingSpaces;
  final double rentAmount;
  final String type;
  final String? status;
  final num? roomSize;
  final String? sizeUnit;
  final int floorNumber;
  final int buildingNumber;
  final String buildingName;
  final String propertyName;
  final String? propertyDescription;
  final List<String> address;
  final List<RentalUnitImage> images;
  final List<int> agents;
  final List<int> owners;

  List<int> get effectiveAgentIds {
    final ids = <int>{};
    for (final id in agents) {
      if (id > 0) ids.add(id);
    }
    return ids.toList();
  }

  List<RentalUnitImage> get orderedImages {
    if (images.length <= 1) return images;
    final primary = images.where((image) => image.primaryImage);
    final others = images.where((image) => !image.primaryImage);
    return [...primary, ...others];
  }

  factory RentalUnitDetails.fromJson(Map<String, dynamic> json) {
    final building = _requiredMap(json, 'building');
    final property = _requiredMap(building, 'property');
    final location = _requiredMap(property, 'location');
    final address = _requiredMap(location, 'address');
    final imageValues = json['images'];
    if (imageValues != null && imageValues is! List) {
      throw const TanteApiException(
        'The property service returned invalid unit images.',
      );
    }

    final agentValues = json['agents'];
    final List<int> agents = [];
    if (agentValues is List) {
      agents.addAll(
        agentValues.map((a) {
          return a is num ? a.toInt() : int.tryParse(a?.toString() ?? '');
        }).whereType<int>(),
      );
    }

    final ownerValues = json['owners'];
    final List<int> owners = [];
    if (ownerValues is List) {
      owners.addAll(
        ownerValues.map((o) {
          return o is num ? o.toInt() : int.tryParse(o?.toString() ?? '');
        }).whereType<int>(),
      );
    }

    return RentalUnitDetails(
      id: _requiredInt(json, 'id'),
      unitNumber: _requiredString(json, 'unitNumber'),
      bedrooms: _requiredInt(json, 'numberOfBedrooms'),
      bathrooms: _requiredInt(json, 'numberOfBathrooms'),
      parkingSpaces: _requiredInt(json, 'numberParkingSpots'),
      rentAmount: _requiredDouble(json, 'rentAmount'),
      type: _requiredString(json, 'type'),
      status: json['status']?.toString(),
      roomSize: json['roomSize'] is num ? json['roomSize'] as num : null,
      sizeUnit: json['sizeUnit']?.toString(),
      floorNumber: _requiredInt(json, 'floorNumber'),
      buildingNumber: _requiredInt(building, 'number'),
      buildingName: building['name']?.toString() ?? '',
      propertyName: _requiredString(property, 'name'),
      propertyDescription: property['description']?.toString(),
      address: [
        address['houseNumber']?.toString(),
        address['streetName']?.toString(),
        address['ward']?.toString(),
        address['city']?.toString(),
        address['region']?.toString(),
        address['country']?.toString(),
      ].whereType<String>().where((part) => part.trim().isNotEmpty).toList(),
      images: (imageValues as List? ?? const []).map((image) {
        if (image is! Map) {
          throw const TanteApiException(
            'The property service returned an invalid unit image.',
          );
        }
        return RentalUnitImage.fromJson(Map<String, dynamic>.from(image));
      }).toList(),
      agents: agents,
      owners: owners,
    );
  }
}

class LeaseUnitOption {
  const LeaseUnitOption({
    required this.id,
    required this.unitNumber,
    required this.propertyName,
    required this.buildingName,
    required this.type,
    required this.status,
    required this.rentAmount,
  });

  final int id;
  final String unitNumber;
  final String propertyName;
  final String buildingName;
  final String type;
  final String? status;
  final double rentAmount;
}

class TanteApi {
  TanteApi({http.Client? client, String? payApiBaseUrl})
    : _client = client ?? http.Client(),
      _payApiBaseUrl = payApiBaseUrl ?? tantePayApiBaseUrl;
  final http.Client _client;
  final String _payApiBaseUrl;

  Future<RentalListingsPage> getListedUnits({
    required int page,
    required String location,
    required String type,
    required int minBedrooms,
    required String minRent,
    required String maxRent,
    String direction = 'asc',
  }) async {
    final queryParameters = <String, String>{
      'page': '$page',
      'size': '12',
      'sortBy': 'rentAmount',
      'direction': direction,
      'isListed': 'true',
      'status': 'AVAILABLE',
      if (location.trim().isNotEmpty) 'location': location.trim(),
      if (type.isNotEmpty) 'type': type,
      if (minBedrooms > 0) 'minBedrooms': '$minBedrooms',
      if (minRent.isNotEmpty) 'minRent': minRent,
      if (maxRent.isNotEmpty) 'maxRent': maxRent,
    };
    final uri = Uri.parse(
      '$propertyApiBaseUrl/v1/units',
    ).replace(queryParameters: queryParameters);
    final result = await _request('GET', uri.toString());
    if (result is! Map || result['items'] is! List) {
      throw const TanteApiException(
        'The property service returned an invalid listings response.',
      );
    }

    final rawItems = result['items'] as List;
    final items = rawItems.map((item) {
      if (item is! Map) {
        throw const TanteApiException(
          'The property service returned an invalid listing.',
        );
      }
      return RentalListing.fromJson(Map<String, dynamic>.from(item));
    }).toList();
    return RentalListingsPage(
      items: items,
      totalElements: _requiredInt(
        Map<String, dynamic>.from(result),
        'totalElements',
      ),
    );
  }

  Future<RentalUnitDetails> getUnitDetails(int unitId, {String? token}) async {
    final result = await _request(
      'GET',
      '$propertyApiBaseUrl/v1/units/$unitId',
      token: token,
    );
    if (result is! Map) {
      throw const TanteApiException(
        'The property service returned an invalid unit response.',
      );
    }
    return RentalUnitDetails.fromJson(Map<String, dynamic>.from(result));
  }

  Future<Map<String, dynamic>> getPropertyDetails(
    int propertyId,
    String token,
  ) async {
    final result = await _request(
      'GET',
      '$propertyApiBaseUrl/v1/properties/$propertyId',
      token: token,
    );
    if (result is! Map) {
      throw const TanteApiException(
        'The property service returned an invalid property response.',
      );
    }
    final property = Map<String, dynamic>.from(result);
    final buildings = property['buildings'];
    if (buildings != null) {
      if (buildings is! List || buildings.any((building) => building is! Map)) {
        throw const TanteApiException(
          'The property service returned invalid building details.',
        );
      }
      for (final building in buildings) {
        final units = (building as Map)['units'];
        if (units != null &&
            (units is! List || units.any((unit) => unit is! Map))) {
          throw const TanteApiException(
            'The property service returned invalid unit details.',
          );
        }
      }
    }
    return property;
  }

  Future<bool> advertiseUnit({
    required int unitId,
    required String token,
  }) async {
    final result = await _request(
      'PATCH',
      '$propertyApiBaseUrl/v1/units/$unitId/listing/status',
      token: token,
      body: {'isListed': true},
    );
    if (result is! bool) {
      throw const TanteApiException(
        'The property service returned an invalid unit listing status.',
      );
    }
    return result;
  }

  Future<List<Map<String, dynamic>>> getPropertyImages(
    int propertyId,
    String token,
  ) async {
    final result = await _request(
      'GET',
      '$propertyApiBaseUrl/v1/properties/$propertyId/images',
      token: token,
    );
    if (result is! List || result.any((image) => image is! Map)) {
      throw const TanteApiException(
        'The property service returned invalid property images.',
      );
    }
    return result
        .map((image) => Map<String, dynamic>.from(image as Map))
        .toList();
  }

  Future<Map<String, dynamic>> uploadPropertyImage({
    required int propertyId,
    required List<int> bytes,
    required String fileName,
    String? contentType,
    required int createdByUserId,
    required String token,
  }) async {
    final result = await _multipartPost(
      '$propertyApiBaseUrl/v1/properties/$propertyId/images',
      bytes: bytes,
      fileName: fileName,
      contentType: contentType,
      fields: {if (createdByUserId > 0) 'createdByUserId': '$createdByUserId'},
      token: token,
    );
    if (result is! Map) {
      throw const TanteApiException(
        'The property service returned an invalid uploaded property image.',
      );
    }
    return Map<String, dynamic>.from(result);
  }

  Future<void> deletePropertyImage({
    required int propertyId,
    required int imageId,
    required String token,
  }) async {
    await _request(
      'DELETE',
      '$propertyApiBaseUrl/v1/properties/$propertyId/images/$imageId',
      token: token,
    );
  }

  Future<List<Map<String, dynamic>>> getUnitImages(
    int unitId,
    String token,
  ) async {
    final result = await _request(
      'GET',
      '$propertyApiBaseUrl/v1/units/$unitId/images',
      token: token,
    );
    if (result is! List || result.any((image) => image is! Map)) {
      throw const TanteApiException(
        'The property service returned invalid unit images.',
      );
    }
    return result
        .map((image) => Map<String, dynamic>.from(image as Map))
        .toList();
  }

  Future<Map<String, dynamic>> uploadUnitImage({
    required int unitId,
    required List<int> bytes,
    required String fileName,
    String? contentType,
    required int createdByUserId,
    required String token,
  }) async {
    final result = await _multipartPost(
      '$propertyApiBaseUrl/v1/units/$unitId/images',
      bytes: bytes,
      fileName: fileName,
      contentType: contentType,
      fields: {if (createdByUserId > 0) 'createdByUserId': '$createdByUserId'},
      token: token,
    );
    if (result is! Map) {
      throw const TanteApiException(
        'The property service returned an invalid uploaded unit image.',
      );
    }
    return Map<String, dynamic>.from(result);
  }

  Future<void> deleteUnitImage({
    required int unitId,
    required int imageId,
    required String token,
  }) async {
    await _request(
      'DELETE',
      '$propertyApiBaseUrl/v1/units/$unitId/images/$imageId',
      token: token,
    );
  }

  Future<Map<String, dynamic>> createUnit({
    required int buildingId,
    required int rentalProfileId,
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
    profileId: rentalProfileId,
    isAgent: false,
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

  Future<Map<String, dynamic>> _createUnit({
    required int buildingId,
    required int profileId,
    required bool isAgent,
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
  }) async {
    final result = await _request(
      'POST',
      '$propertyApiBaseUrl/v1/units/building/$buildingId',
      token: token,
      body: {
        'unitNumber': unitNumber.trim(),
        if (isAgent) 'agentId': profileId else 'ownerId': profileId,
        'numberOfBedrooms': numberOfBedrooms,
        'numberOfBathrooms': numberOfBathrooms,
        'numberParkingSpots': numberParkingSpots,
        'rentAmount': rentAmount,
        'type': type,
        'status': 'AVAILABLE',
        'roomSize': ?roomSize,
        'sizeUnit': ?_nonEmpty(sizeUnit),
        'floorNumber': ?floorNumber,
      },
    );
    if (result is! Map || _positiveResponseId(result['id']) == null) {
      throw const TanteApiException(
        'The property service returned an invalid created unit.',
      );
    }
    return Map<String, dynamic>.from(result);
  }

  Future<AuthSession> signIn({
    required String phoneNumber,
    required String password,
    required String role,
  }) async {
    final auth = await _request(
      'POST',
      '$authApiBaseUrl/v1/auth',
      body: {'phoneNumber': phoneNumber.trim(), 'passWord': password},
      authenticated: false,
    );
    final token = _string(auth['jwtToken']);
    if (token.isEmpty) {
      throw const TanteApiException(
        'The authentication service did not return a token.',
      );
    }

    late final dynamic user;
    try {
      user = await _request(
        'GET',
        '$authApiBaseUrl/v1/users/${Uri.encodeComponent(phoneNumber.trim())}',
        token: token,
      );
    } on TanteApiException catch (error) {
      if (error.statusCode == 404) {
        throw TanteUserProfileMissingException(
          phoneNumber: phoneNumber.trim(),
          token: token,
          role: role,
        );
      }
      rethrow;
    }
    final userId = _int(user['id']);
    if (userId == null) {
      throw const TanteApiException(
        'Your account profile is missing a user ID.',
      );
    }
    return AuthSession(
      phoneNumber: phoneNumber.trim(),
      token: token,
      userId: userId,
      role: role,
      email: _string(user['email']).isEmpty ? null : _string(user['email']),
      memberships: _maps(user['memberships']),
    );
  }

  Future<Map<String, dynamic>> registerAccount({
    required String phoneNumber,
    required String password,
  }) async {
    final result = await _request(
      'POST',
      '$authApiBaseUrl/v1/auth/account',
      body: {'phoneNumber': phoneNumber.trim(), 'passWord': password},
      authenticated: false,
    );
    if (result is! Map) {
      throw const TanteApiException(
        'The authentication service returned an invalid account.',
      );
    }
    return Map<String, dynamic>.from(result);
  }

  Future<AuthSession> createUserProfile({
    required String phoneNumber,
    required String firstName,
    required String lastName,
    required String token,
    required String role,
  }) async {
    final result = await _request(
      'POST',
      '$authApiBaseUrl/v1/users',
      token: token,
      body: {
        'firstName': firstName.trim(),
        'lastName': lastName.trim(),
        'phoneNumber': phoneNumber.trim(),
      },
    );
    if (result is! Map) {
      throw const TanteApiException(
        'The authentication service returned an invalid user profile.',
      );
    }
    final user = Map<String, dynamic>.from(result);
    final userId = _int(user['id']);
    if (userId == null) {
      throw const TanteApiException(
        'The authentication service returned a profile without a user ID.',
      );
    }
    return AuthSession(
      phoneNumber: phoneNumber.trim(),
      token: token,
      userId: userId,
      role: role,
      email: _string(user['email']).isEmpty ? null : _string(user['email']),
      memberships: _maps(user['memberships']),
    );
  }

  /// Agent profiles use the dedicated `/agents` API, not `/rentalprofiles`.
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

  Future<List<Map<String, dynamic>>> getLeaseApplicationsByRentalProfile(
    int rentalProfileId,
    String token,
  ) async {
    final result = await _request(
      'GET',
      '$rentApiBaseUrl/v1/lease-applications/rental-profile/$rentalProfileId',
      token: token,
    );
    return _validatedLeaseApplications(result);
  }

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

  List<Map<String, dynamic>> _validatedLeaseApplications(dynamic result) {
    if (result is! List || result.any((item) => item is! Map)) {
      throw const TanteApiException(
        'The rent service returned invalid lease applications.',
      );
    }
    return result.map((item) {
      final application = Map<String, dynamic>.from(item as Map);
      if (_int(application['id']) == null ||
          _int(application['unitId']) == null ||
          application['status'] is! String) {
        throw const TanteApiException(
          'The rent service returned an invalid lease application.',
        );
      }
      return application;
    }).toList();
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

  Future<List<Map<String, dynamic>>> getUnitsByAgentId(int agentId) async {
    final result = await _request(
      'GET',
      '$propertyApiBaseUrl/v1/units/agent/$agentId',
      authenticated: false,
    );
    if (result is! List || result.any((unit) => unit is! Map)) {
      throw const TanteApiException(
        'The property service returned invalid agent listings.',
      );
    }

    return result.map((rawUnit) {
      final unit = Map<String, dynamic>.from(rawUnit as Map);
      if (_positiveResponseId(unit['id']) == null ||
          unit['unitNumber'] is! String ||
          unit['status'] is! String ||
          unit['isListed'] is! bool ||
          !_isFiniteNumber(unit['rentAmount']) ||
          unit['propertyName'] is! String) {
        throw const TanteApiException(
          'The property service returned an invalid agent listing.',
        );
      }
      return unit;
    }).toList();
  }

  /// Agent workspace variant; public listing requests remain anonymous.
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

  Map<String, dynamic> _updatedRentalProfile(dynamic result, int profileId) {
    if (!_isRentalProfile(result, profileId)) {
      throw const TanteApiException(
        'The rent service returned an invalid updated rental profile.',
      );
    }
    return Map<String, dynamic>.from(result as Map);
  }

  bool _isRentalProfile(dynamic result, int profileId) =>
      result is Map &&
      _positiveResponseId(result['id']) == profileId &&
      result['name'] is String &&
      result['type'] is String &&
      result.containsKey('viewingServiceFee') &&
      (result['viewingServiceFee'] == null ||
          (result['viewingServiceFee'] is num &&
              (result['viewingServiceFee'] as num).isFinite)) &&
      result.containsKey('virtualAccountId') &&
      (result['virtualAccountId'] == null ||
          _positiveResponseId(result['virtualAccountId']) != null);

  int? _positiveResponseId(Object? value) {
    final id = value is int ? value : int.tryParse(value?.toString() ?? '');
    return id != null && id > 0 ? id : null;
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

  Map<String, dynamic> _tenantVirtualAccount(dynamic result, int tenantId) {
    if (result is! Map ||
        _positiveResponseId(result['id']) == null ||
        _positiveResponseId(result['tenantId']) != tenantId ||
        result['balance'] is! num ||
        !(result['balance'] as num).isFinite ||
        result['currency'] is! String ||
        (result['currency'] as String).trim().isEmpty ||
        result['active'] is! bool ||
        result['accountType'] is! String ||
        (result['accountType'] as String).trim().isEmpty) {
      throw const TanteApiException(
        'The payment service returned an invalid tenant virtual account.',
      );
    }
    return Map<String, dynamic>.from(result);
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

  Map<String, dynamic> _rentalVirtualAccount(dynamic result, int profileId) {
    if (result is! Map ||
        _positiveResponseId(result['id']) == null ||
        _positiveResponseId(result['rentalProfileId']) != profileId ||
        result['balance'] is! num ||
        !(result['balance'] as num).isFinite ||
        result['currency'] is! String ||
        (result['currency'] as String).trim().isEmpty ||
        result['active'] is! bool ||
        result['accountType'] is! String ||
        (result['accountType'] as String).trim().isEmpty) {
      throw const TanteApiException(
        'The payment service returned an invalid virtual account.',
      );
    }
    return Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>> createViewingBooking({
    required int rentalProfileId,
    required int unitId,
    required DateTime startTime,
    required int requesterUserAccountId,
    String? requesterPhoneNumber,
    required double serviceFee,
    required String token,
    String? notes,
  }) async {
    final endTime = startTime.add(const Duration(minutes: 100));
    final trimmedPhone = requesterPhoneNumber?.trim();
    final result = await _request(
      'POST',
      '$rentApiBaseUrl/v1/viewings/bookings',
      token: token,
      body: {
        'rentalProfileId': rentalProfileId,
        'unitId': unitId,
        'startTime': _formatLocalDateTime(startTime),
        'endTime': _formatLocalDateTime(endTime),
        'requesterUserAccountId': requesterUserAccountId,
        if (trimmedPhone != null && trimmedPhone.isNotEmpty)
          'requesterPhoneNumber': trimmedPhone,
        'serviceFee': serviceFee,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
    if (result is! Map) {
      throw const TanteApiException(
        'The rent service returned an invalid viewing booking.',
      );
    }
    return Map<String, dynamic>.from(result);
  }

  Future<List<Map<String, dynamic>>> getViewingBookings(
    int rentalProfileId,
    String token,
  ) async {
    final result = await _request(
      'GET',
      '$rentApiBaseUrl/v1/viewings/bookings/by-rental-profile/$rentalProfileId',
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

  Future<Map<String, dynamic>> approveViewingBooking({
    required int bookingId,
    required String token,
  }) {
    return _updateViewingBooking(
      bookingId: bookingId,
      action: 'approve',
      token: token,
    );
  }

  Future<Map<String, dynamic>> rejectViewingBooking({
    required int bookingId,
    required String token,
  }) {
    return _updateViewingBooking(
      bookingId: bookingId,
      action: 'reject',
      token: token,
    );
  }

  Future<Map<String, dynamic>> cancelViewingBooking({
    required int bookingId,
    required String token,
  }) {
    return _updateViewingBooking(
      bookingId: bookingId,
      action: 'cancel',
      token: token,
    );
  }

  Future<Map<String, dynamic>> recordViewingOutcome({
    required int bookingId,
    required String outcome,
    required String token,
    String? notes,
  }) {
    return _updateViewingBooking(
      bookingId: bookingId,
      action: 'outcome',
      token: token,
      body: {
        'outcome': outcome,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
  }

  Future<Map<String, dynamic>> _updateViewingBooking({
    required int bookingId,
    required String action,
    required String token,
    Object? body,
  }) async {
    final result = await _request(
      'PATCH',
      '$rentApiBaseUrl/v1/viewings/bookings/$bookingId/$action',
      token: token,
      body: body,
    );
    if (result is! Map) {
      throw const TanteApiException(
        'The rent service returned an invalid updated viewing booking.',
      );
    }
    final booking = Map<String, dynamic>.from(result);
    _validateViewingBooking(booking);
    return booking;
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

  Future<Map<String, dynamic>> createProperty({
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
    registeredBy: 'OWNER',
  );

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

  Future<Map<String, dynamic>> _createProperty({
    required int rentalProfileId,
    required int createdByUserId,
    required String token,
    required String name,
    required String type,
    required int numberOfBuildings,
    required Map<String, dynamic> address,
    required String registeredBy,
    String? description,
    String? developmentStatus,
    double? landSize,
    String? landSizeUnit,
    String? locationName,
    double latitude = 0,
    double longitude = 0,
  }) async {
    final result = await _request(
      'POST',
      '$propertyApiBaseUrl/v1/properties/rental-profile/$rentalProfileId',
      token: token,
      body: {
        'createdByUserAccountId': createdByUserId,
        'registeredBy': registeredBy,
        'name': name.trim(),
        'type': type,
        'numberOfBuildings': numberOfBuildings,
        'location': {
          'name': ?_nonEmpty(locationName),
          'latitude': latitude,
          'longitude': longitude,
          'address': address,
        },
        'description': ?_nonEmpty(description),
        'developmentStatus': ?developmentStatus,
        'landSize': ?landSize,
        'landSizeUnit': ?_nonEmpty(landSizeUnit),
      },
    );
    if (result is! Map) {
      throw const TanteApiException(
        'The property service returned an invalid created property.',
      );
    }
    return Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>> createBuilding({
    required int propertyId,
    required String token,
    required String name,
    required int number,
    required int numberOfFloors,
    required int createdByUserId,
    String? description,
  }) async {
    final result = await _request(
      'POST',
      '$propertyApiBaseUrl/v1/buildings/property/$propertyId',
      token: token,
      body: {
        'name': name.trim(),
        'number': number,
        'numberOfFloors': numberOfFloors,
        'createdByUserId': createdByUserId,
        'description': ?_nonEmpty(description),
      },
    );
    if (result is! Map || _int(result['id']) == null) {
      throw const TanteApiException(
        'The property service returned an invalid created building.',
      );
    }
    return Map<String, dynamic>.from(result);
  }

  /// Gets properties for a specific agent.
  /// Uses the agent-specific endpoint: GET /v1/properties/agents/{agentId}
  Future<List<Map<String, dynamic>>> getPropertiesByAgentId(int agentId) async {
    final result = await _request(
      'GET',
      '$propertyApiBaseUrl/v1/properties/agents/$agentId',
      authenticated: false,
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

  /// Gets properties for a specific owner.
  /// Uses the owner-specific endpoint: GET /v1/properties/owners/{ownerId}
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

  @Deprecated('Use getPropertiesByAgentId or getPropertiesByOwnerId instead')
  Future<List<Map<String, dynamic>>> getProperties(
    int rentalProfileId,
    String token,
  ) async {
    final result = await _request(
      'GET',
      '$propertyApiBaseUrl/v1/properties/rental-profile/$rentalProfileId',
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

  @Deprecated('Use getUnitsByAgentId instead')
  Future<List<Map<String, dynamic>>> getRentalProfileUnits(
    int rentalProfileId,
    String token,
  ) => _getOwnerUnits(rentalProfileId, token, legacy: true);

  Future<List<Map<String, dynamic>>> getUnitsByOwnerId(
    int ownerId,
    String token,
  ) => _getOwnerUnits(ownerId, token, legacy: false);

  Future<List<Map<String, dynamic>>> _getOwnerUnits(
    int rentalProfileId,
    String token, {
    required bool legacy,
  }) async {
    final result = await _request(
      'GET',
      '$propertyApiBaseUrl/v1/units/${legacy ? 'rental-profile' : 'owner'}/$rentalProfileId',
      token: token,
    );
    if (result is! List || result.any((unit) => unit is! Map)) {
      throw const TanteApiException(
        'The property service returned an invalid rental unit list.',
      );
    }
    return result.map((unit) {
      final parsed = Map<String, dynamic>.from(unit as Map);
      final id = _int(parsed['id']);
      final images = parsed['images'];
      if (id == null ||
          id <= 0 ||
          (images != null &&
              (images is! List || images.any((image) => image is! Map)))) {
        throw const TanteApiException(
          'The property service returned an invalid rental unit.',
        );
      }
      return parsed;
    }).toList();
  }

  Future<PropertySearchPage> searchProperties({
    required String query,
    required int page,
    required String token,
  }) async {
    final keyword = query.trim();
    if (keyword.isEmpty || page < 0) {
      throw const TanteApiException('Enter a search term and a valid page.');
    }
    final uri = Uri.parse('$propertyApiBaseUrl/v1/properties/search').replace(
      queryParameters: {'query': keyword, 'page': '$page', 'size': '20'},
    );
    final result = await _request('GET', uri.toString(), token: token);
    if (result is! Map ||
        result['items'] is! List ||
        (result['items'] as List).any((item) => item is! Map) ||
        result['hasNext'] is! bool ||
        result['hasPrevious'] is! bool) {
      throw const TanteApiException(
        'The property service returned an invalid search response.',
      );
    }
    final data = Map<String, dynamic>.from(result);
    return PropertySearchPage(
      items: (data['items'] as List)
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList(),
      page: _requiredInt(data, 'page'),
      totalPages: _requiredInt(data, 'totalPages'),
      totalElements: _requiredInt(data, 'totalElements'),
      hasNext: data['hasNext'] as bool,
      hasPrevious: data['hasPrevious'] as bool,
    );
  }

  Future<List<LeaseUnitOption>> getAvailableLeaseUnits(
    int rentalProfileId,
    String token,
  ) async {
    final result = await _request(
      'GET',
      '$propertyApiBaseUrl/v1/properties/rental-profile/$rentalProfileId',
      token: token,
    );
    if (result is! List || result.any((property) => property is! Map)) {
      throw const TanteApiException(
        'The property service returned an invalid property list.',
      );
    }

    final availableUnits = <LeaseUnitOption>[];
    for (final propertyValue in result) {
      final property = Map<String, dynamic>.from(propertyValue as Map);
      final buildings = property['buildings'];
      if (buildings != null &&
          (buildings is! List ||
              buildings.any((building) => building is! Map))) {
        throw const TanteApiException(
          'The property service returned invalid building details.',
        );
      }
      for (final buildingValue in buildings as List? ?? const []) {
        final building = Map<String, dynamic>.from(buildingValue as Map);
        final units = building['units'];
        if (units != null &&
            (units is! List || units.any((unit) => unit is! Map))) {
          throw const TanteApiException(
            'The property service returned invalid unit details.',
          );
        }
        for (final unitValue in units as List? ?? const []) {
          final unit = Map<String, dynamic>.from(unitValue as Map);
          final status = unit['status']?.toString();
          if (status != null && status.toUpperCase() != 'AVAILABLE') continue;
          availableUnits.add(
            LeaseUnitOption(
              id: _requiredInt(unit, 'id'),
              unitNumber: _requiredString(unit, 'unitNumber'),
              propertyName: _requiredString(property, 'name'),
              buildingName:
                  building['name']?.toString() ??
                  building['code']?.toString() ??
                  'Building',
              type: unit['type']?.toString() ?? 'Unit',
              status: status,
              rentAmount: _requiredDouble(unit, 'rentAmount'),
            ),
          );
        }
      }
    }
    return availableUnits;
  }

  Future<Map<String, dynamic>> assignLeaseUnit({
    required int leaseId,
    required int unitId,
    required String token,
  }) {
    return _updateLease(
      leaseId: leaseId,
      endpoint: 'unit',
      token: token,
      body: {'unitId': unitId},
    );
  }

  Future<List<Map<String, dynamic>>> getLandlordLeases(
    int rentalProfileId,
    String token,
  ) => getLeasesByRentalProfile(rentalProfileId, token);

  Future<List<Map<String, dynamic>>> getLeasesByRentalProfile(
    int rentalProfileId,
    String token,
  ) async {
    final result = await _request(
      'GET',
      '$rentApiBaseUrl/v1/leases/rental-profile/$rentalProfileId',
      token: token,
    );
    final leases = _requiredMaps(
      result,
      'The rent service returned an invalid lease list.',
    );
    if (leases.any(
      (lease) =>
          _positiveResponseId(lease['id']) == null ||
          lease['status'] is! String,
    )) {
      throw const TanteApiException(
        'The rent service returned an invalid lease list.',
      );
    }
    return leases;
  }

  Future<Map<String, dynamic>> getMonthlyRentCollectionSummary({
    required int rentalProfileId,
    required int month,
    required int year,
    required String token,
  }) async {
    final result = await _request(
      'GET',
      '$rentApiBaseUrl/v1/leases/rental-profile/$rentalProfileId/monthly-rent-summary?month=$month&year=$year',
      token: token,
    );
    if (result is! Map ||
        !_isFiniteNumber(result['totalExpectedAmount']) ||
        !_isFiniteNumber(result['totalAmountPaid']) ||
        !_isFiniteNumber(result['totalOutstandingAmount']) ||
        !_isFiniteNumber(result['progressPercentage'])) {
      throw const TanteApiException(
        'The rent service returned an invalid monthly rent summary.',
      );
    }
    return Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>> createLandlordLease({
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
  }) async {
    if (rentalProfileId <= 0 ||
        tenantFirstName.trim().isEmpty ||
        tenantLastName.trim().isEmpty ||
        tenantPhoneNumber.trim().isEmpty ||
        rentAmount < 0 ||
        !rentAmount.isFinite) {
      throw const TanteApiException('Enter all required lease details.');
    }
    final start = DateTime.tryParse(startDate);
    final end = DateTime.tryParse(endDate);
    if (start == null || end == null || !start.isBefore(end)) {
      throw const TanteApiException(
        'The lease end date must be after the start date.',
      );
    }
    const frequencies = {'DAILY', 'WEEKLY', 'MONTHLY', 'YEARLY'};
    if (!frequencies.contains(rentFrequency)) {
      throw const TanteApiException('Select a valid rent frequency.');
    }

    final result = await _request(
      'POST',
      '$rentApiBaseUrl/v1/leases/landlord',
      token: token,
      body: {
        'rentalProfileId': rentalProfileId,
        'unitId': ?unitId,
        'tenantFirstName': tenantFirstName.trim(),
        'tenantLastName': tenantLastName.trim(),
        'tenantPhoneNumber': tenantPhoneNumber.trim(),
        'startDate': startDate,
        'endDate': endDate,
        'rent': {
          'id': 0,
          'amount': rentAmount,
          'currency': 'TZS',
          'frequency': rentFrequency,
        },
        'leaseTerms': leaseTerms,
        'fullLeasePaymentRequired': fullLeasePaymentRequired,
      },
    );
    if (result is! Map) {
      throw const TanteApiException(
        'The rent service returned an invalid created lease.',
      );
    }
    final lease = Map<String, dynamic>.from(result);
    _validateLeaseDetails(lease);
    return lease;
  }

  Future<Map<String, dynamic>> getLeaseDetails(
    int leaseId,
    String token,
  ) async {
    final result = await _request(
      'GET',
      '$rentApiBaseUrl/v1/leases/$leaseId',
      token: token,
    );
    if (result is! Map) {
      throw const TanteApiException(
        'The rent service returned invalid lease details.',
      );
    }
    final lease = Map<String, dynamic>.from(result);
    _validateLeaseDetails(lease);
    return lease;
  }

  Future<Map<String, dynamic>> updateLeaseDates({
    required int leaseId,
    required String startDate,
    required String endDate,
    required String token,
  }) {
    return _updateLease(
      leaseId: leaseId,
      endpoint: 'dates',
      token: token,
      body: {'startDate': startDate, 'endDate': endDate},
    );
  }

  Future<Map<String, dynamic>> updateLeaseRent({
    required int leaseId,
    required double amount,
    required String currency,
    required String frequency,
    required bool fullLeasePaymentRequired,
    required String token,
  }) {
    return _updateLease(
      leaseId: leaseId,
      endpoint: 'rent',
      token: token,
      body: {
        'rent': {
          'amount': amount,
          'currency': currency,
          'frequency': frequency,
        },
        'fullLeasePaymentRequired': fullLeasePaymentRequired,
      },
    );
  }

  Future<Map<String, dynamic>> updateLeaseTerms({
    required int leaseId,
    required String leaseTerms,
    required String token,
  }) {
    return _updateLease(
      leaseId: leaseId,
      endpoint: 'terms',
      token: token,
      body: {'leaseTerms': leaseTerms},
    );
  }

  Future<Map<String, dynamic>> _updateLease({
    required int leaseId,
    required String endpoint,
    required String token,
    required Map<String, dynamic> body,
  }) async {
    final result = await _request(
      'PATCH',
      '$rentApiBaseUrl/v1/leases/$leaseId/$endpoint',
      token: token,
      body: body,
    );
    if (result is! Map) {
      throw const TanteApiException(
        'The rent service returned invalid updated lease details.',
      );
    }
    final lease = Map<String, dynamic>.from(result);
    _validateLeaseDetails(lease);
    return lease;
  }

  Future<Map<String, dynamic>> getLeaseRentSummary(
    int leaseId,
    String token,
  ) async {
    final result = await _request(
      'GET',
      '$rentApiBaseUrl/v1/leases/rent/summary/$leaseId',
      token: token,
    );
    if (result is! Map ||
        !_isNumber(result['totalExpectedAmount']) ||
        !_isNumber(result['totalPaidAmount']) ||
        !_isNumber(result['totalOutstandingAmount']) ||
        result['paymentBlocks'] is! List ||
        (result['paymentBlocks'] as List).any((block) => block is! Map)) {
      throw const TanteApiException(
        'The rent service returned an invalid lease payment summary.',
      );
    }
    return Map<String, dynamic>.from(result);
  }

  Future<String> recordTenantLeasePayment({
    required int tenantId,
    required int paymentBlockId,
    required double amount,
    required String currency,
    required int payerUserId,
    required String method,
    required String token,
    String? reference,
    String? note,
  }) async {
    final result = await _request(
      'POST',
      '$rentApiBaseUrl/v1/payment-blocks/tenant/$tenantId/record-payment',
      token: token,
      body: {
        'paymentBlockId': paymentBlockId,
        'amount': amount,
        'currency': currency,
        'payerUserId': payerUserId,
        'method': method,
        'reference': reference?.trim() ?? '',
        'note': note?.trim() ?? '',
      },
    );
    if (result is! String || result.trim().isEmpty) {
      throw const TanteApiException(
        'The rent service returned an invalid payment confirmation.',
      );
    }
    return result;
  }

  Future<String> recordLeasePayment({
    required int rentalProfileId,
    required int paymentBlockId,
    required double amount,
    required String currency,
    required int payerUserId,
    required String method,
    required String reference,
    required String token,
    String? note,
  }) async {
    final result = await _request(
      'POST',
      '$rentApiBaseUrl/v1/payment-blocks/rental-profile/$rentalProfileId/record-payment',
      token: token,
      body: {
        'paymentBlockId': paymentBlockId,
        'amount': amount,
        'currency': currency,
        'payerUserId': payerUserId,
        'method': method,
        'reference': reference.trim(),
        'note': note?.trim() ?? '',
      },
    );
    if (result is! String || result.trim().isEmpty) {
      throw const TanteApiException(
        'The rent service returned an invalid payment confirmation.',
      );
    }
    return result;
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

  Map<String, dynamic> _validateTenantProfile(
    dynamic result,
    int userId, {
    int? tenantId,
  }) {
    if (result is! Map ||
        _positiveResponseId(result['id']) == null ||
        (tenantId != null && _positiveResponseId(result['id']) != tenantId) ||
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
  }

  bool _validEmail(String value) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value);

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

  Future<Map<String, dynamic>> getViewingBookingByReference(
    String reference,
    String token,
  ) async {
    final normalized = reference.trim();
    if (normalized.isEmpty) {
      throw const TanteApiException('A viewing reference is required.');
    }
    final result = await _request(
      'GET',
      '$rentApiBaseUrl/v1/viewings/bookings/by-reference/${Uri.encodeComponent(normalized)}',
      token: token,
    );
    if (result is! Map) {
      throw const TanteApiException(
        'The rent service returned invalid viewing details.',
      );
    }
    final booking = Map<String, dynamic>.from(result);
    _validateViewingBooking(booking);
    return booking;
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
      '$rentApiBaseUrl/v1/lease-invitations/${Uri.encodeComponent(invitationToken)}/landlord/accept?landlordId=$agentProfileId',
      token: token,
    );
  }

  Future<dynamic> _request(
    String method,
    String url, {
    Object? body,
    String? token,
    bool authenticated = true,
  }) async {
    final headers = <String, String>{'Accept': 'application/json'};
    if (body != null) headers['Content-Type'] = 'application/json';
    if (authenticated && token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    try {
      final uri = Uri.parse(url);
      final response = switch (method) {
        'POST' =>
          await _client
              .post(
                uri,
                headers: headers,
                body: body == null ? null : jsonEncode(body),
              )
              .timeout(const Duration(seconds: 20)),
        'PATCH' =>
          await _client
              .patch(
                uri,
                headers: headers,
                body: body == null ? null : jsonEncode(body),
              )
              .timeout(const Duration(seconds: 20)),
        'DELETE' =>
          await _client
              .delete(uri, headers: headers)
              .timeout(const Duration(seconds: 20)),
        'GET' =>
          await _client
              .get(uri, headers: headers)
              .timeout(const Duration(seconds: 20)),
        _ => throw const TanteApiException('Unsupported API request.'),
      };
      return _decodeResponse(response);
    } on TanteApiException {
      rethrow;
    } catch (_) {
      throw const TanteApiException(
        'Could not connect to Tante. Check your connection and try again.',
      );
    }
  }

  Future<dynamic> _multipartPost(
    String url, {
    required List<int> bytes,
    required String fileName,
    String? contentType,
    Map<String, String> fields = const {},
    required String token,
  }) async {
    try {
      final request = http.MultipartRequest('POST', Uri.parse(url));
      request.headers['Accept'] = 'application/json';
      if (token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }
      request.fields.addAll(fields);
      MediaType? parsedMediaType;
      if (contentType != null && contentType.contains('/')) {
        try {
          parsedMediaType = MediaType.parse(contentType);
        } catch (_) {
          parsedMediaType = null;
        }
      }
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: fileName,
          contentType: parsedMediaType,
        ),
      );
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 30));
      final response = await http.Response.fromStream(streamed);
      return _decodeResponse(response);
    } on TanteApiException {
      rethrow;
    } catch (_) {
      throw const TanteApiException(
        'Could not connect to Tante. Check your connection and try again.',
      );
    }
  }

  dynamic _decodeResponse(http.Response response) {
    dynamic decoded;
    try {
      decoded = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(response.body);
    } on FormatException {
      throw const TanteApiException(
        'The server returned an unreadable response.',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map
          ? _apiErrorMessage(Map<String, dynamic>.from(decoded))
          : '';
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw TanteApiException(
          message.isEmpty || message == 'UNAUTHORIZED'
              ? 'Sign-in failed. Check your phone number and password.'
              : message,
          statusCode: response.statusCode,
        );
      }
      throw TanteApiException(
        message.isEmpty ? 'Request failed (${response.statusCode}).' : message,
        statusCode: response.statusCode,
      );
    }
    if (decoded is Map &&
        decoded.containsKey('success') &&
        decoded['success'] == false) {
      final message = _apiErrorMessage(Map<String, dynamic>.from(decoded));
      throw TanteApiException(
        message.isEmpty ? 'The request could not be completed.' : message,
      );
    }
    if (decoded is Map && decoded.containsKey('data')) return decoded['data'];
    return decoded;
  }

  static List<Map<String, dynamic>> _maps(dynamic value) {
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  static List<Map<String, dynamic>> _requiredMaps(dynamic value, String error) {
    if (value is! List ||
        value.any(
          (item) => item is! Map || item.keys.any((key) => key is! String),
        )) {
      throw TanteApiException(error);
    }
    return value.map((item) => Map<String, dynamic>.from(item as Map)).toList();
  }

  static String _string(dynamic value) => value?.toString() ?? '';

  static String? _nonEmpty(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  static String _apiErrorMessage(Map<String, dynamic> response) {
    final message = _string(response['message']).trim();
    final details = _formatErrorDetails(response['data']);
    if (details.isNotEmpty && _isMachineReadableError(message)) {
      return details;
    }
    if (message.isNotEmpty) return message;
    return details;
  }

  static bool _isMachineReadableError(String message) {
    return RegExp(r'^[A-Z][A-Z0-9_]*$').hasMatch(message);
  }

  static String _formatErrorDetails(Object? value) {
    if (value is String) return value.trim();
    if (value is List) {
      return value
          .map(_formatErrorDetails)
          .where((detail) => detail.isNotEmpty)
          .join('; ');
    }
    if (value is Map) {
      return value.entries
          .map((entry) {
            final detail = _formatErrorDetails(entry.value);
            return detail.isEmpty ? '' : '${entry.key}: $detail';
          })
          .where((detail) => detail.isNotEmpty)
          .join('; ');
    }
    return '';
  }

  static int? _int(dynamic value) =>
      value is num ? value.toInt() : int.tryParse(_string(value));
}

void _validateViewingBooking(Map<String, dynamic> booking) {
  final requiredIntegerFields = [
    'id',
    'rentalProfileId',
    'unitId',
    'requesterUserId',
  ];
  final hasInvalidInteger = requiredIntegerFields.any((field) {
    final value = booking[field];
    return value is! num && int.tryParse(value?.toString() ?? '') == null;
  });
  final requiredStringFields = [
    'reference',
    'startTime',
    'endTime',
    'status',
    'paymentStatus',
  ];
  final hasInvalidString = requiredStringFields.any((field) {
    final value = booking[field];
    return value is! String || value.trim().isEmpty;
  });
  final fee = booking['serviceFee'];
  final outcome = booking['outcome'];
  if (hasInvalidInteger ||
      hasInvalidString ||
      (fee is! num && double.tryParse(fee?.toString() ?? '') == null) ||
      (outcome != null && outcome is! Map)) {
    throw const TanteApiException(
      'The rent service returned an invalid viewing booking.',
    );
  }
}

int _requiredInt(Map<String, dynamic> json, String key) {
  final value = json[key];
  final parsed = value is num
      ? value.toInt()
      : int.tryParse(value?.toString() ?? '');
  if (parsed == null) {
    throw TanteApiException(
      'The property service returned an invalid $key value.',
    );
  }
  return parsed;
}

double _requiredDouble(Map<String, dynamic> json, String key) {
  final value = json[key];
  final parsed = value is num
      ? value.toDouble()
      : double.tryParse(value?.toString() ?? '');
  if (parsed == null) {
    throw TanteApiException(
      'The property service returned an invalid $key value.',
    );
  }
  return parsed;
}

String _requiredString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.isEmpty) {
    throw TanteApiException(
      'The property service returned an invalid $key value.',
    );
  }
  return value;
}

String _formatLocalDateTime(DateTime value) {
  String twoDigits(int component) => component.toString().padLeft(2, '0');
  return '${value.year}-${twoDigits(value.month)}-${twoDigits(value.day)}'
      'T${twoDigits(value.hour)}:${twoDigits(value.minute)}:${twoDigits(value.second)}';
}

Map<String, dynamic> _requiredMap(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! Map) {
    throw TanteApiException('The property service returned an invalid $key.');
  }
  return Map<String, dynamic>.from(value);
}

bool _isNumber(Object? value) =>
    value is num || double.tryParse(value?.toString() ?? '') != null;

bool _isFiniteNumber(Object? value) {
  final number = value is num
      ? value.toDouble()
      : double.tryParse(value?.toString() ?? '');
  return number != null && number.isFinite;
}

void _validateLeaseDetails(Map<String, dynamic> lease) {
  final rent = lease['rent'];
  final invitations = lease['invitations'];
  final tenant = lease['tenant'];
  if (!_isNumber(lease['id']) ||
      lease['status'] is! String ||
      (lease['status'] as String).trim().isEmpty ||
      lease['startDate'] is! String ||
      (lease['startDate'] as String).trim().isEmpty ||
      lease['endDate'] is! String ||
      (lease['endDate'] as String).trim().isEmpty ||
      rent is! Map ||
      !_isNumber(rent['amount']) ||
      rent['currency'] is! String ||
      (rent['currency'] as String).trim().isEmpty ||
      rent['frequency'] is! String ||
      (rent['frequency'] as String).trim().isEmpty ||
      (tenant != null && tenant is! Map) ||
      (invitations != null &&
          (invitations is! List ||
              invitations.any((invitation) => invitation is! Map)))) {
    throw const TanteApiException(
      'The rent service returned invalid lease details.',
    );
  }
}
