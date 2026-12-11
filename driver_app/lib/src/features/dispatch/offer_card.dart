import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:snakecare_driver/data/driver_repository.dart';
import 'package:snakecare_driver/domain/models.dart';

class OfferSheet extends StatefulWidget {
  const OfferSheet({
    required this.offer,
    required this.repository,
    required this.onResolved,
    super.key,
  });

  final DispatchOffer offer;
  final DriverRepository repository;
  final VoidCallback onResolved;

  @override
  State<OfferSheet> createState() => _OfferSheetState();
}

class _OfferSheetState extends State<OfferSheet> {
  Timer? _timer;
  bool _busy = false;
  String? _message;
  late int _secondsRemaining;
  late bool _hasServerExpiry;

  @override
  void initState() {
    super.initState();
    _hasServerExpiry = widget.offer.secondsRemaining != null;
    _secondsRemaining = widget.offer.secondsRemaining ?? 0;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_secondsRemaining > 0) {
        setState(() => _secondsRemaining -= 1);
      }
    });
  }




  @override
  void didUpdateWidget(covariant OfferSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.offer.id != widget.offer.id ||
        oldWidget.offer.secondsRemaining != widget.offer.secondsRemaining) {
      _hasServerExpiry = widget.offer.secondsRemaining != null;
      _secondsRemaining = widget.offer.secondsRemaining ?? 0;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _accept() async {
    if (_busy || !_hasServerExpiry || _secondsRemaining == 0) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await widget.repository.acceptOffer(widget.offer.id);
      if (!mounted) return;
      widget.onResolved();
    } on DioException catch (error) {
      final code = error.response?.statusCode;
      setState(() {
        _message = code == 409 || code == 410
            ? 'This offer was already taken or has expired. Refreshing offers.'
            : 'Could not accept the offer. Check your connection and try again.';
      });
      if (code == 409 || code == 410) widget.onResolved();
    } catch (_) {
      setState(() => _message = 'Could not accept the offer. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decline() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await widget.repository.declineOffer(widget.offer.id);
      if (mounted) widget.onResolved();
    } on DioException catch (error) {
      final code = error.response?.statusCode;
      setState(() {
        _message = code == 409 || code == 410
            ? 'This offer is no longer available. Refreshing offers.'
            : 'Could not decline the offer. Please try again.';
      });
      if (code == 409 || code == 410) widget.onResolved();
    } catch (_) {
      setState(() => _message = 'Could not decline the offer. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final expired = _hasServerExpiry && _secondsRemaining == 0;
    return Card(
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.emergency, color: Colors.red, size: 30),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('Incoming trip offer', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
                ),
                Text(_hasServerExpiry ? '$_secondsRemaining s' : '…', style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: expired ? Colors.red : Colors.deepOrange,
                )),
              ],
            ),
            const SizedBox(height: 8),
            const Text('Hospital fleet only — not connected to 108/112 dispatch.', style: TextStyle(fontSize: 12, color: Colors.black54)),
            const SizedBox(height: 14),
            Text(widget.offer.hospitalName ?? 'Hospital', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text('Pickup: ${widget.offer.pickupLatitude.toStringAsFixed(5)}, ${widget.offer.pickupLongitude.toStringAsFixed(5)}', style: const TextStyle(fontSize: 16)),
            if (widget.offer.distanceKm != null)
              Text('Distance: ${widget.offer.distanceKm!.toStringAsFixed(1)} km', style: const TextStyle(fontSize: 17)),
            if (widget.offer.eta != null) ...[
              Text('Rough estimate: ${widget.offer.eta!.estimatedMinutes} min', style: const TextStyle(fontSize: 17)),
              Text(widget.offer.eta!.disclaimer, style: const TextStyle(fontSize: 12, color: Colors.black54)),
            ],
            if (_message != null) ...[
              const SizedBox(height: 10),
              Text(_message!, style: const TextStyle(color: Colors.red, fontSize: 14)),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : _decline,
                    child: const Text('Decline', style: TextStyle(fontSize: 17)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _busy || expired || !_hasServerExpiry ? null : _accept,
                    child: _busy
                        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Accept', style: TextStyle(fontSize: 17)),
                  ),
                ),
              ],
            ),
            if (!_hasServerExpiry)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Waiting for the server to provide the offer expiry. Accept is disabled until then.', style: TextStyle(color: Colors.deepOrange)),
              ),
            if (expired)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Offer expired. Waiting for the server to refresh the offer list.', style: TextStyle(color: Colors.red)),
              ),
          ],
        ),
      ),
    );
  }
}
