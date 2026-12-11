import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:snakecare_driver/data/driver_repository.dart';
import 'package:snakecare_driver/domain/models.dart';
import 'package:url_launcher/url_launcher.dart';

class ActiveTripScreen extends StatefulWidget {
  const ActiveTripScreen({
    required this.trip,
    required this.repository,
    required this.onTripUpdated,
    super.key,
  });

  final Trip trip;
  final DriverRepository repository;
  final ValueChanged<Trip> onTripUpdated;

  @override
  State<ActiveTripScreen> createState() => _ActiveTripScreenState();
}

class _ActiveTripScreenState extends State<ActiveTripScreen> {
  late Trip _trip;
  bool _busy = false;
  bool _refreshing = false;
  bool _activeOnServer = true;
  String? _message;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _trip = widget.trip;
    _refreshTimer = Timer.periodic(const Duration(seconds: 5), (_) => _refreshTrip());
  }

  @override
  void didUpdateWidget(covariant ActiveTripScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trip.id != widget.trip.id || oldWidget.trip.status != widget.trip.status) {
      _trip = widget.trip;
      _activeOnServer = true;
    }
  }

  Future<void> _refreshTrip() async {
    if (_refreshing || !mounted) return;
    _refreshing = true;
    try {
      final latest = await widget.repository.getActiveTrip();
      if (!mounted) return;
      if (latest == null || latest.id != _trip.id) {
        setState(() {
          _activeOnServer = false;
          _message = 'The server no longer reports this as your active trip. No further status update will be sent.';
        });
        return;
      }
      if (latest.status != _trip.status ||
          latest.latitude != _trip.latitude ||
          latest.longitude != _trip.longitude ||
          latest.eta?.estimatedMinutes != _trip.eta?.estimatedMinutes) {
        setState(() {
          _trip = latest;
          _activeOnServer = true;
        });
        widget.onTripUpdated(latest);
      }
    } catch (_) {
      // Keep the last confirmed server state visible; the next poll retries.
    } finally {
      _refreshing = false;
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  TripStatus? get _nextStatus => switch (_trip.status) {
        TripStatus.assigned => TripStatus.enRoute,
        TripStatus.enRoute => TripStatus.arrived,
        TripStatus.arrived => TripStatus.onboard,
        TripStatus.onboard => TripStatus.completed,
        _ => null,
      };

  String get _nextLabel => switch (_nextStatus) {
        TripStatus.enRoute => 'Start en route',
        TripStatus.arrived => 'Mark arrived',
        TripStatus.onboard => 'Patient onboard',
        TripStatus.completed => 'Complete trip',
        _ => 'No further action',
      };

  Future<void> _advance() async {
    final next = _nextStatus;
    if (next == null || _busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final updated = await widget.repository.updateTripStatus(_trip.id, next);
      if (!mounted) return;
      setState(() {
        _trip = updated;
        _activeOnServer = true;
      });
      widget.onTripUpdated(updated);
    } catch (_) {
      setState(() => _message = 'The server did not update the trip status. Refresh and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelInfo() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Need to cancel this trip?'),
        content: const Text(
          'The current API contract does not allow a driver to cancel a trip. '
          'Contact your hospital dispatcher so an authorized user can update the trip. '
          'This action will not change the trip status.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Go back')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Understood')),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      setState(() => _message = 'Trip status unchanged. Contact your dispatcher for cancellation.');
    }
  }

  Future<void> _navigate() async {
    final lat = _trip.pickupLatitude;
    final lon = _trip.pickupLongitude;
    final uri = Uri.parse('geo:$lat,$lon?q=$lat,$lon(Pickup)');
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) setState(() => _message = 'No maps app could open this pickup location.');
    } catch (_) {
      if (mounted) setState(() => _message = 'Could not open the system maps app.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pickup = LatLng(_trip.pickupLatitude, _trip.pickupLongitude);
    final driverPosition = _trip.latitude != null && _trip.longitude != null
        ? LatLng(_trip.latitude!, _trip.longitude!)
        : null;
    return Scaffold(
      appBar: AppBar(title: const Text('Active trip')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Server trip status', style: TextStyle(fontSize: 14, color: Colors.black54)),
                const SizedBox(height: 4),
                const Text('Hospital fleet workflow only — not connected to 108/112 dispatch.', style: TextStyle(fontSize: 12, color: Colors.black54)),
                const SizedBox(height: 4),
                Text(_statusLabel(_trip.status), style: const TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
                if (_trip.hospitalName != null) Text('Hospital: ${_trip.hospitalName}', style: const TextStyle(fontSize: 17)),
                if (_trip.eta != null) ...[
                  const SizedBox(height: 8),
                  Text('Rough ETA: ${_trip.eta!.estimatedMinutes} min', style: const TextStyle(fontSize: 18)),
                  Text(_trip.eta!.disclaimer, style: const TextStyle(fontSize: 12, color: Colors.black54)),
                ],
              ]),
            ),
          ),
          const SizedBox(height: 12),
          _buildTripProgress(status: _trip.status),
          const SizedBox(height: 12),
          SizedBox(
            height: 300,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: FlutterMap(
                options: MapOptions(initialCenter: pickup, initialZoom: 15),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'org.snakecare.driver',
                  ),
                  MarkerLayer(markers: [
                    if (driverPosition != null)
                      Marker(
                        point: driverPosition,
                        width: 44,
                        height: 44,
                        child: const Icon(Icons.local_shipping, color: Colors.blue, size: 36),
                      ),
                    Marker(
                      point: pickup,
                      width: 52,
                      height: 52,
                      child: const Icon(Icons.location_pin, color: Colors.red, size: 48),
                    ),
                  ]),
                  RichAttributionWidget(
                    attributions: [TextSourceAttribution('© OpenStreetMap contributors')],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(driverPosition == null
              ? 'Map data © OpenStreetMap contributors. Pickup marker is based on the server trip record; current driver GPS is unavailable.'
              : 'Map data © OpenStreetMap contributors. Blue marker is the latest reported driver GPS; red marker is pickup.', style: TextStyle(fontSize: 12, color: Colors.black54)),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _trip.status == TripStatus.onboard ? null : _navigate,
            icon: const Icon(Icons.navigation),
            label: Text(
              _trip.status == TripStatus.onboard
                  ? 'Hospital destination coordinates unavailable'
                  : 'Navigate to pickup',
              style: const TextStyle(fontSize: 15),
            ),
          ),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: _busy || !_activeOnServer || _nextStatus == null ? null : _advance,
            child: _busy
                ? const CircularProgressIndicator()
                : Text(_nextLabel, style: const TextStyle(fontSize: 18)),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _cancelInfo,
            icon: const Icon(Icons.cancel_outlined),
            label: const Text('Cancel / contact dispatcher', style: TextStyle(fontSize: 16)),
          ),
          if (_message != null) ...[
            const SizedBox(height: 10),
            Text(_message!, style: const TextStyle(color: Colors.red, fontSize: 15)),
          ],
        ],
      ),
    );
  }

  Widget _buildTripProgress({required TripStatus status}) {
    const steps = <TripStatus>[
      TripStatus.enRoute,
      TripStatus.arrived,
      TripStatus.onboard,
      TripStatus.completed,
    ];
    final current = steps.indexOf(status);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Trip progress', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Stepper(
            physics: const NeverScrollableScrollPhysics(),
            currentStep: current < 0 ? 0 : current,
            controlsBuilder: (_, __) => const SizedBox.shrink(),
            steps: const [
              Step(title: Text('En route'), content: SizedBox.shrink()),
              Step(title: Text('Arrived'), content: SizedBox.shrink()),
              Step(title: Text('Patient onboard'), content: SizedBox.shrink()),
              Step(title: Text('Completed'), content: SizedBox.shrink()),
            ],
          ),
          if (status == TripStatus.cancelled || status == TripStatus.noDriver)
            Text('Trip is ${status == TripStatus.cancelled ? 'cancelled' : 'awaiting dispatcher assignment'}.',
                style: const TextStyle(color: Colors.deepOrange)),
        ]),
      ),
    );
  }

  String _statusLabel(TripStatus status) => switch (status) {
        TripStatus.requested => 'Requested',
        TripStatus.offered => 'Offer pending',
        TripStatus.assigned => 'Assigned',
        TripStatus.enRoute => 'En route',
        TripStatus.arrived => 'Arrived at pickup',
        TripStatus.onboard => 'Patient onboard',
        TripStatus.completed => 'Completed',
        TripStatus.cancelled => 'Cancelled',
        TripStatus.noDriver => 'No driver matched',
      };
}
