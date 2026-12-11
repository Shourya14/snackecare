import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:snakecare_driver/data/driver_repository.dart';
import 'package:snakecare_driver/domain/models.dart';

class DriverRegistrationScreen extends StatefulWidget {
  const DriverRegistrationScreen({
    required this.dio,
    required this.accessToken,
    required this.onSubmitted,
    required this.onSignOut,
    super.key,
  });

  final Dio dio;
  final String accessToken;
  final VoidCallback onSubmitted;
  final Future<void> Function() onSignOut;

  @override
  State<DriverRegistrationScreen> createState() => _DriverRegistrationScreenState();
}

class _DriverRegistrationScreenState extends State<DriverRegistrationScreen> {
  late final DriverRepository _repository;
  final _name = TextEditingController();
  final _vehicle = TextEditingController();
  final _reference = TextEditingController();
  final _search = TextEditingController();
  List<HospitalOption> _hospitals = const [];
  HospitalOption? _selectedHospital;
  bool _loadingHospitals = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _repository = DriverRepository(widget.dio, widget.accessToken);
    _loadHospitals();
  }

  @override
  void dispose() {
    _name.dispose();
    _vehicle.dispose();
    _reference.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadHospitals({String search = ''}) async {
    setState(() {
      _loadingHospitals = true;
      _error = null;
    });
    try {
      final hospitals = await _repository.getHospitals(search: search);
      if (!mounted) return;
      setState(() {
        _hospitals = hospitals;
        if (_selectedHospital != null &&
            !hospitals.any((item) => item.id == _selectedHospital!.id)) {
          _selectedHospital = null;
        }
      });
    } on DioException catch (error) {
      if (!mounted) return;
      setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _loadingHospitals = false);
    }
  }

  String _message(DioException error) {
    final data = error.response?.data;
    if (data is Map<String, dynamic> && data['detail'] is String) {
      return data['detail'] as String;
    }
    return 'Could not load hospitals. Check your connection and retry.';
  }

  Future<void> _submit() async {
    final hospital = _selectedHospital;
    if (hospital == null || _name.text.trim().length < 2 ||
        _vehicle.text.trim().length < 3 || _reference.text.trim().length < 3) {
      setState(() => _error = 'Select a hospital and complete all registration fields.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await _repository.register(
        hospitalId: hospital.id,
        driverName: _name.text,
        vehicleNumber: _vehicle.text,
        verificationReference: _reference.text,
      );
      if (mounted) widget.onSubmitted();
    } on DioException catch (error) {
      if (!mounted) return;
      final code = error.response?.statusCode;
      setState(() => _error = code == 409
          ? 'A registration already exists for this account. Sign in again to view its status.'
          : _message(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Driver registration'),
          actions: [TextButton(onPressed: widget.onSignOut, child: const Text('Sign out'))],
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(Icons.local_hospital, size: 54),
                    const SizedBox(height: 12),
                    Text('Register with your hospital',
                        style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 8),
                    const Text(
                      'Submit your details for hospital review. You will remain Offline '
                      'until the hospital approves your registration.',
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: _search,
                      decoration: InputDecoration(
                        labelText: 'Search hospital',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: IconButton(
                          tooltip: 'Search',
                          onPressed: _loadingHospitals ? null : () => _loadHospitals(search: _search.text),
                          icon: const Icon(Icons.arrow_forward),
                        ),
                      ),
                      onSubmitted: (value) => _loadHospitals(search: value),
                    ),
                    const SizedBox(height: 12),
                    if (_loadingHospitals)
                      const Center(child: CircularProgressIndicator())
                    else if (_hospitals.isEmpty)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text('No active hospitals are available for registration.'),
                          TextButton.icon(
                            onPressed: () => _loadHospitals(search: _search.text),
                            icon: const Icon(Icons.refresh),
                            label: const Text('Retry hospital search'),
                          ),
                        ],
                      )
                    else
                      DropdownButtonFormField<String>(
                        value: _selectedHospital?.id,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Hospital'),
                        items: _hospitals.map((hospital) => DropdownMenuItem<String>(
                          value: hospital.id,
                          child: Text(hospital.address == null || hospital.address!.isEmpty
                              ? hospital.name
                              : '${hospital.name} • ${hospital.address}',
                              overflow: TextOverflow.ellipsis),
                        )).toList(),
                        onChanged: (id) {
                          setState(() {
                            _selectedHospital = id == null
                                ? null
                                : _hospitals.firstWhere((item) => item.id == id);
                          });
                        },
                      ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(labelText: 'Driver full name'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _vehicle,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(labelText: 'Vehicle number'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _reference,
                      decoration: const InputDecoration(
                        labelText: 'Hospital employee / verification reference',
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _submitting || _loadingHospitals ? null : _submit,
                      child: _submitting
                          ? const SizedBox(height: 20, width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Submit for hospital approval'),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Submitting a registration does not approve driver access. '
                      'Only the selected hospital can review and approve it. '
                      'This app is not connected to 108/112 dispatch.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
