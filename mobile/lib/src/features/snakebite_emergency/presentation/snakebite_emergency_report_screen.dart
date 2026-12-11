import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import 'package:snakecare_mobile/src/core/theme/app_theme.dart';
import 'package:snakecare_mobile/src/features/auth/domain/auth_session.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/data/snakebite_report_repository.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/data/triage_state.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/domain/snakebite_report.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/domain/triage_engine.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/presentation/prepare_112_call_sheet.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/presentation/triage_calculator_screen.dart';

/// Snakebite Emergency Report Screen.
///
/// Reached from the Quick SOS screen via the "File Emergency Report" card.
/// Collects:
///   - Bite location on body (dropdown)
///   - Patient age (optional)
///   - Bite photo (camera or gallery, stored locally)
///   - Current GPS location
///   - Full AVPU + vitals (pulse, breaths, SpO2, BP, temperature)
///
/// All data persists offline through [SnakebiteReportRepository].
class SnakebiteEmergencyReportScreen extends ConsumerStatefulWidget {
  const SnakebiteEmergencyReportScreen({
    required this.accessToken,
    super.key,
    this.session,
    this.existingReportId,
  });

  final String accessToken;
  final AuthSession? session;

  /// When set, the screen opens in "edit" mode for that saved report.
  final String? existingReportId;

  @override
  ConsumerState<SnakebiteEmergencyReportScreen> createState() =>
      _SnakebiteEmergencyReportScreenState();
}

