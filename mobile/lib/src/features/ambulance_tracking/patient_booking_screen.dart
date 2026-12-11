import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:snakecare_mobile/src/core/network/api_client.dart';
import 'package:snakecare_mobile/src/features/ambulance_tracking/trip_models.dart';
import 'package:snakecare_mobile/src/features/ambulance_tracking/data/tracking_repository.dart';

class PatientBookingScreen extends ConsumerStatefulWidget {
  const PatientBookingScreen({required this.accessToken, super.key});

  final String accessToken;

  @override
  ConsumerState<PatientBookingScreen> createState() =>
      _PatientBookingScreenState();
}

class _PatientBookingScreenState extends ConsumerState<PatientBookingScreen>
    with WidgetsBindingObserver {
  Timer? _pollTimer;
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _hospitals = <Map<String, dynamic>>[];
  List<TripView> _trips = <TripView>[];
  String? _hospitalId;
  String? _error;
  bool _loading = false;
  bool _submitting = false;

  TrackingRepository get _repository => TrackingRepository(
        dio: ref.read(dioProvider),
        accessToken: widget.accessToken,
      );

  TripView? get _activeTrip {
    for (final trip in _trips) {
      if (!trip.isTerminal) return trip;
    }
    return null;
  }

  TripView? get _visibleTrip {
    final active = _activeTrip;
    if (active != null) return active;
    for (final trip in _trips) {
      if (trip.status == 'no_driver') return trip;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadHospitals();
    _refresh();
    _startPolling();
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted && !_loading) _refresh(silent: true);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh(silent: true);
      _startPolling();
    } else {
      _pollTimer?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  String _failure(Object error) {
    if (error is DioException) {
      final status = error.response?.statusCode;
      final data = error.response?.data;
      final detail = data is Map ? data['detail'] : null;
      if (status == 409) {
        return detail is String
            ? detail
            : 'An active ambulance request already exists. Refresh to view it.';
      }
      if (status == 404) return 'That hospital is no longer available. Search again.';
      if (detail is String) return detail;
    }
    if (error is StateError) return error.message;
    return 'Could not reach SnakeCare. Check your connection and try again.';
  }

  Future<void> _loadHospitals() async {
    try {
      final hospitals = await _repository.getHospitals(
        search: _searchController.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _hospitals = hospitals;
        if (_hospitalId != null &&
            !_hospitals.any((hospital) => hospital['id'] == _hospitalId)) {
          _hospitalId = null;
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = _failure(error));
    }
  }

  Future<void> _refresh({bool silent = false}) async {
    if (_loading) return;
    _loading = true;
    if (!silent && mounted) setState(() {});
    try {
      final rows = await _repository.getPatientTrips();
      if (!mounted) return;
      final trips = rows.map(TripView.fromJson).toList();
      trips.sort((a, b) {
        final aTime = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bTime = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bTime.compareTo(aTime);
      });
      setState(() {
        _trips = trips;
        _error = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = _failure(error));
    } finally {
      _loading = false;
      if (mounted && !silent) setState(() {});
    }
  }

  Future<Position> _getPickupPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw StateError('Enable location services to share your pickup point.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw StateError('Location permission is required to request transport.');
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 15),
      ),
    );
  }

  Future<void> _requestAmbulance() async {
    if (_submitting ||
        _hospitalId == null ||
        _trips.any((trip) => !trip.isTerminal)) {
      return;
    }
    Map<String, dynamic>? hospital;
    for (final item in _hospitals) {
      if (item['id'] == _hospitalId) {
        hospital = item;
        break;
      }
    }
    final consent = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Share your pickup location?'),
        content: Text(
          'Your current GPS location will be shared with ${hospital?['name'] ?? 'the selected hospital'} and its assigned hospital-fleet driver to coordinate pickup. This is not a 112 dispatch.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Allow and request'),
          ),
        ],
      ),
    );
    if (!mounted || consent != true) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final position = await _getPickupPosition();
      if (!mounted) return;
      await _repository.requestAmbulance(
        hospitalId: _hospitalId!,
        latitude: position.latitude,
        longitude: position.longitude,
      );
      await _refresh();
    } catch (error) {
      if (mounted) setState(() => _error = _failure(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _cancelTrip(TripView trip) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel ambulance request?'),
        content: const Text(
          'This cancels the SnakeCare hospital-fleet request. If you still need emergency help, call 112 directly.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep request'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel request'),
          ),
        ],
      ),
    );
    if (!mounted || confirm != true) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await _repository.cancelTrip(trip.id);
      await _refresh();
    } catch (error) {
      if (mounted) setState(() => _error = _failure(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _call112() async {
    final uri = Uri(scheme: 'tel', path: '112');
    if (!await launchUrl(uri)) {
      if (mounted) {
        setState(() => _error = 'Unable to open the phone app. Dial 112 directly.');
      }
    }
  }

  Widget _hospitalSelector() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              labelText: 'Search registered hospitals',
              suffixIcon: IconButton(
                tooltip: 'Search hospitals',
                onPressed: _loadHospitals,
                icon: const Icon(Icons.search),
              ),
            ),
            onSubmitted: (_) => _loadHospitals(),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            key: ValueKey<String?>(_hospitalId),
            initialValue: _hospitalId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Choose hospital'),
            items: _hospitals
                .map(
                  (hospital) => DropdownMenuItem<String>(
                    value: hospital['id']?.toString(),
                    child: Text(hospital['name']?.toString() ?? 'Hospital'),
                  ),
                )
                .where((item) => item.value != null && item.value!.isNotEmpty)
                .toList(),
            onChanged: _submitting
                ? null
                : (value) => setState(() => _hospitalId = value),
          ),
        ],
      );

  Widget _statusCard(TripView trip) {
    final assignedOrLater = const {
      'assigned',
      'en_route',
      'arrived',
      'onboard',
      'completed',
    }.contains(trip.status);
    final eta = trip.eta;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              tripStatusLabel(trip.status),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text('Hospital: ${trip.hospitalName}'),
            if (trip.driverName != null || trip.offerDriverName != null)
              Text(
                'Driver: ${trip.driverName ?? trip.offerDriverName}'
                '${(trip.vehicleNumber ?? trip.offerVehicleNumber) == null ? '' : ' • ${trip.vehicleNumber ?? trip.offerVehicleNumber}'}',
              ),
            if (!assignedOrLater && trip.status == 'offered')
              const Text('A driver has been offered this request. Assignment is not yet confirmed.'),
            if (trip.status == 'requested')
              const Text('Searching for an available hospital-fleet driver. No ambulance is confirmed.'),
            if (trip.status == 'no_driver')
              const Text('No hospital-fleet driver is available. Call 112 for emergency assistance.'),
            if (trip.status == 'cancelled')
              const Text('This request is cancelled.'),
            if (eta != null && assignedOrLater && trip.status != 'completed') ...[
              const SizedBox(height: 8),
              Text('Rough ETA: ${eta.estimatedMinutes} min (${eta.distanceKm.toStringAsFixed(1)} km)'),
              Text(eta.disclaimer, style: Theme.of(context).textTheme.bodySmall),
            ],
            if (trip.hasDriverLocation && trip.status != 'completed') ...[
              const SizedBox(height: 12),
              Text(trip.locationStale
                  ? 'Last known driver location — may be outdated.'
                  : trip.capturedAt == null
                      ? 'Driver location received; capture time unavailable.'
                      : 'Driver location captured ${trip.capturedAt!.toLocal()}'),
              SizedBox(
                height: 220,
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: LatLng(trip.latitude!, trip.longitude!),
                    initialZoom: 14,
                  ),
                  children: <Widget>[
                    TileLayer(
                      urlTemplate: const String.fromEnvironment(
                        'MAP_TILE_URL',
                        defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      ),
                      userAgentPackageName: 'com.snakecare.mobile',
                    ),
                    MarkerLayer(
                      markers: <Marker>[
                        Marker(
                          point: LatLng(trip.latitude!, trip.longitude!),
                          child: Icon(
                            Icons.emergency,
                            color: trip.locationStale ? Colors.grey : Colors.red,
                            size: 38,
                          ),
                        ),
                        if (trip.pickupLatitude != null && trip.pickupLongitude != null)
                          Marker(
                            point: LatLng(trip.pickupLatitude!, trip.pickupLongitude!),
                            child: const Icon(Icons.person_pin_circle, color: Colors.blue, size: 38),
                          ),
                      ],
                    ),
                    RichAttributionWidget(
                      attributions: [
                        TextSourceAttribution(
                          'OpenStreetMap contributors',
                          onTap: () => launchUrl(
                            Uri.parse('https://www.openstreetmap.org/copyright'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ] else if (assignedOrLater && trip.status != 'completed')
              const Text('Awaiting driver GPS. No live position is available yet.'),
            if (!trip.isTerminal)
              OutlinedButton.icon(
                onPressed: _submitting ? null : () => _cancelTrip(trip),
                icon: const Icon(Icons.cancel_outlined),
                label: const Text('Cancel request'),
              ),
            if (trip.status == 'completed')
              const Text('The trip is marked completed by the backend.'),
            const SizedBox(height: 8),
            Text(
              trip.safetyNotice,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _activeTab(TripView? activeTrip) => RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            const Text(
              'SnakeCare coordinates requests with registered hospital fleets. It is not connected to 108/112 dispatch and does not replace emergency services.',
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_error!),
                ),
              ),
            ],
            if (_loading) const LinearProgressIndicator(),
            if (activeTrip == null) ...[
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text('Choose a hospital', style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 12),
                      _hospitalSelector(),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 58,
                        child: FilledButton.icon(
                          onPressed: _submitting || _hospitalId == null ? null : _requestAmbulance,
                          icon: _submitting
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.local_hospital),
                          label: const Text('Request ambulance'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text('Your pickup GPS is shared only after you consent.'),
                    ],
                  ),
                ),
              ),
            ] else ...[
              const SizedBox(height: 16),
              _statusCard(activeTrip),
              if (activeTrip.status == 'no_driver') ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        const Text('You can submit another request to a registered hospital fleet.'),
                        const SizedBox(height: 8),
                        _hospitalSelector(),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _submitting || _hospitalId == null ? null : _requestAmbulance,
                          child: const Text('Request another ambulance'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
            const SizedBox(height: 16),
            SizedBox(
              height: 54,
              child: FilledButton.icon(
                onPressed: _call112,
                icon: const Icon(Icons.call),
                label: const Text('Call 112'),
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'For immediate danger or urgent medical assistance, call 112 directly. A request shown here is not a confirmed ambulance dispatch.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );

  Widget _historyTab(TripView? activeTrip) {
    final history = _trips.where((trip) => trip.id != activeTrip?.id).toList();
    if (history.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: const [Text('No previous ambulance requests.')],
      );
    }
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: history.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final trip = history[index];
          return Card(
            child: ListTile(
              leading: const Icon(Icons.local_hospital_outlined),
              title: Text(tripStatusLabel(trip.status)),
              subtitle: Text('${trip.hospitalName}\n${trip.createdAt?.toLocal() ?? 'Date unavailable'}'),
              isThreeLine: true,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeTrip = _visibleTrip;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Request hospital ambulance'),
          actions: <Widget>[
            IconButton(tooltip: 'Refresh', onPressed: _refresh, icon: const Icon(Icons.refresh)),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Active request', icon: Icon(Icons.local_shipping_outlined)),
              Tab(text: 'History', icon: Icon(Icons.history)),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _activeTab(activeTrip),
            _historyTab(activeTrip),
          ],
        ),
      ),
    );
  }
}