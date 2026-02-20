import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../models/alert_location.dart';
import '../services/location_service.dart';
import '../services/notification_service.dart';
import '../services/sound_service.dart';
import '../services/storage_service.dart';
import '../widgets/alert_card.dart';
import '../widgets/status_indicator.dart';
import 'add_alert_screen.dart';
import 'map_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  final LocationService _locationService = LocationService.instance;
  List<AlertLocation> _alerts = [];
  Position? _currentPosition;
  bool _isTracking = false;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.08).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _loadAlerts();
    _setupLocationCallbacks();
    _initLocation();
  }

  Future<void> _loadAlerts() async {
    final alerts = await StorageService.instance.loadAlerts();
    setState(() => _alerts = alerts);
  }

  Future<void> _saveAlerts() async {
    await StorageService.instance.saveAlerts(_alerts);
  }

  void _setupLocationCallbacks() {
    _locationService.onPositionUpdated = (position) {
      if (mounted) setState(() => _currentPosition = position);
    };
    _locationService.onTrackingStateChanged = () {
      if (mounted) setState(() => _isTracking = _locationService.isTracking);
    };
    _locationService.onAlertTriggered = (alert) {
      if (mounted) {
        setState(() {});
        _saveAlerts();
        _showAlertTriggeredDialog(alert);
      }
    };
    // Called when user exits a radius and sound is auto-stopped
    _locationService.onAlertExited = (alert) {
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.volume_off_rounded,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Left "${alert.name}" — sound stopped automatically',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF4F46E5),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    };
  }

  Future<void> _initLocation() async {
    final position = await _locationService.getCurrentPosition();
    if (mounted && position != null) {
      setState(() => _currentPosition = position);
    }
  }

  void _toggleTracking() async {
    if (_isTracking) {
      _locationService.stopTracking();
      await NotificationService.instance.cancelTrackingNotification();
    } else {
      if (_alerts.where((a) => a.isActive).isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Add at least one active alert first!'),
            backgroundColor: Colors.orange.shade600,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
        return;
      }
      await _locationService.startTracking(_alerts);
      await NotificationService.instance.showTrackingNotification();
    }
  }

  void _showAlertTriggeredDialog(AlertLocation alert) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFEAB308).withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.notifications_active,
                color: Color(0xFFEAB308),
                size: 26,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Proximity Alert!',
                style: TextStyle(
                  color: Color(0xFF1E1E2E),
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFF4F46E5).withOpacity(0.06),
                    const Color(0xFFEC4899).withOpacity(0.06),
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.location_on,
                    size: 44,
                    color: Color(0xFF4F46E5),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    alert.name,
                    style: const TextStyle(
                      color: Color(0xFF1E1E2E),
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'You are near this location!',
                    style: TextStyle(
                      color: const Color(0xFF1E1E2E).withOpacity(0.5),
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // Auto-stop info chip
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: alert.autoStopOnExit
                    ? const Color(0xFF22C55E).withOpacity(0.08)
                    : const Color(0xFFEF4444).withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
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
                  const SizedBox(width: 6),
                  Text(
                    alert.autoStopOnExit
                        ? 'Sound stops when you leave the zone'
                        : 'Sound plays until manually stopped',
                    style: TextStyle(
                      fontSize: 12,
                      color: alert.autoStopOnExit
                          ? const Color(0xFF22C55E)
                          : const Color(0xFFEF4444),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          // Stop sound button
          TextButton.icon(
            onPressed: () {
              SoundService.instance.stopSound();
              Navigator.pop(context);
            },
            icon: const Icon(Icons.volume_off_rounded, size: 16),
            label: const Text('STOP SOUND'),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFEF4444),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'DISMISS',
              style: TextStyle(
                color: Color(0xFF4F46E5),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _addNewAlert() async {
    final result = await Navigator.push<AlertLocation>(
      context,
      MaterialPageRoute(
        builder: (context) => AddAlertScreen(currentPosition: _currentPosition),
      ),
    );

    if (result != null) {
      setState(() => _alerts.add(result));
      _saveAlerts();
      if (_isTracking) {
        _locationService.stopTracking();
        await _locationService.startTracking(_alerts);
      }
    }
  }

  void _deleteAlert(int index) {
    setState(() => _alerts.removeAt(index));
    _saveAlerts();
  }

  void _toggleAlertActive(int index) {
    setState(() => _alerts[index].isActive = !_alerts[index].isActive);
    _saveAlerts();
  }

  void _resetAlert(int index) {
    setState(() => _alerts[index].hasTriggered = false);
    _saveAlerts();
  }

  void _toggleAlertAutoStop(int index) {
    setState(
      () => _alerts[index].autoStopOnExit = !_alerts[index].autoStopOnExit,
    );
    _saveAlerts();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.radar_rounded, size: 26, color: Color(0xFF4F46E5)),
            SizedBox(width: 8),
            Text('Tracker Alert'),
          ],
        ),
        actions: [
          if (_currentPosition != null)
            IconButton(
              icon: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF4F46E5).withOpacity(0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.map_rounded,
                  color: Color(0xFF4F46E5),
                  size: 20,
                ),
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => MapScreen(
                      alerts: _alerts,
                      currentPosition: _currentPosition!,
                    ),
                  ),
                );
              },
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // Status section
          _buildStatusSection(),

          const SizedBox(height: 12),

          // Current position
          if (_currentPosition != null) _buildPositionCard(),

          const SizedBox(height: 12),

          // Alerts header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Icon(
                  Icons.notifications_active_outlined,
                  color: const Color(0xFF4F46E5).withOpacity(0.7),
                  size: 18,
                ),
                const SizedBox(width: 8),
                const Text(
                  'Alert Locations',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF64748B),
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF4F46E5).withOpacity(0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${_alerts.length} saved',
                    style: const TextStyle(
                      color: Color(0xFF4F46E5),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),

          // Alerts list
          Expanded(
            child: _alerts.isEmpty
                ? _buildEmptyState()
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _alerts.length,
                    itemBuilder: (context, index) {
                      return AlertCard(
                        alert: _alerts[index],
                        currentPosition: _currentPosition,
                        onDelete: () => _deleteAlert(index),
                        onToggleActive: () => _toggleAlertActive(index),
                        onReset: () => _resetAlert(index),
                        onToggleAutoStop: () => _toggleAlertAutoStop(index),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: ScaleTransition(
        scale: _isTracking
            ? _pulseAnimation
            : const AlwaysStoppedAnimation(1.0),
        child: FloatingActionButton.extended(
          onPressed: _addNewAlert,
          backgroundColor: const Color(0xFF4F46E5),
          icon: const Icon(Icons.add_location_alt_rounded),
          label: const Text('Add Alert'),
          elevation: 6,
        ),
      ),
    );
  }

  Widget _buildStatusSection() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: _isTracking
                ? const Color(0xFF22C55E).withOpacity(0.3)
                : const Color(0xFFE2E8F0),
          ),
          boxShadow: [
            BoxShadow(
              color: _isTracking
                  ? const Color(0xFF22C55E).withOpacity(0.08)
                  : Colors.black.withOpacity(0.03),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            StatusIndicator(isActive: _isTracking),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _isTracking ? 'Tracking Active' : 'Tracking Inactive',
                    style: TextStyle(
                      color: _isTracking
                          ? const Color(0xFF22C55E)
                          : const Color(0xFF64748B),
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _isTracking
                        ? 'Monitoring ${_alerts.where((a) => a.isActive).length} locations'
                        : 'Tap to start monitoring',
                    style: TextStyle(
                      color: const Color(0xFF1E1E2E).withOpacity(0.4),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            GestureDetector(
              onTap: _toggleTracking,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: _isTracking
                        ? [const Color(0xFFEF4444), const Color(0xFFDC2626)]
                        : [const Color(0xFF4F46E5), const Color(0xFF4338CA)],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color:
                          (_isTracking
                                  ? const Color(0xFFEF4444)
                                  : const Color(0xFF4F46E5))
                              .withOpacity(0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Text(
                  _isTracking ? 'STOP' : 'START',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    letterSpacing: 1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPositionCard() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Row(
          children: [
            const Icon(Icons.my_location, color: Color(0xFF4F46E5), size: 16),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${_currentPosition!.latitude.toStringAsFixed(5)}, ${_currentPosition!.longitude.toStringAsFixed(5)}',
                style: TextStyle(
                  color: const Color(0xFF1E1E2E).withOpacity(0.5),
                  fontSize: 12,
                  fontFamily: 'monospace',
                ),
              ),
            ),
            GestureDetector(
              onTap: _initLocation,
              child: const Icon(
                Icons.refresh_rounded,
                color: Color(0xFF4F46E5),
                size: 18,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: const Color(0xFF4F46E5).withOpacity(0.06),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.add_location_alt_outlined,
              size: 56,
              color: Color(0xFF4F46E5),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'No Alerts Set',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1E1E2E),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Tap the button below to add\na location to monitor',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: const Color(0xFF1E1E2E).withOpacity(0.4),
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
