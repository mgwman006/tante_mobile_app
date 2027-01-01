part of '../tante_api.dart';

/// App-specific API surface.
mixin ListingApi on TanteApiBase {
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
}
