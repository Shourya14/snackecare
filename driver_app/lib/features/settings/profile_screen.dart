import 'package:flutter/material.dart';
import 'package:snakecare_driver/domain/models.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({required this.profile, required this.onSignOut, super.key});

  final DriverProfile profile;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Driver profile')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const CircleAvatar(radius: 36, child: Icon(Icons.person, size: 42)),
            const SizedBox(height: 16),
            _detail('Driver name', profile.driverName ?? 'Not provided'),
            _detail('Vehicle number', profile.vehicleNumber ?? 'Not provided'),
            _detail('Hospital', profile.hospitalName ?? profile.hospitalId),
            _detail('Registration', profile.status.name.toUpperCase()),
            _detail('Availability', profile.availability.name.toUpperCase()),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Sign out?'),
                    content: const Text('You will be signed out of the driver app.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Stay')),
                      FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sign out')),
                    ],
                  ),
                );
                if (confirmed == true) await onSignOut();
              },
              icon: const Icon(Icons.logout),
              label: const Text('Sign out', style: TextStyle(fontSize: 18)),
            ),
          ],
        ),
      );

  Widget _detail(String label, String value) => Card(
        child: ListTile(
          title: Text(label, style: const TextStyle(fontSize: 14, color: Colors.black54)),
          subtitle: Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        ),
      );
}
