import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:snakecare_driver/core/api_client.dart';
import 'package:snakecare_driver/data/driver_repository.dart';
import 'package:snakecare_driver/domain/models.dart';
import 'package:snakecare_driver/src/features/dispatch/offer_card.dart';
import 'package:snakecare_driver/features/settings/profile_screen.dart';
import 'package:snakecare_driver/src/features/dispatch/active_trip_screen.dart';
import 'package:snakecare_driver/features/trip/gps_publisher.dart';

class DriverHomeScreen extends ConsumerStatefulWidget {
  const DriverHomeScreen({
    required this.profile,
    required this.accessToken,
    required this.onSignOut,
    super.key,
  });

  final DriverProfile profile;
  final String accessToken;
  final Future<void> Function() onSignOut;

  @override
  ConsumerState<DriverHomeScreen> createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends ConsumerState<DriverHomeScreen> {
  late final DriverRepository _repository;
  late final GpsPublisher _gpsPublisher;
  late DriverProfile _profile;
  Timer? _pollTimer;
  List<DispatchOffer> _offers = const [];
  Trip? _activeTrip;
  bool _loading = true;
  bool _availabilityBusy = false;
  String? _error;
  String _gpsMessage = 'GPS sharing has not started.';
  bool _gpsDelivered = false;
  bool _consentGrantedThisSession = false;
  bool _consentDeclinedThisSession = false;
  bool _refreshInProgress = false;

  @override
  void initState() {
    super.initState();
    _profile = widget.profile;
    _repository = DriverRepository(ref.read(dioProvider), widget.accessToken);
    _gpsPublisher = GpsPublisher(_repository, _onGpsState);
    _refresh();
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  void _onGpsState(String message, {required bool delivered}) {
    if (!mounted) return;
    setState(() {
      _gpsMessage = message;
      _gpsDelivered = delivered;
    });
  }

  Future<void> _refresh() async {
    if (_refreshInProgress) return;
    _refreshInProgress = true;
    try {
      final results = await Future.wait<Object?>([
        _repository.getProfile(),
        _repository.getOffers(),
        _repository.getActiveTrip(),
      ]);
      if (!mounted) return;
      final profile = results[0] as DriverProfile;
      final offers = results[1] as List<DispatchOffer>;
      final trip = results[2] as Trip?;
      setState(() {
        _profile = profile;
        _offers = offers.where((offer) => offer.status == OfferStatus.pending).toList();
        _activeTrip = trip;
        _loading = false;
        _error = null;
      });
      if ((profile.availability == DriverAvailability.available || trip != null) &&
          !_gpsPublisher.isRunning) {
        final consented = _consentDeclinedThisSession ? false : await _ensureGpsConsent();
        if (consented) {
          final started = await _gpsPublisher.start();
          if (!started && trip == null && profile.availability == DriverAvailability.available) {
            final offline = await _repository.setAvailability(DriverAvailability.offline);
            if (mounted) setState(() => _profile = offline);
          }
        } else if (trip == null && profile.availability == DriverAvailability.available) {
          final offline = await _repository.setAvailability(DriverAvailability.offline);
          if (mounted) setState(() => _profile = offline);
        }
      } else if (profile.availability == DriverAvailability.offline &&
          trip == null && _gpsPublisher.isRunning) {
        await _gpsPublisher.stop();
      }
    } on DioException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.response?.statusCode == 401
            ? 'Your session expired. Sign out and sign in again.'
            : 'Could not refresh driver information. Check your connection.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not refresh driver information. Check your connection.';
      });
    } finally {
      _refreshInProgress = false;
    }
  }

  Future<bool> _showGpsConsent() async {
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Share location while on duty?'),
        content: const Text(
          'SnakeCare will send your foreground device location to the hospital fleet backend '
          'about every 5 seconds while you are Available or handling an active trip. '
          'Location sharing stops when you go Offline or close this screen. '
          'This is not connected to 108/112 dispatch.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not now')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('I agree')),
        ],
      ),
    );
    return accepted == true;
  }

  Future<bool> _ensureGpsConsent({bool askAgain = false}) async {
    if (_consentGrantedThisSession) return true;
    if (_consentDeclinedThisSession && !askAgain) return false;
    final accepted = await _showGpsConsent();
    if (!accepted) {
      _consentDeclinedThisSession = true;
      _onGpsState('GPS not delivered: location sharing consent was not granted.', delivered: false);
      return false;
    }
    _consentDeclinedThisSession = false;
    _consentGrantedThisSession = true;
    return true;
  }

  Future<void> _retryGpsConsent() async {
    final accepted = await _ensureGpsConsent(askAgain: true);
    if (!accepted) return;
    if (_profile.availability == DriverAvailability.available || _activeTrip != null) {
      await _gpsPublisher.start();
    } else {
      _onGpsState('Consent saved for this session. Go Available to start GPS sharing.', delivered: false);
    }
  }

  Future<void> _changeAvailability(bool online) async {
    if (_availabilityBusy) return;
    setState(() => _availabilityBusy = true);
    try {
      if (online) {
        final hasConsent = await _ensureGpsConsent(askAgain: true);
        if (!hasConsent) return;
        final updated = await _repository.setAvailability(DriverAvailability.available);
        if (!mounted) return;
        setState(() => _profile = updated);
        final started = await _gpsPublisher.start();
        if (!started) {
          final offline = await _repository.setAvailability(DriverAvailability.offline);
          if (mounted) setState(() => _profile = offline);
        }
        await _refresh();
      } else {
        final updated = await _repository.setAvailability(DriverAvailability.offline);
        await _gpsPublisher.stop();
        _consentGrantedThisSession = false;
        _consentDeclinedThisSession = false;
        if (!mounted) return;
        setState(() => _profile = updated);
        await _refresh();
      }
    } on DioException catch (error) {
      if (online) await _gpsPublisher.stop();
      if (!mounted) return;
      final code = error.response?.statusCode;
      setState(() => _error = code == 409
          ? 'You cannot go Offline while a trip is active.'
          : 'Availability was not changed by the server.');
      await _refresh();
    } catch (_) {
      if (online) await _gpsPublisher.stop();
      if (mounted) setState(() => _error = 'Could not change availability. Please retry.');
    } finally {
      if (mounted) setState(() => _availabilityBusy = false);
    }
  }

  Future<void> _openProfile() async {
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => ProfileScreen(profile: _profile, onSignOut: widget.onSignOut),
    ));
  }

  Future<void> _openTrip() async {
    final trip = _activeTrip;
    if (trip == null) return;
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => ActiveTripScreen(
        trip: trip,
        repository: _repository,
        onTripUpdated: (updated) {
          if (mounted) setState(() => _activeTrip = updated);
          _refresh();
        },
      ),
    ));
    await _refresh();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _gpsPublisher.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isOnline = _profile.availability == DriverAvailability.available;
    final isBusy = _profile.availability == DriverAvailability.busy;
    return Scaffold(
      appBar: AppBar(
        title: const Text('SnakeCare Driver'),
        actions: [
          IconButton(
            tooltip: 'Profile and sign out',
            onPressed: _openProfile,
            icon: const Icon(Icons.account_circle, size: 30),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Hello, ${_profile.driverName ?? 'Driver'}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(_profile.hospitalName ?? 'Hospital fleet', style: const TextStyle(fontSize: 16)),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isBusy ? Colors.orange.shade100 : isOnline ? Colors.green.shade100 : Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      isBusy ? 'BUSY • ACTIVE TRIP' : isOnline ? 'ONLINE • AVAILABLE FOR OFFERS' : 'OFFLINE',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: isBusy ? Colors.deepOrange.shade900 : isOnline ? Colors.green.shade900 : Colors.black87),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Expanded(child: Text('Online / Available', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600))),
                      if (_availabilityBusy) const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
                      Switch.adaptive(
                        value: isOnline || isBusy,
                        onChanged: _availabilityBusy || isBusy ? null : _changeAvailability,
                      ),
                    ],
                  ),
                  if (isBusy)
                    const Text('Availability is controlled by the active trip and cannot be changed manually.', style: TextStyle(fontSize: 14)),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: Icon(_gpsDelivered ? Icons.gps_fixed : Icons.gps_off, color: _gpsDelivered ? Colors.green : Colors.red, size: 30),
                title: Text(_gpsDelivered ? 'GPS status' : 'GPS not delivered', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                subtitle: Text(_gpsMessage, style: const TextStyle(fontSize: 14)),
                trailing: TextButton(
                  onPressed: _gpsDelivered ? null : _retryGpsConsent,
                  child: const Text('Enable'),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Material(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(10),
                child: Padding(padding: const EdgeInsets.all(12), child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 15))),
              ),
            ],
            const SizedBox(height: 14),
            Row(children: [
              const Expanded(child: Text('Incoming offers', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold))),
              Text('${_offers.length}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ]),
            if (_offers.isEmpty)
              const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('No pending offers right now.', style: TextStyle(fontSize: 16))))
            else
              ..._offers.map((offer) => Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: OfferSheet(
                      offer: offer,
                      repository: _repository,
                      onResolved: _refresh,
                    ),
                  )),
            const SizedBox(height: 14),
            const Text('Current trip', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
            if (_activeTrip == null)
              const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('No active trip assigned.', style: TextStyle(fontSize: 16))))
            else
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('Trip status: ${_activeTrip!.status.name}', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
                    if (_activeTrip!.hospitalName != null) Text(_activeTrip!.hospitalName!, style: const TextStyle(fontSize: 16)),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _openTrip,
                      icon: const Icon(Icons.map),
                      label: const Text('Open active trip', style: TextStyle(fontSize: 18)),
                    ),
                  ]),
                ),
              ),
            if (_loading) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
            const SizedBox(height: 12),
            const Text('Refreshes offers and active-trip status every 5 seconds. GPS updates are foreground-only.', style: TextStyle(fontSize: 12, color: Colors.black54)),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
