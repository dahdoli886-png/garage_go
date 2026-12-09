import 'firestore_values.dart';

enum WorkshopSpecialization {
  generalMechanics,
  automotiveElectrical,
  computerDiagnostics,
  oilAndFilters,
  tires,
  brakes,
  airConditioningAndCooling,
  engineAndTransmission,
  hybridAndElectric,
  bodyworkAndPainting;

  String get labelKey => 'specialization_$name';

  static List<WorkshopSpecialization> read(Object? value) => [
    if (value is List)
      for (final category in values)
        if (value.contains(category.name)) category,
  ];

  static List<String> ids(Iterable<WorkshopSpecialization> selected) => [
    for (final category in values)
      if (selected.contains(category)) category.name,
  ];
}

class WorkshopDirectoryEntry {
  const WorkshopDirectoryEntry({
    required this.id,
    required this.displayName,
    required this.specializations,
    required this.reviewCount,
    required this.averageRating,
    this.imageUrl,
  });

  final String id;
  final String displayName;
  final String? imageUrl;
  final List<WorkshopSpecialization> specializations;
  final int? reviewCount;
  final double? averageRating;

  static WorkshopDirectoryEntry? fromMap(
    String id,
    Map<String, dynamic>? data,
  ) {
    if (firestoreDocumentId(id) == null ||
        id == 'all' ||
        data == null ||
        data['workshopId'] != id ||
        data['approved'] != true) {
      return null;
    }
    final name = firestoreString(data['displayName'])?.trim();
    if (name == null) return null;
    final count = data['reviewCount'];
    final average = data['averageRating'];
    final unrated = count == 0 && average == null;
    final rated =
        count is int &&
        count > 0 &&
        average is num &&
        average.isFinite &&
        average >= 1 &&
        average <= 5;
    return WorkshopDirectoryEntry(
      id: id,
      displayName: name,
      imageUrl: firestoreImageUrl(data['imageUrl']),
      specializations: WorkshopSpecialization.read(data['specializationIds']),
      reviewCount: unrated
          ? 0
          : rated
          ? count
          : null,
      averageRating: rated ? average.toDouble() : null,
    );
  }

  static WorkshopDirectoryEntry? selection(
    Iterable<WorkshopDirectoryEntry> entries,
    String? id,
  ) {
    for (final entry in entries) {
      if (entry.id == id) return entry;
    }
    return null;
  }
}
