import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:snakecare_mobile/src/features/auth/presentation/auth_controller.dart';
import 'package:snakecare_mobile/src/features/doctor_workspace/data/doctor_workspace_repository.dart';
import 'package:snakecare_mobile/src/features/doctor_workspace/domain/doctor_workspace.dart';
import 'package:snakecare_mobile/src/features/medical_passport/presentation/clinical_history_screen.dart';

class DoctorWorkspaceScreen extends ConsumerStatefulWidget {
  const DoctorWorkspaceScreen({required this.accessToken, super.key});
  final String accessToken;
  @override
  ConsumerState<DoctorWorkspaceScreen> createState() => _DoctorWorkspaceScreenState();
}

class _DoctorWorkspaceScreenState extends ConsumerState<DoctorWorkspaceScreen> with WidgetsBindingObserver {
  DoctorWorkspace? _workspace;
  String? _error;
  bool _loading = true;
  bool _refreshing = false;
  final Set<String> _acknowledging = {};
  Timer? _poller;
  bool _visible = true;
  DoctorWorkspaceRepository get _repository => ref.read(doctorWorkspaceRepositoryProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    _startPolling();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _visible = state == AppLifecycleState.resumed;
    if (_visible) {
      _startPolling();
      if (ModalRoute.of(context)?.isCurrent ?? true) _refresh();
    } else {
      _poller?.cancel();
      _poller = null;
    }
  }

  void _startPolling() {
    _poller?.cancel();
    if (_visible) {
      _poller = Timer.periodic(const Duration(seconds: 5), (_) {
        if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
          _refresh();
        }
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poller?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final result = await _repository.getWorkspace(widget.accessToken);
      if (!mounted) return;
      setState(() { _workspace = result; _error = null; _loading = false; });
    } on DioException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.response?.statusCode == 403
            ? 'This account is not authorized for the doctor workspace.'
            : 'Could not connect to the doctor workspace. Check your connection and retry.';
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() { _error = 'The doctor workspace response could not be read.'; _loading = false; });
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _acknowledge(DoctorPreAlert alert) async {
    if (_acknowledging.contains(alert.id) || !alert.canAcknowledge) return;
    setState(() => _acknowledging.add(alert.id));
    try {
      await _repository.acknowledgePreAlert(widget.accessToken, alert.id);
      await _refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pre-alert acknowledged.')));
    } on DioException catch (error) {
      if (!mounted) return;
      final code = error.response?.statusCode;
      final message = code == 409
          ? 'This pre-alert has already been handled or has expired.'
          : code == 403 ? 'You are not authorized to acknowledge this pre-alert.'
          : 'Could not acknowledge the pre-alert. Try again.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      await _refresh();
    } finally {
      if (mounted) setState(() => _acknowledging.remove(alert.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final workspace = _workspace;
    return Scaffold(
      appBar: AppBar(title: const Text('Doctor workspace'), actions: [
        IconButton(tooltip: 'Sign out',
          onPressed: () => ref.read(authControllerProvider.notifier).logout(),
          icon: const Icon(Icons.logout)),
      ]),
      body: SafeArea(child: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (_loading && workspace == null)
            const Padding(padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator())),
          if (_error != null) _ErrorPanel(message: _error!, onRetry: _refresh),
          if (workspace != null) ...[
            Card(child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.medical_services_outlined)),
              title: Text(workspace.doctor.displayName),
              subtitle: Text(workspace.doctor.email),
            )),
            const SizedBox(height: 14),
            _heading(context, 'My hospital', Icons.local_hospital_outlined),
            Card(child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.local_hospital_outlined)),
              title: Text(workspace.hospital?.name ?? 'No hospital affiliation'),
              subtitle: Text([
                if (workspace.hospital?.address?.isNotEmpty == true) workspace.hospital!.address!,
                if (workspace.hospital?.city?.isNotEmpty == true) workspace.hospital!.city!,
                if (workspace.hospital == null) 'Ask your hospital administrator to link your account.',
              ].join('\n')),
            )),
            const SizedBox(height: 18),
            _heading(context, 'Patients with active access', Icons.people_alt_outlined,
              trailing: Text('${workspace.authorizedPatients.length}')),
            if (workspace.authorizedPatients.isEmpty)
              const _EmptyPanel('No patients have active access to their records yet.'),
            for (final patient in workspace.authorizedPatients)
              Card(child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                title: Text(patient.patientName),
                subtitle: Text([
                  'Health ID: ${patient.healthId}',
                  if (patient.bloodGroup?.isNotEmpty == true) 'Blood group: ${patient.bloodGroup}',
                  if (patient.expiresAt != null) 'Access expires: ${patient.expiresAt!.toLocal()}',
                ].join('\n')),
                isThreeLine: true,
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => ClinicalHistoryScreen(
                    accessToken: widget.accessToken, initialHealthId: patient.healthId),
                )),
              )),
            const SizedBox(height: 18),
            _heading(context, 'Incoming pre-alerts', Icons.notifications_active_outlined,
              trailing: Text('${workspace.preAlerts.where((a) => a.status == 'pending').length} pending')),
            if (workspace.preAlerts.isEmpty) const _EmptyPanel('There are no incoming pre-alerts.'),
            for (final alert in workspace.preAlerts) _alertCard(context, alert),
            const SizedBox(height: 14),
            Card(child: Padding(padding: const EdgeInsets.all(14),
              child: Text(workspace.disclaimer, style: Theme.of(context).textTheme.bodySmall))),
          ],
          if (!_loading && workspace == null && _error == null)
            const _EmptyPanel('Doctor workspace is not available.'),
          const SizedBox(height: 24),
        ]),
      )),
    );
  }

  Widget _heading(BuildContext context, String title, IconData icon, {Widget? trailing}) =>
      Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(children: [
        Icon(icon, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
        if (trailing != null) trailing,
      ]));

  Widget _alertCard(BuildContext context, DoctorPreAlert alert) => Card(
    child: Padding(padding: const EdgeInsets.all(14), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.notification_important_outlined), const SizedBox(width: 8),
          Expanded(child: Text(alert.notice, style: Theme.of(context).textTheme.titleMedium)),
          Chip(label: Text(alert.status.toUpperCase()), visualDensity: VisualDensity.compact),
        ]),
        const SizedBox(height: 8),
        Text('Received: ${alert.createdAt?.toLocal() ?? 'Time unavailable'}'),
        if (alert.expiresAt != null) Text('Expires: ${alert.expiresAt!.toLocal()}'),
        if (alert.status == 'pending') ...[
          const SizedBox(height: 10),
          SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: _acknowledging.contains(alert.id) ? null : () => _acknowledge(alert),
            icon: _acknowledging.contains(alert.id)
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.check_circle_outline),
            label: const Text('Acknowledge'),
          )),
        ],
        if (alert.status == 'acknowledged' && alert.respondedAt != null)
          Text('Acknowledged: ${alert.respondedAt!.toLocal()}'),
      ],
    )),
  );
}

class _EmptyPanel extends StatelessWidget {
  const _EmptyPanel(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Card(child: Padding(
    padding: const EdgeInsets.all(18), child: Text(message, textAlign: TextAlign.center)));
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.message, required this.onRetry});
  final String message;
  final Future<void> Function() onRetry;
  @override
  Widget build(BuildContext context) => Card(child: Padding(
    padding: const EdgeInsets.all(18), child: Column(children: [
      const Icon(Icons.cloud_off_outlined, size: 32), const SizedBox(height: 8),
      Text(message, textAlign: TextAlign.center), const SizedBox(height: 8),
      OutlinedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Retry')),
    ])));
}
