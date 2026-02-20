import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../models/alert_location.dart';

class MapScreen extends StatefulWidget {
  final List<AlertLocation> alerts;
  final Position currentPosition;

  const MapScreen({
    super.key,
    required this.alerts,
    required this.currentPosition,
  });

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  GoogleMapController? _mapController;

  Set<Marker> _buildMarkers() {
    final markers = <Marker>{};

    markers.add(
      Marker(
        markerId: const MarkerId('current'),
        position: LatLng(
          widget.currentPosition.latitude,
          widget.currentPosition.longitude,
        ),
        infoWindow: const InfoWindow(title: 'You are here'),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
      ),
    );

    for (final alert in widget.alerts) {
      markers.add(
        Marker(
          markerId: MarkerId(alert.id),
          position: LatLng(alert.latitude, alert.longitude),
          infoWindow: InfoWindow(
            title: alert.name,
            snippet:
                'Radius: ${alert.radiusInMeters.round()}m | ${alert.isActive ? "Active" : "Inactive"}',
          ),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            alert.hasTriggered
                ? BitmapDescriptor.hueGreen
                : alert.isActive
                ? BitmapDescriptor.hueViolet
                : BitmapDescriptor.hueRed,
          ),
        ),
      );
    }

    return markers;
  }

  Set<Circle> _buildCircles() {
    return widget.alerts.map((alert) {
      return Circle(
        circleId: CircleId(alert.id),
        center: LatLng(alert.latitude, alert.longitude),
        radius: alert.radiusInMeters,
        fillColor: alert.isActive
            ? const Color(0xFF4F46E5).withOpacity(0.08)
            : Colors.red.withOpacity(0.05),
        strokeColor: alert.isActive
            ? const Color(0xFF4F46E5)
            : Colors.red.shade300,
        strokeWidth: 2,
      );
    }).toSet();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Alert Map'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Stack(
        children: [
          GoogleMap(
            initialCameraPosition: CameraPosition(
              target: LatLng(
                widget.currentPosition.latitude,
                widget.currentPosition.longitude,
              ),
              zoom: 13,
            ),
            onMapCreated: (controller) => _mapController = controller,
            markers: _buildMarkers(),
            circles: _buildCircles(),
            myLocationEnabled: true,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
          ),

          // Legend
          Positioned(
            bottom: 24,
            left: 16,
            right: 16,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.06),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Map Legend',
                    style: TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _legendItem('🔵', 'You'),
                      _legendItem('🟣', 'Active'),
                      _legendItem('🔴', 'Inactive'),
                      _legendItem('🟢', 'Triggered'),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Center button
          Positioned(
            bottom: 100,
            right: 16,
            child: FloatingActionButton.small(
              heroTag: 'center_map',
              onPressed: () {
                _mapController?.animateCamera(
                  CameraUpdate.newLatLng(
                    LatLng(
                      widget.currentPosition.latitude,
                      widget.currentPosition.longitude,
                    ),
                  ),
                );
              },
              backgroundColor: const Color(0xFF4F46E5),
              child: const Icon(Icons.my_location, size: 20),
            ),
          ),
        ],
      ),
    );
  }

  Widget _legendItem(String emoji, String label) {
    return Column(
      children: [
        Text(emoji, style: const TextStyle(fontSize: 16)),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(color: Color(0xFF64748B), fontSize: 11),
        ),
      ],
    );
  }
}
