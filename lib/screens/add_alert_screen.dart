import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;

import '../models/alert_location.dart';

/// Search result from Nominatim OSM
class _PlaceResult {
  final String displayName;
  final String shortName;
  final String area;
  final double lat;
  final double lng;

  _PlaceResult({
    required this.displayName,
    required this.shortName,
    required this.area,
    required this.lat,
    required this.lng,
  });

  factory _PlaceResult.fromJson(Map<String, dynamic> json) {
    final parts = (json['display_name'] as String).split(', ');
    return _PlaceResult(
      displayName: json['display_name'] as String,
      shortName: parts.isNotEmpty ? parts[0] : '',
      area: parts.length > 1 ? parts.sublist(1).join(', ') : '',
      lat: double.parse(json['lat'] as String),
      lng: double.parse(json['lon'] as String),
    );
  }
}

class AddAlertScreen extends StatefulWidget {
  final Position? currentPosition;

  const AddAlertScreen({super.key, this.currentPosition});

  @override
  State<AddAlertScreen> createState() => _AddAlertScreenState();
}

class _AddAlertScreenState extends State<AddAlertScreen> {
  final _nameController = TextEditingController();
  final _searchController = TextEditingController();
  double _radius = 500;
  GoogleMapController? _mapController;
  LatLng? _selectedLocation;
  String _selectedAddress = '';
  bool _isLoadingAddress = false;

  // Source (current position)
  LatLng? _sourceLocation;
  String _sourceAddress = '';

  // Search state
  List<_PlaceResult> _searchResults = [];
  bool _isSearching = false;
  Timer? _debounceTimer;

  // Full-screen map mode
  bool _fullMapMode = false;

  static const String _nominatimBase = 'https://nominatim.openstreetmap.org';

