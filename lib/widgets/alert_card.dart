import 'dart:math';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../models/alert_location.dart';

class AlertCard extends StatelessWidget {
  final AlertLocation alert;
  final Position? currentPosition;
  final VoidCallback onDelete;
  final VoidCallback onToggleActive;
  final VoidCallback onReset;
  final VoidCallback onToggleAutoStop;

  const AlertCard({
    super.key,
    required this.alert,
    this.currentPosition,
    required this.onDelete,
    required this.onToggleActive,
    required this.onReset,
    required this.onToggleAutoStop,
  });

  double? _getDistance() {
    if (currentPosition == null) return null;
    const earthRadius = 6371000.0;
    final dLat = _toRadians(alert.latitude - currentPosition!.latitude);
    final dLon = _toRadians(alert.longitude - currentPosition!.longitude);
    final a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRadians(currentPosition!.latitude)) *
            cos(_toRadians(alert.latitude)) *
            sin(dLon / 2) *
            sin(dLon / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return earthRadius * c;
  }

  double _toRadians(double degrees) => degrees * pi / 180;

  String _formatDistance(double meters) {
    if (meters >= 1000) {
      return '${(meters / 1000).toStringAsFixed(1)} km';
    }
    return '${meters.round()} m';
  }

  @override
  Widget build(BuildContext context) {
    final distance = _getDistance();

    return Dismissible(
      key: Key(alert.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.transparent, Colors.red.shade500],
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(Icons.delete_forever, color: Colors.white, size: 26),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: alert.hasTriggered
                ? const Color(0xFF22C55E).withOpacity(0.3)
                : const Color(0xFFE2E8F0),
          ),
          boxShadow: [
            BoxShadow(
              color: alert.hasTriggered
                  ? const Color(0xFF22C55E).withOpacity(0.06)
                  : Colors.black.withOpacity(0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            Row(
              children: [
                // Icon
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: alert.hasTriggered
                        ? const Color(0xFF22C55E).withOpacity(0.08)
                        : const Color(0xFF4F46E5).withOpacity(0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    alert.hasTriggered
                        ? Icons.check_circle_rounded
                        : alert.isActive
                        ? Icons.location_on_rounded
                        : Icons.location_off_rounded,
                    color: alert.hasTriggered
                        ? const Color(0xFF22C55E)
                        : alert.isActive
                        ? const Color(0xFF4F46E5)
                        : const Color(0xFF94A3B8),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),

                // Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        alert.name,
                        style: TextStyle(
                          color: alert.isActive
                              ? const Color(0xFF1E1E2E)
                              : const Color(0xFF94A3B8),
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.radar_rounded,
                            size: 12,
                            color: const Color(0xFF94A3B8).withOpacity(0.7),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _formatDistance(alert.radiusInMeters),
                            style: const TextStyle(
                              color: Color(0xFF94A3B8),
                              fontSize: 12,
                            ),
                          ),
                          if (distance != null) ...[
                            const SizedBox(width: 10),
                            Icon(
                              Icons.straighten_rounded,
                              size: 12,
                              color: const Color(0xFF94A3B8).withOpacity(0.7),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _formatDistance(distance),
                              style: TextStyle(
                                color: distance <= alert.radiusInMeters
                                    ? const Color(0xFF22C55E)
                                    : const Color(0xFF94A3B8),
                                fontSize: 12,
                                fontWeight: distance <= alert.radiusInMeters
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),

                // Toggle
                Column(
                  children: [
                    GestureDetector(
                      onTap: onToggleActive,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 44,
                        height: 24,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: alert.isActive
                              ? const Color(0xFF4F46E5)
                              : const Color(0xFFE2E8F0),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: AnimatedAlign(
                          duration: const Duration(milliseconds: 200),
                          alignment: alert.isActive
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            width: 20,
                            height: 20,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (alert.hasTriggered) ...[
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: onReset,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF4F46E5).withOpacity(0.08),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'Reset',
                            style: TextStyle(
                              color: Color(0xFF4F46E5),
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),

            // Auto-stop toggle row
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: GestureDetector(
                onTap: onToggleAutoStop,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: alert.autoStopOnExit
                        ? const Color(0xFF22C55E).withOpacity(0.06)
                        : const Color(0xFFEF4444).withOpacity(0.06),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: alert.autoStopOnExit
                          ? const Color(0xFF22C55E).withOpacity(0.2)
                          : const Color(0xFFEF4444).withOpacity(0.2),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        alert.autoStopOnExit
                            ? Icons.volume_off_rounded
                            : Icons.volume_up_rounded,
                        size: 15,
                        color: alert.autoStopOnExit
                            ? const Color(0xFF22C55E)
                            : const Color(0xFFEF4444),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          alert.autoStopOnExit
                              ? 'Auto-stop sound on exit: ON'
                              : 'Auto-stop sound on exit: OFF',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: alert.autoStopOnExit
                                ? const Color(0xFF22C55E)
                                : const Color(0xFFEF4444),
                          ),
                        ),
                      ),
                      // Mini toggle
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 36,
                        height: 20,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: alert.autoStopOnExit
                              ? const Color(0xFF22C55E)
                              : const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: AnimatedAlign(
                          duration: const Duration(milliseconds: 200),
                          alignment: alert.autoStopOnExit
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            width: 16,
                            height: 16,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Triggered badge
            if (alert.hasTriggered)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF22C55E).withOpacity(0.06),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.check_rounded,
                        size: 14,
                        color: Color(0xFF22C55E),
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Alert Triggered',
                        style: TextStyle(
                          color: Color(0xFF22C55E),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
