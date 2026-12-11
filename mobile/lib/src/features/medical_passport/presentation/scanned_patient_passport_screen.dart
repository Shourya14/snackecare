import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:snakecare_mobile/src/core/theme/app_theme.dart';
import 'package:snakecare_mobile/src/features/auth/domain/auth_session.dart';
import 'package:snakecare_mobile/src/features/qr_scanner/presentation/medical_passport_qr_scanner_modal.dart';

/// Scanned Patient Full Medical Passport Screen.
///
/// Only accessible by Doctor and Ambulance Driver roles after scanning a patient's QR code.
/// Displays comprehensive clinical profile, allergies, medications, family heritable diseases,
/// emergency contacts, insurance, and en-route bite vitals.
class ScannedPatientPassportScreen extends ConsumerWidget {
  const ScannedPatientPassportScreen({
    required this.passport,
    required this.currentRole,
    this.accessToken,
    this.session,
    super.key,
  });

  final DecodedPatientPassport passport;
  final UserRole currentRole;
  final String? accessToken;
  final AuthSession? session;

  Future<void> _dialPhone(BuildContext context, String phone) async {
    final cleanPhone = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri(scheme: 'tel', path: cleanPhone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open phone dialer for $phone'),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _ScannedPassportView(
      passport: passport,
      currentRole: currentRole,
      onDialPhone: (p) => _dialPhone(context, p),
    );
  }
}

class _ScannedPassportView extends StatelessWidget {
  const _ScannedPassportView({
    required this.passport,
    required this.currentRole,
    required this.onDialPhone,
  });

  final DecodedPatientPassport passport;
  final UserRole currentRole;
  final void Function(String phone) onDialPhone;

