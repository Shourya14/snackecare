// ignore_for_file: require_trailing_commas, curly_braces_in_flow_control_structures

import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:snakecare_mobile/src/features/auth/presentation/auth_controller.dart';
import 'package:snakecare_mobile/src/features/medical_passport/data/medical_passport_repository.dart';
import 'package:snakecare_mobile/src/features/medical_passport/domain/medical_passport.dart';
import 'package:snakecare_mobile/src/features/offline_resilience/domain/emergency_share.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter/services.dart';
import 'package:snakecare_mobile/src/core/localization/app_localizations.dart';
import 'package:snakecare_mobile/src/features/offline_resilience/data/emergency_platform_service.dart';
import 'package:snakecare_mobile/src/features/offline_resilience/data/offline_resilience_store.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:snakecare_mobile/src/core/widgets/emergency_video_link.dart';
import 'package:snakecare_mobile/src/features/first_aid/presentation/first_aid_flashcards_screen.dart';
import 'package:snakecare_mobile/src/features/first_aid/presentation/first_aid_guide_screen.dart';
import 'package:snakecare_mobile/src/features/regional_identifier/presentation/regional_identifier_screen.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/presentation/guardian_sos_mode_screen.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/presentation/triage_calculator_screen.dart';
import 'package:snakecare_mobile/src/features/species_identification/presentation/photo_species_identification_screen.dart';

class OfflineResilienceScreen extends ConsumerStatefulWidget {
  const OfflineResilienceScreen({
    this.showStandaloneTools = true,
    super.key,
  });

  final bool showStandaloneTools;

  @override
  ConsumerState<OfflineResilienceScreen> createState() =>
      _OfflineResilienceScreenState();
}

