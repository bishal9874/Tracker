class AlertLocation {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final double radiusInMeters;
  bool isActive;
  bool hasTriggered;

  /// If true, sound stops automatically when user exits the radius.
  bool autoStopOnExit;

  /// Runtime-only flag: true while user is currently inside the radius.
  /// Not persisted — recalculated every GPS update.
  bool isUserInside;

  AlertLocation({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.radiusInMeters = 500,
    this.isActive = true,
    this.hasTriggered = false,
    this.autoStopOnExit = true,
    this.isUserInside = false,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'latitude': latitude,
    'longitude': longitude,
    'radiusInMeters': radiusInMeters,
    'isActive': isActive,
    'hasTriggered': hasTriggered,
    'autoStopOnExit': autoStopOnExit,
  };

  factory AlertLocation.fromJson(Map<String, dynamic> json) => AlertLocation(
    id: json['id'] as String,
    name: json['name'] as String,
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    radiusInMeters: (json['radiusInMeters'] as num?)?.toDouble() ?? 500,
    isActive: json['isActive'] as bool? ?? true,
    hasTriggered: json['hasTriggered'] as bool? ?? false,
    autoStopOnExit: json['autoStopOnExit'] as bool? ?? true,
  );

  @override
  String toString() =>
      'AlertLocation(name: $name, lat: $latitude, lng: $longitude, radius: $radiusInMeters)';
}