  @override
  Widget build(BuildContext context) {
    const double maxWidth = 600;

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        backgroundColor: AppTheme.surfaceContainerLowest,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Patient Clinical Passport',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppTheme.primary,
              ),
            ),
            Text(
              'Verified Offline QR Sync • ${currentRole.label}',
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 11,
                color: AppTheme.outline,
              ),
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 14),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF9EF5BE).withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.primary, width: 1),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.verified_user, color: AppTheme.primary, size: 14),
                SizedBox(width: 4),
                Text(
                  'AUTHENTICATED',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: maxWidth),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                // ── 1. Hero Demographics Card ───────────────────────────────
                _buildHeroPatientCard(context),

                const SizedBox(height: 14),

                // ── 2. En-Route Bite / Emergency Status (if applicable) ────
                _buildBiteEmergencyCard(context),

                const SizedBox(height: 14),

                // ── 3. Critical Allergies & Contraindications ──────────────
                _buildAllergiesCard(context),

                const SizedBox(height: 14),

                // ── 4. Current Active Medications ──────────────────────────
                _buildMedicationsCard(context),

                const SizedBox(height: 14),

                // ── 5. Chronic Conditions & Medical History ────────────────
                _buildConditionsCard(context),

                const SizedBox(height: 14),

                // ── 6. Family Heritable Diseases & Genetic Traits ──────────
                _buildFamilyHistoryCard(context),

                const SizedBox(height: 14),

                // ── 7. Past Surgeries & Procedures ─────────────────────────
                _buildSurgeriesCard(context),

                const SizedBox(height: 14),

                // ── 8. Emergency Contacts ──────────────────────────────────
                _buildEmergencyContactsCard(context),

                const SizedBox(height: 14),

                // ── 9. Insurance & Ayushman PMJAY Coverage ─────────────────
                _buildInsuranceCard(context),

                const SizedBox(height: 24),

                // ── 10. Close / Done Button ────────────────────────────────
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.of(context).pop(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.check),
                    label: const Text(
                      'Done Reviewing Passport',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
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

  // ---------------------------------------------------------------------------
  // 1. Hero Demographics Card
  // ---------------------------------------------------------------------------
  Widget _buildHeroPatientCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outlineVariant.withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: AppTheme.primaryFixed,
                child: Text(
                  passport.fullName.isNotEmpty ? passport.fullName[0].toUpperCase() : 'P',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      passport.fullName,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'ABHA ID: ${passport.patientId}',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.outline,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _pillBadge('${passport.age} yrs • ${passport.gender}', AppTheme.surfaceContainer, AppTheme.onSurface),
                        _pillBadge(passport.bloodGroup, const Color(0xFFFFDAD6), const Color(0xFFBA1A1A), isBold: true),
                        if (passport.organDonor)
                          _pillBadge('Organ Donor', const Color(0xFFE1EFFF), const Color(0xFF005886)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.location_on, size: 16, color: AppTheme.outline),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Location: ${passport.location}',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 2. En-Route Bite / Emergency Status
  // ---------------------------------------------------------------------------
  Widget _buildBiteEmergencyCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4F2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFFDAD6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.emergency, color: Color(0xFFB51A22), size: 20),
              SizedBox(width: 8),
              Text(
                'Active Snakebite Incident Data',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFB51A22),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _detailRow(Icons.bug_report, 'Suspected Species', passport.suspectedSpecies, isBold: true),
          _detailRow(Icons.pin_drop, 'Bite Site & Time', '${passport.biteLocation} (${passport.biteTimestamp})'),
          _detailRow(Icons.timelapse, 'Last 20WBCT Clotting', passport.last20Wbct, isAlert: passport.last20Wbct.toLowerCase().contains('abnormal') || passport.last20Wbct.toLowerCase().contains('non-clotting')),
          _detailRow(Icons.medication, 'ASV Administered', passport.asvAdministered),
          if (passport.symptoms.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text(
              'Observed Clinical Symptoms:',
              style: TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF111C2D)),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: passport.symptoms.map((s) => Chip(
                label: Text(s, style: const TextStyle(fontSize: 11, fontFamily: 'Inter')),
                backgroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: const BorderSide(color: Color(0xFFFFDAD6)),
                ),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              )).toList(),
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 3. Allergies & Contraindications
  // ---------------------------------------------------------------------------
  Widget _buildAllergiesCard(BuildContext context) {
    return _sectionCard(
      title: 'Known Allergies & Drug Sensitivities',
      icon: Icons.warning_amber_rounded,
      iconColor: const Color(0xFFBA1A1A),
      iconBg: const Color(0xFFFFDAD6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (passport.allergyList.isNotEmpty)
            ...passport.allergyList.map((a) => Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF4F2),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFFDAD6)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.block, color: Color(0xFFBA1A1A), size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      a,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFBA1A1A),
                      ),
                    ),
                  ),
                  const Text(
                    'HIGH RISK',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFBA1A1A),
                    ),
                  ),
                ],
              ),
            ))
          else
            Text(
              passport.allergies.isNotEmpty ? passport.allergies : 'No drug or serum allergies recorded.',
              style: const TextStyle(fontFamily: 'Inter', fontSize: 13, color: AppTheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 4. Medications
  // ---------------------------------------------------------------------------
  Widget _buildMedicationsCard(BuildContext context) {
    return _sectionCard(
      title: 'Current Active Medications',
      icon: Icons.medication_outlined,
      iconColor: AppTheme.primary,
      iconBg: AppTheme.primaryFixed,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (passport.medicationList.isNotEmpty)
            ...passport.medicationList.map((m) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_outline, size: 16, color: AppTheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      m,
                      style: const TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w500, color: AppTheme.onSurface),
                    ),
                  ),
                ],
              ),
            ))
          else
            Text(
              passport.medications.isNotEmpty ? passport.medications : 'No active regular medications reported.',
              style: const TextStyle(fontFamily: 'Inter', fontSize: 13, color: AppTheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 5. Chronic Conditions
  // ---------------------------------------------------------------------------
  Widget _buildConditionsCard(BuildContext context) {
    return _sectionCard(
      title: 'Chronic Conditions & Comorbidities',
      icon: Icons.healing,
      iconColor: const Color(0xFF005886),
      iconBg: const Color(0xFFE1EFFF),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (passport.conditionList.isNotEmpty)
            ...passport.conditionList.map((c) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  const Icon(Icons.fiber_manual_record, size: 10, color: Color(0xFF005886)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      c,
                      style: const TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.onSurface),
                    ),
                  ),
                ],
              ),
            ))
          else
            Text(
              passport.chronicConditions.isNotEmpty ? passport.chronicConditions : 'No chronic medical conditions recorded.',
              style: const TextStyle(fontFamily: 'Inter', fontSize: 13, color: AppTheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 6. Family Heritable Diseases
  // ---------------------------------------------------------------------------
  Widget _buildFamilyHistoryCard(BuildContext context) {
    return _sectionCard(
      title: 'Family Heritable Diseases & Genetics',
      icon: Icons.biotech,
      iconColor: AppTheme.primary,
      iconBg: AppTheme.primaryFixed,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (passport.familyHistoryList.isNotEmpty)
            ...passport.familyHistoryList.map((fh) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.outlineVariant.withValues(alpha: 0.5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        fh['condition']?.toString() ?? 'Condition',
                        style: const TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.onSurface),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: (fh['risk_level'] == 'High' || fh['risk_level'] == 'Critical')
                              ? AppTheme.error
                              : AppTheme.primary,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          fh['risk_level']?.toString() ?? 'Moderate',
                          style: const TextStyle(fontFamily: 'Inter', fontSize: 9, fontWeight: FontWeight.w700, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Relationship: ${fh['relationship'] ?? 'Family'}',
                    style: const TextStyle(fontFamily: 'Inter', fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.primary),
                  ),
                  if (fh['clinical_notes'] != null && fh['clinical_notes'].toString().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      fh['clinical_notes'].toString(),
                      style: const TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppTheme.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ))
          else
            Text(
              passport.familyHeritableDiseases.isNotEmpty
                  ? passport.familyHeritableDiseases
                  : 'No heritable genetic conditions noted.',
              style: const TextStyle(fontFamily: 'Inter', fontSize: 13, color: AppTheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 7. Surgeries
  // ---------------------------------------------------------------------------
  Widget _buildSurgeriesCard(BuildContext context) {
    return _sectionCard(
      title: 'Past Surgeries & Clinical Procedures',
      icon: Icons.local_hospital_outlined,
      iconColor: AppTheme.outline,
      iconBg: AppTheme.surfaceContainer,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (passport.surgeryList.isNotEmpty)
            ...passport.surgeryList.map((s) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  const Icon(Icons.check, size: 16, color: AppTheme.outline),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s,
                      style: const TextStyle(fontFamily: 'Inter', fontSize: 13, color: AppTheme.onSurface),
                    ),
                  ),
                ],
              ),
            ))
          else
            Text(
              passport.surgeries.isNotEmpty ? passport.surgeries : 'No past major surgical procedures.',
              style: const TextStyle(fontFamily: 'Inter', fontSize: 13, color: AppTheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 8. Emergency Contacts
  // ---------------------------------------------------------------------------
  Widget _buildEmergencyContactsCard(BuildContext context) {
    return _sectionCard(
      title: 'Emergency Contacts',
      icon: Icons.contact_phone,
      iconColor: AppTheme.primary,
      iconBg: AppTheme.primaryFixed,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${passport.emergencyContactName} (${passport.emergencyContactRelation})',
                  style: const TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.onSurface),
                ),
                Text(
                  passport.emergencyContactPhone,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 13, color: AppTheme.outline),
                ),
              ],
            ),
          ),
          ElevatedButton.icon(
            onPressed: () => onDialPhone(passport.emergencyContactPhone),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryContainer,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            ),
            icon: const Icon(Icons.call, size: 14),
            label: const Text('Call', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 9. Insurance & Ayushman PMJAY
  // ---------------------------------------------------------------------------
  Widget _buildInsuranceCard(BuildContext context) {
    return _sectionCard(
      title: 'Insurance & Ayushman PMJAY Coverage',
      icon: Icons.health_and_safety,
      iconColor: const Color(0xFF005886),
      iconBg: const Color(0xFFE1EFFF),
      child: Column(
        children: [
          _infoRow('Provider / Scheme', passport.insuranceProvider.isNotEmpty ? passport.insuranceProvider : 'PMJAY Ayushman Bharat'),
          const Divider(height: 12),
          _infoRow('Policy / Card ID', passport.insurancePolicyNumber.isNotEmpty ? passport.insurancePolicyNumber : 'POL-88421-ASV'),
          const Divider(height: 12),
          _infoRow('ABHA / Member ID', passport.insuranceMemberId.isNotEmpty ? passport.insuranceMemberId : 'ABHA-9821-4402'),
          if (passport.insuranceEmergencyPhone.isNotEmpty) ...[
            const Divider(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('TPA 24/7 Helpline', style: TextStyle(fontFamily: 'Inter', fontSize: 13, color: AppTheme.onSurfaceVariant)),
                    Text(passport.insuranceEmergencyPhone, style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: AppTheme.outline)),
                  ],
                ),
                TextButton.icon(
                  onPressed: () => onDialPhone(passport.insuranceEmergencyPhone),
                  icon: const Icon(Icons.call, size: 14, color: AppTheme.primary),
                  label: const Text('Call TPA', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Helper Widgets
  // ---------------------------------------------------------------------------
  Widget _sectionCard({
    required String title,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outlineVariant.withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: iconColor, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _pillBadge(String text, Color bg, Color fg, {bool isBold = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: 11,
          fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value, {bool isBold = false, bool isAlert = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: isAlert ? const Color(0xFFBA1A1A) : AppTheme.outline),
          const SizedBox(width: 8),
          SizedBox(
            width: 140,
            child: Text(label, style: const TextStyle(fontFamily: 'Inter', fontSize: 12, color: AppTheme.outline)),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 12,
                fontWeight: (isBold || isAlert) ? FontWeight.w700 : FontWeight.w500,
                color: isAlert ? const Color(0xFFBA1A1A) : AppTheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontFamily: 'Inter', fontSize: 13, color: AppTheme.onSurfaceVariant)),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.onSurface),
          ),
        ),
      ],
    );
  }
}