  @override
  void initState() {
    super.initState();
    if (widget.currentPosition != null) {
      _sourceLocation = LatLng(
        widget.currentPosition!.latitude,
        widget.currentPosition!.longitude,
      );
      _reverseGeocode(
        _sourceLocation!.latitude,
        _sourceLocation!.longitude,
        isSource: true,
      );
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _searchController.dispose();
    _mapController?.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  // ─────────────────────── Geocoding ───────────────────────────────────

  void _onSearchChanged(String query) {
    _debounceTimer?.cancel();
    if (query.trim().length < 3) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
      return;
    }
    _debounceTimer = Timer(const Duration(milliseconds: 600), () {
      _searchPlaces(query.trim());
    });
  }

  Future<void> _searchPlaces(String query) async {
    if (!mounted) return;
    setState(() => _isSearching = true);
    try {
      final bias = _sourceLocation ?? const LatLng(20.5937, 78.9629);
      final url = Uri.parse(
        '$_nominatimBase/search'
        '?q=${Uri.encodeComponent(query)}'
        '&format=json'
        '&addressdetails=1'
        '&limit=6'
        '&viewbox=${bias.longitude - 1},${bias.latitude + 1},'
        '${bias.longitude + 1},${bias.latitude - 1}'
        '&bounded=0',
      );
      final response = await http.get(
        url,
        headers: {'User-Agent': 'TrackerAlertApp/1.0'},
      );
      if (!mounted) return;
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as List;
        setState(() {
          _searchResults = data.map((e) => _PlaceResult.fromJson(e)).toList();
        });
      } else {
        setState(() => _searchResults = []);
      }
    } catch (e) {
      debugPrint('Search error: $e');
      if (mounted) setState(() => _searchResults = []);
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  Future<void> _reverseGeocode(
    double lat,
    double lng, {
    bool isSource = false,
  }) async {
    if (!isSource) setState(() => _isLoadingAddress = true);
    try {
      final url = Uri.parse(
        '$_nominatimBase/reverse?lat=$lat&lon=$lng&format=json',
      );
      final response = await http.get(
        url,
        headers: {'User-Agent': 'TrackerAlertApp/1.0'},
      );
      if (!mounted) return;
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final address = data['display_name'] as String? ?? '';
        setState(() {
          if (isSource) {
            _sourceAddress = address;
          } else {
            _selectedAddress = address;
          }
        });
      }
    } catch (e) {
      debugPrint('Reverse geocode error: $e');
    } finally {
      if (mounted && !isSource) setState(() => _isLoadingAddress = false);
    }
  }

  void _selectPlace(_PlaceResult place) {
    final loc = LatLng(place.lat, place.lng);
    setState(() {
      _selectedLocation = loc;
      _selectedAddress = place.displayName;
      if (_nameController.text.isEmpty) {
        _nameController.text = place.shortName;
      }
      _searchResults = [];
      _searchController.clear();
    });
    _mapController?.animateCamera(CameraUpdate.newLatLngZoom(loc, 15));
    FocusScope.of(context).unfocus();
  }

  /// Called when user taps the map — sets destination
  void _onMapTap(LatLng position) {
    setState(() {
      _selectedLocation = position;
      _selectedAddress = '';
      _searchResults = [];
    });
    _reverseGeocode(position.latitude, position.longitude);

    // In full-screen mode, show a confirmation sheet
    if (_fullMapMode) {
      _showTapConfirmSheet(position);
    }
  }

  /// Bottom sheet shown after tapping in full-screen map mode
  void _showTapConfirmSheet(LatLng position) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 20),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF4F46E5).withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.location_on_rounded,
                    color: Color(0xFF4F46E5),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Location Selected',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1E1E2E),
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 3),
                      StatefulBuilder(
                        builder: (ctx, innerSet) => Text(
                          _isLoadingAddress
                              ? 'Getting address...'
                              : _selectedAddress.isNotEmpty
                              ? _selectedAddress
                              : '${position.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)}',
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF64748B),
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.pin_drop_outlined,
                    size: 14,
                    color: Color(0xFF64748B),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${position.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      // Clear selection
                      setState(() {
                        _selectedLocation = null;
                        _selectedAddress = '';
                      });
                      Navigator.pop(ctx);
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF64748B),
                      side: const BorderSide(color: Color(0xFFE2E8F0)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(ctx); // close sheet
                      setState(() => _fullMapMode = false); // exit map mode
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF4F46E5),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Confirm Location',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────── Helpers ─────────────────────────────────────

  double? _distanceMeters() {
    if (_sourceLocation == null || _selectedLocation == null) return null;
    const R = 6371000.0;
    final dLat = _toRad(
      _selectedLocation!.latitude - _sourceLocation!.latitude,
    );
    final dLon = _toRad(
      _selectedLocation!.longitude - _sourceLocation!.longitude,
    );
    final a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRad(_sourceLocation!.latitude)) *
            cos(_toRad(_selectedLocation!.latitude)) *
            sin(dLon / 2) *
            sin(dLon / 2);
    return R * 2 * atan2(sqrt(a), sqrt(1 - a));
  }

  double _toRad(double deg) => deg * pi / 180;

  String _fmtDist(double m) =>
      m >= 1000 ? '${(m / 1000).toStringAsFixed(1)} km' : '${m.round()} m';

  String _fmtCoord(double v) => v.toStringAsFixed(6);

  void _copyToClipboard(String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Copied to clipboard'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _saveAlert() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _showError('Please enter a location name');
      return;
    }
    if (_selectedLocation == null) {
      _showError('Please search or tap the map to select a destination');
      return;
    }
    Navigator.pop(
      context,
      AlertLocation(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        name: name,
        latitude: _selectedLocation!.latitude,
        longitude: _selectedLocation!.longitude,
        radiusInMeters: _radius,
      ),
    );
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: Colors.red.shade600,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  // ─────────────────────── Build ───────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // Full-screen map mode
    if (_fullMapMode) return _buildFullMapScreen();

    final initial =
        _selectedLocation ?? _sourceLocation ?? const LatLng(20.5937, 78.9629);
    final dist = _distanceMeters();

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      appBar: AppBar(
        title: const Text('Add Alert'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          if (_selectedLocation != null)
            TextButton(
              onPressed: _saveAlert,
              child: const Text(
                'SAVE',
                style: TextStyle(
                  color: Color(0xFF4F46E5),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          // ── Search bar ──
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Column(
              children: [
                _buildSearchBar(),
                if (_isSearching || _searchResults.isNotEmpty)
                  _buildSearchResults(),
              ],
            ),
          ),

          const SizedBox(height: 8),

          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Source → Destination card ──
                  if (_sourceLocation != null || _selectedLocation != null)
                    _buildRouteCard(dist),

                  const SizedBox(height: 14),

                  // ── Map section header ──
                  Row(
                    children: [
                      _sectionLabel('Select on Map'),
                      const Spacer(),
                      // Open full-screen map button
                      GestureDetector(
                        onTap: () => setState(() => _fullMapMode = true),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF4F46E5).withOpacity(0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(0xFF4F46E5).withOpacity(0.2),
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.open_in_full_rounded,
                                size: 13,
                                color: Color(0xFF4F46E5),
                              ),
                              SizedBox(width: 5),
                              Text(
                                'Full Screen',
                                style: TextStyle(
                                  color: Color(0xFF4F46E5),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // ── Inline map ──
                  Stack(
                    children: [
                      Container(
                        height: 220,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.04),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: GoogleMap(
                          initialCameraPosition: CameraPosition(
                            target: initial,
                            zoom: 13,
                          ),
                          onMapCreated: (c) => _mapController = c,
                          onTap: _onMapTap,
                          markers: _buildMarkers(),
                          polylines: _buildPolyline(),
                          circles: _selectedLocation != null
                              ? {
                                  Circle(
                                    circleId: const CircleId('radius'),
                                    center: _selectedLocation!,
                                    radius: _radius,
                                    fillColor: const Color(
                                      0xFF4F46E5,
                                    ).withOpacity(0.1),
                                    strokeColor: const Color(0xFF4F46E5),
                                    strokeWidth: 2,
                                  ),
                                }
                              : {},
                          myLocationEnabled: true,
                          myLocationButtonEnabled: false,
                          zoomControlsEnabled: false,
                          mapToolbarEnabled: false,
                        ),
                      ),

                      // Tap hint overlay (shown when no location selected)
                      if (_selectedLocation == null)
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              vertical: 8,
                              horizontal: 14,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.45),
                              borderRadius: const BorderRadius.vertical(
                                bottom: Radius.circular(16),
                              ),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.touch_app_rounded,
                                  color: Colors.white70,
                                  size: 16,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Tap anywhere on the map to set alert point',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                      // Selected location chip (shown after selection)
                      if (_selectedLocation != null)
                        Positioned(
                          bottom: 8,
                          left: 8,
                          right: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.1),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.location_on_rounded,
                                  color: Color(0xFF4F46E5),
                                  size: 14,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    _isLoadingAddress
                                        ? 'Getting address...'
                                        : _selectedAddress.isNotEmpty
                                        ? _selectedAddress
                                        : '${_fmtCoord(_selectedLocation!.latitude)}, ${_fmtCoord(_selectedLocation!.longitude)}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF1E1E2E),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () => setState(() {
                                    _selectedLocation = null;
                                    _selectedAddress = '';
                                  }),
                                  child: const Icon(
                                    Icons.close_rounded,
                                    size: 14,
                                    color: Color(0xFF94A3B8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // ── Alert name ──
                  _sectionLabel('Alert Name'),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _nameController,
                    style: const TextStyle(
                      color: Color(0xFF1E1E2E),
                      fontSize: 15,
                    ),
                    decoration: const InputDecoration(
                      hintText: 'e.g., Home, Office, Bus Stop...',
                      prefixIcon: Icon(
                        Icons.label_outline,
                        color: Color(0xFF4F46E5),
                        size: 20,
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ── Radius ──
                  _sectionLabel('Alert Radius: ${_radius.round()} m'),
                  const SizedBox(height: 6),
                  _buildRadiusSlider(),

                  const SizedBox(height: 28),

                  // ── Save button ──
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton(
                      onPressed: _saveAlert,
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_location_alt_rounded, size: 20),
                          SizedBox(width: 8),
                          Text('Save Alert Location'),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ────────────────── Full-screen map screen ────────────────────────────

  Widget _buildFullMapScreen() {
    final initial =
        _selectedLocation ?? _sourceLocation ?? const LatLng(20.5937, 78.9629);

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Full screen map
          GoogleMap(
            initialCameraPosition: CameraPosition(target: initial, zoom: 14),
            onMapCreated: (c) => _mapController = c,
            onTap: _onMapTap,
            markers: _buildMarkers(),
            polylines: _buildPolyline(),
            circles: _selectedLocation != null
                ? {
                    Circle(
                      circleId: const CircleId('radius'),
                      center: _selectedLocation!,
                      radius: _radius,
                      fillColor: const Color(0xFF4F46E5).withOpacity(0.12),
                      strokeColor: const Color(0xFF4F46E5),
                      strokeWidth: 2,
                    ),
                  }
                : {},
            myLocationEnabled: true,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: true,
            mapToolbarEnabled: false,
          ),

          // Top bar
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(
                children: [
                  // Close full-screen
                  GestureDetector(
                    onTap: () => setState(() => _fullMapMode = false),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.15),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.arrow_back_ios_rounded,
                        size: 18,
                        color: Color(0xFF1E1E2E),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.1),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.touch_app_rounded,
                            color: Color(0xFF4F46E5),
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _selectedLocation == null
                                ? 'Tap anywhere to set alert point'
                                : 'Tap again to change location',
                            style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // My location button
          Positioned(
            right: 12,
            bottom: 200,
            child: GestureDetector(
              onTap: () {
                if (_sourceLocation != null) {
                  _mapController?.animateCamera(
                    CameraUpdate.newLatLngZoom(_sourceLocation!, 15),
                  );
                }
              },
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.12),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.my_location_rounded,
                  color: Color(0xFF4F46E5),
                  size: 22,
                ),
              ),
            ),
          ),

          // Bottom confirm card
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: _selectedLocation == null
                  ? _buildMapHintCard()
                  : _buildMapConfirmCard(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapHintCard() {
    return Container(
      key: const ValueKey('hint'),
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 16),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF4F46E5).withOpacity(0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.touch_app_rounded,
              color: Color(0xFF4F46E5),
              size: 30,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Tap on the Map',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: Color(0xFF1E1E2E),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Tap anywhere on the map above\nto set your alert destination point',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: Color(0xFF94A3B8),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () => setState(() => _fullMapMode = false),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF64748B),
                side: const BorderSide(color: Color(0xFFE2E8F0)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
              child: const Text('Go Back'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapConfirmCard() {
    return Container(
      key: const ValueKey('confirm'),
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 16),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF4F46E5).withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.location_on_rounded,
                  color: Color(0xFF4F46E5),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Alert Point Selected',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1E1E2E),
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _isLoadingAddress
                          ? 'Getting address...'
                          : _selectedAddress.isNotEmpty
                          ? _selectedAddress
                          : '${_fmtCoord(_selectedLocation!.latitude)}, ${_fmtCoord(_selectedLocation!.longitude)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.pin_drop_outlined,
                  size: 13,
                  color: Color(0xFF64748B),
                ),
                const SizedBox(width: 6),
                Text(
                  '${_fmtCoord(_selectedLocation!.latitude)},  ${_fmtCoord(_selectedLocation!.longitude)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                    fontFamily: 'monospace',
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => _copyToClipboard(
                    '${_fmtCoord(_selectedLocation!.latitude)}, ${_fmtCoord(_selectedLocation!.longitude)}',
                  ),
                  child: const Icon(
                    Icons.copy_rounded,
                    size: 14,
                    color: Color(0xFF94A3B8),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(() {
                    _selectedLocation = null;
                    _selectedAddress = '';
                  }),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF64748B),
                    side: const BorderSide(color: Color(0xFFE2E8F0)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  child: const Text('Clear'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  onPressed: () => setState(() => _fullMapMode = false),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF4F46E5),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  child: const Text(
                    'Confirm & Continue',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─────────────────── Widgets ─────────────────────────────────────────

  Widget _buildSearchBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: TextField(
        controller: _searchController,
        onChanged: _onSearchChanged,
        style: const TextStyle(color: Color(0xFF1E1E2E), fontSize: 15),
        decoration: InputDecoration(
          hintText: 'Search a place (min 3 chars)...',
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: Color(0xFF4F46E5),
          ),
          suffixIcon: _searchController.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(
                    Icons.close_rounded,
                    color: Color(0xFF94A3B8),
                    size: 20,
                  ),
                  onPressed: () {
                    _searchController.clear();
                    setState(() {
                      _searchResults = [];
                      _isSearching = false;
                    });
                  },
                )
              : null,
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  Widget _buildSearchResults() {
    return Container(
      margin: const EdgeInsets.only(top: 4),
      constraints: const BoxConstraints(maxHeight: 220),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: _isSearching
          ? const Padding(
              padding: EdgeInsets.all(20),
              child: Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Color(0xFF4F46E5),
                  ),
                ),
              ),
            )
          : ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemCount: _searchResults.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, indent: 52, endIndent: 12),
              itemBuilder: (ctx, i) {
                final r = _searchResults[i];
                return ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 2,
                  ),
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF4F46E5).withOpacity(0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.location_on_outlined,
                      color: Color(0xFF4F46E5),
                      size: 18,
                    ),
                  ),
                  title: Text(
                    r.shortName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 14,
                      color: Color(0xFF1E1E2E),
                    ),
                  ),
                  subtitle: Text(
                    r.area,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF94A3B8),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => _selectPlace(r),
                );
              },
            ),
    );
  }

  Widget _buildRouteCard(double? dist) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          _routeRow(
            icon: Icons.my_location_rounded,
            iconColor: Colors.white,
            iconBg: const Color(0xFF22C55E),
            label: 'SOURCE — Your Location',
            location: _sourceLocation,
            address: _sourceAddress.isNotEmpty
                ? _sourceAddress
                : 'Getting address...',
          ),
          Padding(
            padding: const EdgeInsets.only(left: 28),
            child: Row(
              children: [
                Container(
                  width: 2,
                  height: 32,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF22C55E), Color(0xFF4F46E5)],
                    ),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 12),
                if (dist != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF4F46E5).withOpacity(0.07),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: const Color(0xFF4F46E5).withOpacity(0.2),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.straighten_rounded,
                          size: 13,
                          color: Color(0xFF4F46E5),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _fmtDist(dist),
                          style: const TextStyle(
                            color: Color(0xFF4F46E5),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else
                  Text(
                    _selectedLocation == null
                        ? 'Tap map or search for destination'
                        : 'Calculating...',
                    style: const TextStyle(
                      color: Color(0xFFCBD5E1),
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          _routeRow(
            icon: Icons.location_on_rounded,
            iconColor: Colors.white,
            iconBg: const Color(0xFF4F46E5),
            label: 'DESTINATION — Alert Point',
            location: _selectedLocation,
            address: _selectedLocation == null
                ? 'Not set — search above or tap map'
                : _isLoadingAddress
                ? 'Getting address...'
                : _selectedAddress.isNotEmpty
                ? _selectedAddress
                : '${_fmtCoord(_selectedLocation!.latitude)}, ${_fmtCoord(_selectedLocation!.longitude)}',
            isEmpty: _selectedLocation == null,
          ),
        ],
      ),
    );
  }

  Widget _routeRow({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String label,
    required LatLng? location,
    required String address,
    bool isEmpty = false,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF94A3B8),
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  address,
                  style: TextStyle(
                    fontSize: 13,
                    color: isEmpty
                        ? const Color(0xFFCBD5E1)
                        : const Color(0xFF1E1E2E),
                    fontStyle: isEmpty ? FontStyle.italic : FontStyle.normal,
                    height: 1.3,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (location != null) ...[
                  const SizedBox(height: 5),
                  GestureDetector(
                    onTap: () => _copyToClipboard(
                      '${_fmtCoord(location.latitude)}, ${_fmtCoord(location.longitude)}',
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.pin_drop_outlined,
                            size: 12,
                            color: Color(0xFF64748B),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${_fmtCoord(location.latitude)}, ${_fmtCoord(location.longitude)}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF64748B),
                              fontFamily: 'monospace',
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.copy_rounded,
                            size: 11,
                            color: Color(0xFF94A3B8),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRadiusSlider() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          SliderTheme(
            data: SliderThemeData(
              activeTrackColor: const Color(0xFF4F46E5),
              inactiveTrackColor: const Color(0xFF4F46E5).withOpacity(0.12),
              thumbColor: const Color(0xFF4F46E5),
              overlayColor: const Color(0xFF4F46E5).withOpacity(0.1),
              valueIndicatorColor: const Color(0xFF4F46E5),
              valueIndicatorTextStyle: const TextStyle(color: Colors.white),
            ),
            child: Slider(
              value: _radius,
              min: 100,
              max: 5000,
              divisions: 49,
              label: '${_radius.round()}m',
              onChanged: (v) => setState(() => _radius = v),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '100 m',
                  style: TextStyle(
                    color: const Color(0xFF1E1E2E).withOpacity(0.3),
                    fontSize: 11,
                  ),
                ),
                Text(
                  '5 km',
                  style: TextStyle(
                    color: const Color(0xFF1E1E2E).withOpacity(0.3),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Set<Marker> _buildMarkers() {
    final markers = <Marker>{};
    if (_sourceLocation != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('source'),
          position: _sourceLocation!,
          infoWindow: const InfoWindow(title: '📍 You are here'),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueGreen,
          ),
        ),
      );
    }
    if (_selectedLocation != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('destination'),
          position: _selectedLocation!,
          infoWindow: InfoWindow(
            title: _nameController.text.isEmpty
                ? '🎯 Alert Point'
                : _nameController.text,
          ),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueViolet,
          ),
        ),
      );
    }
    return markers;
  }

  Set<Polyline> _buildPolyline() {
    if (_sourceLocation == null || _selectedLocation == null) return {};
    return {
      Polyline(
        polylineId: const PolylineId('route'),
        points: [_sourceLocation!, _selectedLocation!],
        color: const Color(0xFF4F46E5),
        width: 3,
        patterns: [PatternItem.dash(16), PatternItem.gap(8)],
      ),
    };
  }

  Widget _sectionLabel(String text) => Text(
    text,
    style: const TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: Color(0xFF64748B),
    ),
  );
}