class _SnakebiteEmergencyReportScreenState
    extends ConsumerState<SnakebiteEmergencyReportScreen> {
  final _formKey = GlobalKey<FormState>();
  final ScrollController _scroll = ScrollController();

  // ── Form state ─────────────────────────────────────────────────────────────
  BiteLocation _biteLocation = BiteLocation.leg;
  final TextEditingController _ageCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();

  // Photo
  String? _photoPath;
  bool _pickingPhoto = false;

  // GPS
  double? _latitude;
  double? _longitude;
  double? _locationAccuracy;
  bool _fetchingGps = false;

  // Vitals
  final TextEditingController _pulseCtrl = TextEditingController();
  final TextEditingController _breathsCtrl = TextEditingController();
  final TextEditingController _spo2Ctrl = TextEditingController();
  final TextEditingController _systolicCtrl = TextEditingController();
  final TextEditingController _diastolicCtrl = TextEditingController();
  final TextEditingController _tempCtrl = TextEditingController();
  AvpuScale? _avpu;

  // Saving
  bool _saving = false;
  bool _saved = false;
  String? _savedReportId;

  // Edit mode
  SnakebiteReport? _existingReport;
  bool _loadingExisting = false;

  @override
  void initState() {
    super.initState();
    if (widget.existingReportId != null) {
      _loadExisting();
    }
  }

  Future<void> _loadExisting() async {
    setState(() => _loadingExisting = true);
    final repo = ref.read(snakebiteReportRepositoryProvider);
    await repo.init();
    final report = repo.getById(widget.existingReportId!);
    if (report != null && mounted) {
      _populateFromReport(report);
    }
    if (mounted) setState(() => _loadingExisting = false);
  }

  void _populateFromReport(SnakebiteReport r) {
    _existingReport = r;
    _biteLocation = r.biteLocation;
    if (r.patientAge != null) _ageCtrl.text = r.patientAge.toString();
    _photoPath = r.bitePhotoPath;
    _latitude = r.latitude;
    _longitude = r.longitude;
    _locationAccuracy = r.locationAccuracy;
    if (r.vitals.pulsePerMin != null) _pulseCtrl.text = r.vitals.pulsePerMin.toString();
    if (r.vitals.breathsPerMin != null) _breathsCtrl.text = r.vitals.breathsPerMin.toString();
    if (r.vitals.oxygenPercent != null) _spo2Ctrl.text = r.vitals.oxygenPercent!.toStringAsFixed(0);
    if (r.vitals.systolicBp != null) _systolicCtrl.text = r.vitals.systolicBp.toString();
    if (r.vitals.diastolicBp != null) _diastolicCtrl.text = r.vitals.diastolicBp.toString();
    if (r.vitals.temperatureCelsius != null) _tempCtrl.text = r.vitals.temperatureCelsius!.toStringAsFixed(1);
    _avpu = r.vitals.responsiveness;
    if (r.notes != null) _notesCtrl.text = r.notes!;
  }

  @override
  void dispose() {
    _scroll.dispose();
    _ageCtrl.dispose();
    _notesCtrl.dispose();
    _pulseCtrl.dispose();
    _breathsCtrl.dispose();
    _spo2Ctrl.dispose();
    _systolicCtrl.dispose();
    _diastolicCtrl.dispose();
    _tempCtrl.dispose();
    super.dispose();
  }

  // ── Photo picker ────────────────────────────────────────────────────────────
  Future<void> _pickPhoto(ImageSource source) async {
    setState(() => _pickingPhoto = true);
    try {
      final picker = ImagePicker();
      final XFile? file = await picker.pickImage(
        source: source,
        imageQuality: 75,
        maxWidth: 1920,
        maxHeight: 1920,
      );
      if (file != null && mounted) {
        setState(() => _photoPath = file.path);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open ${source == ImageSource.camera ? "camera" : "gallery"}: $e'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _pickingPhoto = false);
    }
  }

  void _showPhotoSourceSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: AppTheme.outlineVariant,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Attach Bite Photo',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppTheme.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Photo is stored locally on this device only.',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 12,
                color: AppTheme.outline,
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppTheme.primaryFixed,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.camera_alt_outlined, color: AppTheme.primary, size: 22),
              ),
              title: const Text('Take Photo', style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600)),
              subtitle: const Text('Open camera to photograph bite site'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickPhoto(ImageSource.camera);
              },
            ),
            ListTile(
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppTheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.photo_library_outlined, color: AppTheme.outline, size: 22),
              ),
              title: const Text('Choose from Gallery', style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600)),
              subtitle: const Text('Select existing image from your photos'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickPhoto(ImageSource.gallery);
              },
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  // ── GPS capture ─────────────────────────────────────────────────────────────
  Future<void> _captureGps() async {
    setState(() => _fetchingGps = true);
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Location permission denied — please enable in Settings.'),
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
          return;
        }
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      if (mounted) {
        setState(() {
          _latitude = pos.latitude;
          _longitude = pos.longitude;
          _locationAccuracy = pos.accuracy;
        });
        ref.read(emergencyLocationProvider.notifier).update(
          EmergencyGpsLocation(
            latitude: pos.latitude,
            longitude: pos.longitude,
            accuracy: pos.accuracy,
            address: 'GPS from Emergency Report',
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('GPS error: $e'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _fetchingGps = false);
    }
  }

  // ── Save report ─────────────────────────────────────────────────────────────
  void _navigateToTriage() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TriageCalculatorScreen(
          accessToken: widget.accessToken,
          session: widget.session,
        ),
      ),
    );
  }

  Future<void> _saveReport() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final vitals = SnakebiteVitals(
      pulsePerMin: int.tryParse(_pulseCtrl.text.trim()),
      breathsPerMin: int.tryParse(_breathsCtrl.text.trim()),
      oxygenPercent: double.tryParse(_spo2Ctrl.text.trim()),
      systolicBp: int.tryParse(_systolicCtrl.text.trim()),
      diastolicBp: int.tryParse(_diastolicCtrl.text.trim()),
      temperatureCelsius: double.tryParse(_tempCtrl.text.trim()),
      responsiveness: _avpu,
    );

    final report = SnakebiteReport(
      id: _existingReport?.id ??
          'report-${DateTime.now().millisecondsSinceEpoch}',
      createdAt: _existingReport?.createdAt ?? DateTime.now(),
      biteLocation: _biteLocation,
      patientAge: int.tryParse(_ageCtrl.text.trim()),
      bitePhotoPath: _photoPath,
      latitude: _latitude,
      longitude: _longitude,
      locationAccuracy: _locationAccuracy,
      vitals: vitals,
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
    );

    final repo = ref.read(snakebiteReportRepositoryProvider);
    await repo.saveReport(report);
    ref.invalidate(snakebiteReportsProvider);

    if (mounted) {
      setState(() {
        _saving = false;
        _saved = true;
        _savedReportId = report.id;
        _existingReport = report;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _existingReport != null && _existingReport!.id == report.id
                      ? 'Report updated and saved offline.'
                      : 'Emergency report saved locally.',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          backgroundColor: AppTheme.primaryContainer,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  // ── Helpers ─────────────────────────────────────────────────────────────────
  Widget _sectionHeader(String title, IconData icon) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 10),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: AppTheme.primaryFixed,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: AppTheme.primary, size: 18),
            ),
            const SizedBox(width: 10),
            Text(
              title,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppTheme.onSurface,
              ),
            ),
          ],
        ),
      );

  InputDecoration _fieldDecoration(String label, {String? hint, Widget? suffix}) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        suffixIcon: suffix,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: AppTheme.outlineVariant.withValues(alpha: 0.7)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: AppTheme.outlineVariant.withValues(alpha: 0.7)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
        ),
        filled: true,
        fillColor: AppTheme.surfaceContainerLowest,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      );

  // ── Build ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              children: [
                _buildTopBar(),
                Expanded(
                  child: _loadingExisting
                      ? const Center(child: CircularProgressIndicator())
                      : Form(
                          key: _formKey,
                          child: ListView(
                            controller: _scroll,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            children: [
                              const SizedBox(height: 12),

                              // ── Success Banner ──
                              if (_saved)
                                _buildSavedBanner(),

                              // ── Urgency Header ──
                              _buildUrgencyBanner(),

                              // ── Section 1: Bite Details ──
                              _sectionHeader('Bite Details', Icons.pest_control),

                              // Bite Location Dropdown
                              _buildBiteLocationDropdown(),
                              const SizedBox(height: 12),

                              // Patient Age
                              TextFormField(
                                controller: _ageCtrl,
                                keyboardType: TextInputType.number,
                                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                decoration: _fieldDecoration('Patient Age (optional)', hint: 'e.g. 34'),
                              ),

                              // ── Section 2: Photo ──
                              _sectionHeader('Bite Site Photo (optional)', Icons.camera_alt_outlined),
                              _buildPhotoSection(),

                              // ── Section 3: Location ──
                              _sectionHeader('Scene Location', Icons.location_on_outlined),
                              _buildLocationSection(),

                              // ── Section 4: Vitals ──
                              _sectionHeader('Patient Vitals (all optional)', Icons.monitor_heart_outlined),
                              _buildVitalsSection(),

                              // ── Additional Notes ──
                              _sectionHeader('Additional Notes (optional)', Icons.notes),
                              TextFormField(
                                controller: _notesCtrl,
                                maxLines: 3,
                                decoration: _fieldDecoration(
                                  'Notes',
                                  hint: 'Describe snake appearance, bite circumstances, symptoms...',
                                ),
                              ),

                              const SizedBox(height: 24),

                              // ── Save Button ──
                              _buildSaveButton(),

                              const SizedBox(height: 12),

                              // ── Triage Calculator shortcut ──
                              _buildTriageShortcut(),

                              const SizedBox(height: 12),

                              // ── Prepare for 112 Call shortcut ──
                              _buildPrepare112Shortcut(),

                              const SizedBox(height: 40),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() => Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: AppTheme.surfaceContainerLowest.withValues(alpha: 0.95),
          border: Border(
            bottom: BorderSide(
              color: AppTheme.outlineVariant.withValues(alpha: 0.3),
            ),
          ),
        ),
        child: Row(
          children: [
            IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.arrow_back, color: AppTheme.primary, size: 24),
              splashRadius: 22,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    widget.existingReportId != null
                        ? 'Edit Emergency Report'
                        : 'File Emergency Report',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primary,
                    ),
                  ),
                  const Text(
                    'Saved offline • works without internet',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      color: AppTheme.outline,
                    ),
                  ),
                ],
              ),
            ),
            // Indicator dot: green if saved
            Container(
              width: 10,
              height: 10,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _saved ? AppTheme.primaryContainer : AppTheme.outlineVariant,
              ),
            ),
          ],
        ),
      );

  Widget _buildUrgencyBanner() => Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.secondaryFixed.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.secondary.withValues(alpha: 0.35)),
        ),
        child: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppTheme.secondary, size: 20),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Complete this form while keeping the patient calm and immobilized. '
                'Vitals fields are optional — fill what you can.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  color: AppTheme.secondary,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _buildSavedBanner() => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.primaryFixed.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.primaryFixedDim),
        ),
        child: Row(
          children: [
            const Icon(Icons.check_circle, color: AppTheme.primary, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Report ID: ${_savedReportId ?? ''}\nSaved locally — available offline.',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  color: AppTheme.primary,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _buildBiteLocationDropdown() => DropdownButtonFormField<BiteLocation>(
        value: _biteLocation,
        decoration: _fieldDecoration('Bite Location on Body'),
        items: BiteLocation.values
            .map((loc) => DropdownMenuItem(
                  value: loc,
                  child: Text(loc.displayLabel),
                ))
            .toList(),
        onChanged: (v) {
          if (v != null) setState(() => _biteLocation = v);
        },
        validator: (v) => v == null ? 'Select a bite location' : null,
        borderRadius: BorderRadius.circular(14),
        dropdownColor: AppTheme.surfaceContainerLowest,
      );

  Widget _buildPhotoSection() {
    if (_photoPath != null) {
      return _buildPhotoPreview();
    }
    return InkWell(
      onTap: _pickingPhoto ? null : _showPhotoSourceSheet,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: 110,
        decoration: BoxDecoration(
          color: AppTheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: AppTheme.outlineVariant.withValues(alpha: 0.7),
            style: BorderStyle.solid,
          ),
        ),
        child: _pickingPhoto
            ? const Center(child: CircularProgressIndicator())
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.add_a_photo_outlined,
                    color: AppTheme.outline,
                    size: 32,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Tap to attach photo',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      color: AppTheme.outline,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Camera or Gallery • Stored locally',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      color: AppTheme.outlineVariant,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildPhotoPreview() => Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.file(
              File(_photoPath!),
              height: 180,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                height: 180,
                decoration: BoxDecoration(
                  color: AppTheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Center(
                  child: Icon(Icons.broken_image_outlined, color: AppTheme.outline, size: 40),
                ),
              ),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: Row(
              children: [
                _photoActionChip(
                  icon: Icons.edit,
                  label: 'Change',
                  onTap: _showPhotoSourceSheet,
                ),
                const SizedBox(width: 6),
                _photoActionChip(
                  icon: Icons.delete_outline,
                  label: 'Remove',
                  onTap: () => setState(() => _photoPath = null),
                ),
              ],
            ),
          ),
        ],
      );

  Widget _photoActionChip({required IconData icon, required String label, required VoidCallback onTap}) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 14),
              const SizedBox(width: 4),
              Text(label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      );

  Widget _buildLocationSection() => Column(
        children: [
          FilledButton.icon(
            onPressed: _fetchingGps ? null : _captureGps,
            style: FilledButton.styleFrom(
              backgroundColor: _latitude != null ? AppTheme.primaryContainer : AppTheme.primary,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: _fetchingGps
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : Icon(
                    _latitude != null ? Icons.my_location : Icons.location_searching,
                    size: 20,
                  ),
            label: Text(
              _fetchingGps
                  ? 'Acquiring GPS...'
                  : _latitude != null
                      ? 'Update Location'
                      : 'Use Current Location',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          if (_latitude != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.primaryFixed.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.primaryFixedDim),
              ),
              child: Row(
                children: [
                  const Icon(Icons.location_on, color: AppTheme.primary, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_latitude!.toStringAsFixed(5)}, ${_longitude!.toStringAsFixed(5)}',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.onSurface,
                          ),
                        ),
                        if (_locationAccuracy != null)
                          Text(
                            'Accuracy ±${_locationAccuracy!.toStringAsFixed(0)} m',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 11,
                              color: AppTheme.outline,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => setState(() {
                      _latitude = null;
                      _longitude = null;
                      _locationAccuracy = null;
                    }),
                    icon: const Icon(Icons.close, size: 18, color: AppTheme.outline),
                    splashRadius: 18,
                  ),
                ],
              ),
            ),
          ],
        ],
      );

  Widget _buildVitalsSection() => Column(
        children: [
          // Row 1: Pulse & Breaths
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _pulseCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: _fieldDecoration('Pulse /min', hint: '72'),
                  validator: (v) {
                    if (v == null || v.isEmpty) return null;
                    final n = int.tryParse(v);
                    if (n == null || n < 20 || n > 250) return '20–250';
                    return null;
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _breathsCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: _fieldDecoration('Breaths /min', hint: '16'),
                  validator: (v) {
                    if (v == null || v.isEmpty) return null;
                    final n = int.tryParse(v);
                    if (n == null || n < 4 || n > 60) return '4–60';
                    return null;
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Row 2: SpO2 & Temperature
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _spo2Ctrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: _fieldDecoration('Oxygen %', hint: '98'),
                  validator: (v) {
                    if (v == null || v.isEmpty) return null;
                    final n = double.tryParse(v);
                    if (n == null || n < 0 || n > 100) return '0–100%';
                    return null;
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _tempCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: _fieldDecoration('Temp °C', hint: '37.0'),
                  validator: (v) {
                    if (v == null || v.isEmpty) return null;
                    final n = double.tryParse(v);
                    if (n == null || n < 30 || n > 45) return '30–45°C';
                    return null;
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Row 3: Systolic & Diastolic BP
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _systolicCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: _fieldDecoration('Systolic BP', hint: '120'),
                  validator: (v) {
                    if (v == null || v.isEmpty) return null;
                    final n = int.tryParse(v);
                    if (n == null || n < 50 || n > 250) return '50–250';
                    return null;
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _diastolicCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: _fieldDecoration('Diastolic BP', hint: '80'),
                  validator: (v) {
                    if (v == null || v.isEmpty) return null;
                    final n = int.tryParse(v);
                    if (n == null || n < 30 || n > 150) return '30–150';
                    return null;
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // AVPU Responsiveness
          DropdownButtonFormField<AvpuScale?>(
            value: _avpu,
            decoration: _fieldDecoration('Responsiveness (AVPU)'),
            hint: const Text('Select level (optional)'),
            items: [
              const DropdownMenuItem<AvpuScale?>(value: null, child: Text('— Not assessed —')),
              ...AvpuScale.values.map(
                (a) => DropdownMenuItem(
                  value: a,
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _avpuColor(a),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(a.displayLabel),
                    ],
                  ),
                ),
              ),
            ],
            onChanged: (v) => setState(() => _avpu = v),
            borderRadius: BorderRadius.circular(14),
            dropdownColor: AppTheme.surfaceContainerLowest,
          ),
          const SizedBox(height: 4),
          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'A=Alert  V=Responds to Voice  P=Responds to Pain  U=Unresponsive',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 10,
                color: AppTheme.outline,
                height: 1.3,
              ),
            ),
          ),
        ],
      );

  Color _avpuColor(AvpuScale a) => switch (a) {
        AvpuScale.alert => AppTheme.primaryContainer,
        AvpuScale.verbal => const Color(0xFFE6A800),
        AvpuScale.pain => AppTheme.secondary,
        AvpuScale.unresponsive => AppTheme.error,
      };

  Widget _buildSaveButton() => FilledButton.icon(
        onPressed: _saving ? null : _saveReport,
        style: FilledButton.styleFrom(
          backgroundColor: AppTheme.secondary,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        icon: _saving
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Icons.save_outlined, size: 22),
        label: Text(
          _saving
              ? 'Saving...'
              : _saved
                  ? 'Update Report'
                  : 'Save Emergency Report',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      );

  Widget _buildTriageShortcut() {
    final result = ref.watch(triageResultProvider);
    final hasResult = result != null;

    return OutlinedButton.icon(
      onPressed: _navigateToTriage,
      style: OutlinedButton.styleFrom(
        foregroundColor: AppTheme.tertiary,
        side: const BorderSide(color: AppTheme.tertiaryContainer, width: 1.5),
        backgroundColor: AppTheme.tertiaryFixed.withValues(alpha: 0.15),
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      icon: Icon(
        hasResult ? Icons.bar_chart_rounded : Icons.calculate_outlined,
        size: 20,
      ),
      label: Text(
        hasResult
            ? 'Triage: ${result.risk.label} (${result.score} pts) — Recalculate'
            : 'Run Triage Calculator',
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildPrepare112Shortcut() {
    return FilledButton.icon(
      onPressed: () => showPrepare112CallSheet(context),
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xFF1E293B),
        foregroundColor: Colors.white,
        side: BorderSide(
          color: const Color(0xFF38BDF8).withValues(alpha: 0.4),
          width: 1.5,
        ),
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      icon: const Icon(
        Icons.record_voice_over_rounded,
        color: Color(0xFF38BDF8),
        size: 20,
      ),
      label: const Text(
        'Prepare for 112 Call (TTS & Script)',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}