class _OfflineResilienceScreenState
    extends ConsumerState<OfflineResilienceScreen> {
  static const _firstAidVideoId = 'fd42XW9RJeE';
  static const _symptomWeights = <String, int>{
    'Difficulty breathing': 5,
    'Drooping eyelids': 4,
    'Unconsciousness': 5,
    'Severe bleeding': 4,
    'Vomiting': 2,
    'Spreading swelling': 3,
    'Pain at bite': 1,
    'Unknown snake': 1,
  };
  final selected = <String>{};
  final gatewayNumber = TextEditingController();
  final platformService = const EmergencyPlatformService();
  StreamSubscription<List<ConnectivityResult>>? connectivitySubscription;
  bool online = true;
  bool responderMode = false;
  bool bleBroadcast = false;
  int? riskScore;
  String? riskLabel;
  double? latitude;
  double? longitude;
  MedicalPassport? passport;
  String contactStatus = 'Loading saved emergency contacts…';
  bool sending = false;
  DateTime? locationAt;
  List<PassportEmergencyContact> get contacts {
    final items = [...?passport?.emergencyContacts];
    items.sort((a, b) => a.priority.compareTo(b.priority));
    return items;
  }

  EmergencyCapabilities? emergencyCapabilities;
  String transportStatus = 'No SOS transport attempted yet.';
  String signalStatus = 'Signal reading not checked.';

  @override
  void initState() {
    super.initState();
    unawaited(_loadContacts());
    platformService.capabilities().then((value) {
      if (mounted) setState(() => emergencyCapabilities = value);
    });
    Connectivity().checkConnectivity().then(_setConnectivity);
    connectivitySubscription = Connectivity().onConnectivityChanged.listen(
          _setConnectivity,
        );
  }

  @override
  void dispose() {
    connectivitySubscription?.cancel();
    gatewayNumber.dispose();
    super.dispose();
  }

  void _setConnectivity(List<ConnectivityResult> result) {
    if (!mounted) return;
    setState(
        () => online = result.any((item) => item != ConnectivityResult.none));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(context.tr('offline_center')),
          backgroundColor: Theme.of(context).colorScheme.primary,
          foregroundColor: Theme.of(context).colorScheme.onPrimary,
          actions: const [LanguageMenu()],
        ),
        body: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _statusBanner(),
                    const SizedBox(height: 14),
                    _callAndSosCard(),
                    if (widget.showStandaloneTools) ...[
                      const SizedBox(height: 12),
                      _offlineToolkitCard(),
                    ],
                    const SizedBox(height: 12),
                    _transportStatusCard(),
                    const SizedBox(height: 16),
                    _triageCard(),
                    const SizedBox(height: 16),
                    _firstAidCard(),
                    const SizedBox(height: 16),
                    _videoCard(),
                    const SizedBox(height: 16),
                    _hospitalCard(),
                    const SizedBox(height: 16),
                    _lowSignalCard(),
                    const SizedBox(height: 16),
                    _tripCard(),
                    const SizedBox(height: 16),
                    const Card(
                      color: Color(0xFFFFF3E0),
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'Honest limitation: if there is no tower, satellite link, or nearby relay phone, a phone-only SOS cannot leave the area. Satellite or LoRa hardware is required for that case.',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ))),
      );

  Widget _statusBanner() => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: (online ? Colors.green : Colors.orange).withValues(alpha: .12),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(children: [
          Icon(online ? Icons.cloud_done : Icons.cloud_off,
              color: online ? Colors.green : Colors.orange),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              online
                  ? 'Network detected • delivery is confirmed separately'
                  : 'Offline • first aid and saved tools remain available',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Text('${OfflineResilienceStore.pendingCount} pending'),
        ]),
      );

  Widget _callAndSosCard() => Card(
        color: const Color(0xFFE53935),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(children: [
            const Icon(Icons.sos, color: Colors.white, size: 54),
            Text(context.tr('emergency'),
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            Text(context.tr('call_first'),
                style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => launchUrl(Uri(scheme: 'tel', path: '112')),
                  style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFFE53935)),
                  icon: const Icon(Icons.call),
                  label: Text(context.tr('call_112')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: sending ? null : _queueSos,
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white)),
                  icon: const Icon(Icons.outbox),
                  label: Text(context.tr('queue_sos')),
                ),
              ),
            ]),
          ]),
        ),
      );

  Widget _offlineToolkitCard() => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Offline AI, First Aid & Snake ID',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                'All tools below work directly on your phone without signing in or needing a backend server.',
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            const FirstAidGuideScreen(accessToken: ''),
                      ),
                    ),
                    icon: const Icon(Icons.healing_outlined),
                    label: const Text('First Aid Guide'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            const FirstAidFlashcardsScreen(accessToken: ''),
                      ),
                    ),
                    icon: const Icon(Icons.style_outlined),
                    label: const Text('4-4-4 Flashcards'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            const TriageCalculatorScreen(accessToken: ''),
                      ),
                    ),
                    icon: const Icon(Icons.calculate_outlined),
                    label: const Text('Triage Calculator'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => PhotoSpeciesIdentificationScreen(
                          onEmergencyHelp: () => Navigator.of(context).pop(),
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Photo Snake ID'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => RegionalIdentifierScreen(
                          onEmergencyHelp: () => Navigator.of(context).pop(),
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('Regional Snakes'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const GuardianSosModeScreen(),
                      ),
                    ),
                    icon: const Icon(Icons.record_voice_over_outlined),
                    label: const Text('Guardian SOS'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );

  Widget _transportStatusCard() => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Emergency transport status',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(transportStatus),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _capabilityChip(
                    'SMS composer',
                    emergencyCapabilities?.smsComposer == true,
                  ),
                  _capabilityChip(
                    'Dialer',
                    emergencyCapabilities?.dialer == true,
                  ),
                  _capabilityChip(
                    'BLE advertiser',
                    emergencyCapabilities?.bleAdvertiser == true,
                  ),
                ],
              ),
            ],
          ),
        ),
      );

  Widget _capabilityChip(String label, bool available) => Chip(
        avatar: Icon(
          available ? Icons.check_circle : Icons.info_outline,
          size: 18,
          color: available ? Colors.green : Colors.orange,
        ),
        label: Text('$label: ${available ? 'ready' : 'unavailable'}'),
      );

  Widget _triageCard() => _section(
        'Check symptoms',
        Icons.health_and_safety,
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text(
              'Select everything you can observe. Every suspected snakebite needs urgent assessment, even with no symptoms.'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _symptomWeights.keys
                .map((item) => FilterChip(
                      label: Text(item),
                      selected: selected.contains(item),
                      onSelected: (value) => setState(() =>
                          value ? selected.add(item) : selected.remove(item)),
                    ))
                .toList(),
          ),
          const SizedBox(height: 10),
          FilledButton(
              onPressed: _assess, child: const Text('Calculate local risk')),
          if (riskScore != null) ...[
            const SizedBox(height: 10),
            Text('$riskLabel RISK • score $riskScore',
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          ],
        ]),
      );

  Widget _firstAidCard() => _section(
        'First aid and prohibited actions',
        Icons.medical_services_outlined,
        const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('1. Keep the person calm and completely still.'),
          Text('2. Move away from the snake; do not catch it.'),
          Text('3. Immobilize the limb below heart level.'),
          Text('4. Remove rings, watches, shoes, and tight clothing.'),
          Text('5. Note the time and reach suitable care urgently.'),
          Divider(height: 22),
          Text(
              'DO NOT cut, suck, wash, ice, massage, shock, or tightly tourniquet the wound.',
              style: TextStyle(
                  color: Color(0xFFE53935), fontWeight: FontWeight.w800)),
        ]),
      );

  Widget _videoCard() => _section(
        context.tr('video_title'),
        Icons.ondemand_video_outlined,
        const EmergencyVideoLink(videoId: _firstAidVideoId),
      );

  Widget _hospitalCard() => _section(
        'Cached hospitals',
        Icons.local_hospital_outlined,
        Column(children: [
          const Text(
              'Approximate straight-line distance • not road distance or ETA.'),
          const SizedBox(height: 8),
          const Text(
              'Only backend-sourced cached records are shown here. Availability must always be confirmed with the hospital.'),
          if (OfflineResilienceStore.hospitals.isEmpty)
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.info_outline),
              title: Text('No hospital directory snapshot is cached.'),
              subtitle: Text(
                'Reconnect to load the backend hospital directory. Offline records may be outdated and do not confirm emergency availability.',
              ),
            )
          else
            ...OfflineResilienceStore.hospitals.map(
              (item) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(child: Icon(Icons.local_hospital)),
                title: Text(item['name'] as String),
                subtitle: Text(
                  '${item['status']} • ${item['address'] ?? 'Address unavailable'}',
                ),
                trailing: const Icon(Icons.info_outline),
              ),
            ),
        ]),
      );

  Widget _lowSignalCard() => _section(
        'Contact someone for help',
        Icons.signal_cellular_connected_no_internet_4_bar,
        Column(children: [
          Align(alignment: Alignment.centerLeft, child: Text(contactStatus)),
          if (contacts.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
                spacing: 8,
                runSpacing: 8,
                children: contacts
                    .map((contact) => ActionChip(
                          avatar: const Icon(Icons.person_outline, size: 18),
                          label:
                              Text('${contact.name} • ${contact.phoneNumber}'),
                          onPressed: () => setState(
                              () => gatewayNumber.text = contact.phoneNumber),
                        ))
                    .toList()),
          ],
          TextButton.icon(
              onPressed: _loadContacts,
              icon: const Icon(Icons.refresh),
              label: const Text('Reload Medical Passport contacts')),
          TextField(
            controller: gatewayNumber,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Emergency contact or verified gateway number',
              helperText:
                  'Choose a saved contact above, or enter a phone number.',
              prefixIcon: Icon(Icons.phone_forwarded_outlined),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: sending ? null : _prepareSms,
                icon: const Icon(Icons.sms_outlined),
                label: const Text('Preview SOS message & QR'),
              ),
              OutlinedButton.icon(
                onPressed: _prepareMissedCall,
                icon: const Icon(Icons.phone_callback_outlined),
                label: const Text('Call selected contact'),
              ),
            ],
          ),
          const Divider(height: 24),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('BLE SOS broadcast'),
            subtitle: const Text(
                'Sends a short beacon to nearby compatible receivers. Android only. Enable, then save SOS to start. This does not confirm help is coming.'),
            value: bleBroadcast,
            onChanged: emergencyCapabilities?.bleAdvertiser == true
                ? _toggleBle
                : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Community responder mode'),
            subtitle: const Text(
                'Planned: receive nearby SOS beacons and relay them when connected. Scanning and relay are not implemented in this build.'),
            value: false,
            onChanged: null,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.my_location),
            title: const Text('Your location'),
            subtitle: Text('${emergencyLocationText(latitude, longitude)}'
                '${locationAt == null ? '' : '\nCaptured: ${locationAt!.toLocal()}'}'),
            trailing: IconButton(
                icon: const Icon(Icons.refresh), onPressed: _refreshLocation),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.signal_cellular_alt),
            title: const Text('Android cellular signal'),
            subtitle: Text(signalStatus),
            trailing: IconButton(
              tooltip: 'Read signal strength',
              icon: const Icon(Icons.refresh),
              onPressed: _refreshSignal,
            ),
          ),
          const Text(
              'SMS requires cellular service and a messaging app. A missed call carries no symptoms or location. BLE needs a compatible receiver nearby.'),
        ]),
      );

  Widget _tripCard() => _section(
        'Pre-departure check-in',
        Icons.route_outlined,
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text(
              'Save your return time and share your plan with a trusted contact. This build does not automatically notify anyone if you are overdue.'),
          if (OfflineResilienceStore.activeTrip
              case final Map<dynamic, dynamic> trip) ...[
            const SizedBox(height: 10),
            Text(
                'Contact: ${trip['contact']}\nReturn by: ${trip['expected_return']}'),
            TextButton.icon(
              onPressed: () async {
                await OfflineResilienceStore.clearTrip();
                if (mounted) setState(() {});
              },
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('I am back • clear trip'),
            ),
          ],
          const SizedBox(height: 10),
          OutlinedButton.icon(
              onPressed: _registerTrip,
              icon: const Icon(Icons.schedule_send),
              label: const Text('Register trip')),
        ]),
      );

  Widget _section(String title, IconData icon, Widget child) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(icon),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(title,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w800)))
            ]),
            const SizedBox(height: 12),
            child,
          ]),
        ),
      );

  void _assess() {
    final score = selected.fold<int>(
        0, (sum, item) => sum + (_symptomWeights[item] ?? 0));
    setState(() {
      riskScore = score;
      riskLabel = score >= 8
          ? 'CRITICAL'
          : score >= 5
              ? 'HIGH'
              : score >= 2
                  ? 'MODERATE'
                  : 'LOW';
    });
  }

  Future<void> _queueSos() async {
    _assess();
    await _refreshLocation();
    final payload = _sosPayload();
    await OfflineResilienceStore.queueSos(payload);
    var status =
        'SOS saved on this device. No delivery confirmed. Use the SMS preview to contact someone now.';
    if (bleBroadcast &&
        emergencyCapabilities?.bleAdvertiser == true &&
        latitude != null &&
        longitude != null) {
      try {
        await platformService.startBleBroadcast(_blePayload(payload));
        status = '$status BLE relay beacon is active.';
      } on PlatformException catch (error) {
        status = '$status BLE could not start: ${error.message ?? error.code}';
      }
    }
    transportStatus = status;
    if (mounted) setState(() {});
    if (mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(status)));
  }

  Map<String, dynamic> _sosPayload() => {
        'risk': riskLabel,
        'score': riskScore,
        'symptoms': selected.toList(),
        'lat': latitude,
        'lon': longitude,
        'transport_preference': online ? 'api' : 'sms_then_ble',
      };

  String _blePayload(Map<String, dynamic> payload) {
    final score = payload['score'] ?? 0;
    final lat = ((payload['lat'] as num) * 100).round();
    final lon = ((payload['lon'] as num) * 100).round();
    return 'SC1|$score|$lat|$lon';
  }

  String _sosMessage() =>
      'SnakeCare SOS • Suspected snakebite\nRisk: ${riskLabel ?? 'UNASSESSED'} '
      '(score ${riskScore ?? 0})\n${emergencyLocationText(latitude, longitude)}\n'
      'Symptoms: ${selected.isEmpty ? 'not entered' : selected.join(', ')} • '
      'Call the patient and dispatch help. This is user-reported information.';

  Future<void> _prepareSms() async {
    setState(() => sending = true);
    _assess();
    await _refreshLocation();
    if (!mounted) return;
    var includeHealth = false;
    String message() =>
        '${_sosMessage()}${includeHealth && passport != null ? '\n\n${emergencyHealthSummary(passport!)}' : ''}';
    final send = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
            builder: (context, update) => AlertDialog(
                  title: const Text('Review your SOS'),
                  content: SizedBox(
                      width: 480,
                      child: SingleChildScrollView(
                          child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                              'To: ${gatewayNumber.text.isEmpty ? 'No number selected' : gatewayNumber.text}'),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            value: includeHealth,
                            onChanged: passport == null
                                ? null
                                : (value) => update(
                                    () => includeHealth = value ?? false),
                            title: const Text(
                                'Include emergency health information'),
                            subtitle: const Text(
                                'Name, Health ID, blood group, allergies, conditions and medication names. Anyone receiving it can read it.'),
                          ),
                          SelectableText(message()),
                          const SizedBox(height: 12),
                          const Text(
                              'SMS includes the text below the QR; an SMS cannot attach a QR image. Scan this code on another phone to read the same information offline.'),
                          const SizedBox(height: 8),
                          Center(
                              child: QrImageView(
                                  data: message(),
                                  size: 220,
                                  backgroundColor: Colors.white)),
                          TextButton.icon(
                              onPressed: () async {
                                await Clipboard.setData(
                                    ClipboardData(text: message()));
                                if (context.mounted)
                                  ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                          content: Text('SOS copied')));
                              },
                              icon: const Icon(Icons.copy),
                              label: const Text('Copy message')),
                        ],
                      ))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: const Text('Close')),
                    FilledButton(
                        onPressed: validEmergencyPhone(gatewayNumber.text)
                            ? () => Navigator.pop(dialogContext, true)
                            : null,
                        child: const Text('Open SMS app')),
                  ],
                )));
    if (!mounted) return;
    setState(() => sending = false);
    if (send != true) return;
    try {
      await platformService.prepareSms(
        number: gatewayNumber.text,
        message: message(),
      );
      _setTransportStatus(
        'SOS SMS prepared. Confirm and press Send in the messaging app.',
      );
    } on PlatformException catch (error) {
      _setTransportStatus(error.message ?? 'SMS preparation failed.');
    }
  }

  Future<void> _prepareMissedCall() async {
    try {
      await platformService.prepareMissedCall(gatewayNumber.text);
      _setTransportStatus(
        'Contact opened in the dialer. Place and end the call manually.',
      );
    } on PlatformException catch (error) {
      _setTransportStatus(error.message ?? 'Gateway dialer failed.');
    }
  }

  Future<void> _toggleBle(bool value) async {
    if (!value) {
      try {
        await platformService.stopBleBroadcast();
      } on MissingPluginException {
        // Web and unsupported platforms have no active native broadcast.
      }
      if (mounted) {
        setState(() {
          bleBroadcast = false;
          transportStatus = 'BLE SOS broadcast stopped.';
        });
      }
      return;
    }
    if (emergencyCapabilities?.bleAdvertiser != true) {
      _setTransportStatus(
        'This device/browser cannot advertise BLE. Use a supported Android phone.',
      );
      return;
    }
    setState(() {
      bleBroadcast = true;
      transportStatus = 'BLE armed. Queue SOS to begin the emergency beacon.';
    });
  }

  void _setTransportStatus(String value) {
    if (!mounted) return;
    setState(() => transportStatus = value);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _refreshSignal() async {
    try {
      final info = await platformService.signalInfo();
      final available = info['available'] == true;
      final value = available
          ? 'Level ${info['level']} of 4 • ${info['isGsm'] == true ? 'GSM registered' : 'cellular radio'}'
          : (info['reason'] as String? ?? 'Signal reading unavailable.');
      if (mounted) setState(() => signalStatus = value);
    } on PlatformException catch (error) {
      if (mounted) {
        setState(
          () => signalStatus = error.message ?? 'Signal reading unavailable.',
        );
      }
    }
  }

  Future<void> _refreshLocation() async {
    latitude = null;
    longitude = null;
    locationAt = null;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied)
        permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) return;
      final position = await Geolocator.getCurrentPosition()
          .timeout(const Duration(seconds: 12));
      if (mounted)
        setState(() {
          latitude = position.latitude;
          longitude = position.longitude;
          locationAt = DateTime.now();
        });
    } catch (_) {
      // Never substitute demo coordinates for a patient's real location.
    }
  }

  Future<void> _loadContacts() async {
    final session = ref.read(authControllerProvider).valueOrNull;
    if (session == null) {
      if (mounted)
        setState(() => contactStatus =
            'Sign in to load Medical Passport contacts, or enter a number manually.');
      return;
    }
    try {
      final data = await ref
          .read(medicalPassportRepositoryProvider)
          .getOwn(session.accessToken);
      if (!mounted) return;
      setState(() {
        passport = data;
        contactStatus = contacts.isEmpty
            ? 'No saved contacts. Add them in Medical Passport.'
            : 'Saved Medical Passport contacts • tap to select';
        if (gatewayNumber.text.isEmpty && contacts.isNotEmpty)
          gatewayNumber.text = contacts.first.phoneNumber;
      });
    } catch (_) {
      if (mounted)
        setState(() => contactStatus =
            'Could not reload contacts. Enter a number manually or try again when connected.');
    }
  }

  Future<void> _registerTrip() async {
    final contact = TextEditingController(
        text:
            contacts.isEmpty ? gatewayNumber.text : contacts.first.phoneNumber);
    var expected = DateTime.now().add(const Duration(hours: 4));
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Register low-signal trip'),
        content: StatefulBuilder(
            builder: (context, setDialogState) =>
                Column(mainAxisSize: MainAxisSize.min, children: [
                  if (contacts.isNotEmpty)
                    Wrap(
                        spacing: 6,
                        children: contacts
                            .map((item) => ActionChip(
                                  label: Text(item.name),
                                  onPressed: () => setDialogState(
                                      () => contact.text = item.phoneNumber),
                                ))
                            .toList()),
                  TextField(
                      controller: contact,
                      keyboardType: TextInputType.phone,
                      decoration:
                          const InputDecoration(labelText: 'Trusted contact')),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Expected return'),
                    subtitle: Text(expected.toLocal().toString()),
                    onTap: () async {
                      final date = await showDatePicker(
                          context: context,
                          initialDate: expected,
                          firstDate: DateTime.now(),
                          lastDate:
                              DateTime.now().add(const Duration(days: 30)));
                      if (date == null || !context.mounted) return;
                      final time = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay.fromDateTime(expected));
                      if (time != null)
                        setDialogState(() => expected = DateTime(date.year,
                            date.month, date.day, time.hour, time.minute));
                    },
                  ),
                ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Save check-in')),
        ],
      ),
    );
    if (save == true &&
        (!validEmergencyPhone(contact.text) ||
            !expected.isAfter(DateTime.now()))) {
      _setTransportStatus(
          'Enter a valid phone number and a future return time.');
    } else if (save == true) {
      await OfflineResilienceStore.saveTrip(
          contact: contact.text.trim(), expectedReturn: expected);
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Trip saved on this device. Tell your contact your return time; automatic alerts are not active.')));
      }
    }
    contact.dispose();
  }
}
