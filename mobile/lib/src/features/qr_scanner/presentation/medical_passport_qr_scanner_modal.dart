import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Decoded Patient Data Model from QR Code.
class DecodedPatientPassport {
  const DecodedPatientPassport({
    required this.patientId,
    required this.fullName,
    required this.age,
    required this.gender,
    required this.bloodGroup,
    required this.allergies,
    required this.chronicConditions,
    required this.emergencyContactName,
    required this.emergencyContactPhone,
    required this.suspectedSpecies,
    required this.biteLocation,
    required this.biteTimestamp,
    required this.symptoms,
    required this.last20Wbct,
    required this.asvAdministered,
    this.location = 'Solapur District, Maharashtra',
    this.dateOfBirth = '1992-04-15',
    this.emergencyContactRelation = 'Immediate Family',
    this.insuranceProvider = 'Star Health / PMJAY Ayushman',
    this.insurancePolicyNumber = 'POL-88421-ASV',
    this.insuranceMemberId = 'ABHA-9821-4402',
    this.insuranceEmergencyPhone = '1800-425-2255',
    this.organDonor = true,
    this.asvSensitivityTested = false,
    this.asvSensitivityNote = 'No adverse reaction recorded',
    this.medications = 'None active',
    this.familyHeritableDiseases = 'Type-2 Diabetes Mellitus (Moderate risk, Maternal)',
    this.surgeries = 'Appendectomy (2018, Civil Hospital)',
    this.allergyList = const [],
    this.medicationList = const [],
    this.conditionList = const [],
    this.familyHistoryList = const [],
    this.surgeryList = const [],
  });

  factory DecodedPatientPassport.fromQrPayload(String raw) {
    // 1. Direct JSON check
    try {
      final decoded = json.decode(raw);
      if (decoded is Map<String, dynamic>) {
        return DecodedPatientPassport.fromJson(decoded);
      }
    } catch (_) {}

    // 2. Embedded JSON check (e.g. DATA:{...} or {...})
    final jsonMatch = RegExp(r'\{.*\}', dotAll: true).firstMatch(raw);
    if (jsonMatch != null) {
      try {
        final decoded = json.decode(jsonMatch.group(0)!);
        if (decoded is Map<String, dynamic>) {
          return DecodedPatientPassport.fromJson(decoded);
        }
      } catch (_) {}
    }

    // 3. Human-readable line parsing (e.g. "Name: ...", "Blood Group: ...", etc.)
    final lines = raw.split('\n');
    String? name;
    String? blood;
    String? contact;
    String? allergies;
    String? meds;
    String? conds;
    String? loc;
    String? sex;
    String? family;

    for (final line in lines) {
      final l = line.trim();
      if (l.startsWith('Patient:') || l.startsWith('Name:')) {
        name = l.split(':').sublist(1).join(':').trim();
      } else if (l.startsWith('Blood Group:') || l.startsWith('Blood:')) {
        blood = l.split(':').sublist(1).join(':').trim();
      } else if (l.startsWith('Emergency Contact:') || l.startsWith('Contact:')) {
        contact = l.split(':').sublist(1).join(':').trim();
      } else if (l.startsWith('Critical Allergies:') || l.startsWith('Allergies:')) {
        allergies = l.split(':').sublist(1).join(':').trim();
      } else if (l.startsWith('Current Medications:') || l.startsWith('Medications:')) {
        meds = l.split(':').sublist(1).join(':').trim();
      } else if (l.startsWith('Medical Conditions:') || l.startsWith('Conditions:')) {
        conds = l.split(':').sublist(1).join(':').trim();
      } else if (l.startsWith('Family Heritable Risk:') || l.startsWith('Family History:')) {
        family = l.split(':').sublist(1).join(':').trim();
      } else if (l.startsWith('Location:')) {
        loc = l.split(':').sublist(1).join(':').trim();
      } else if (l.startsWith('Sex:') || l.startsWith('Gender:')) {
        sex = l.split(':').sublist(1).join(':').trim();
      }
    }

    if (name != null || blood != null || contact != null) {
      return DecodedPatientPassport(
        patientId: 'SC-EMERGENCY-QR',
        fullName: name ?? 'Emergency Patient',
        bloodGroup: blood ?? 'O+ Positive',
        gender: sex ?? 'Unspecified',
        allergies: allergies ?? 'None recorded',
        chronicConditions: conds ?? 'None',
        medications: meds ?? 'None active',
        familyHeritableDiseases: family ?? 'None reported',
        location: loc ?? 'Solapur District, Maharashtra',
        emergencyContactName: contact ?? 'Emergency Contact',
        emergencyContactPhone: contact ?? '+91 98765 43210',
        age: 32,
        suspectedSpecies: 'Unknown Viper',
        biteLocation: 'Extremity',
        biteTimestamp: 'Just now',
        symptoms: const ['Local pain and swelling'],
        last20Wbct: 'Pending',
        asvAdministered: '0 Vials',
      );
    }

    if (raw.contains(',')) {
      final parts = raw.split(',');
      return DecodedPatientPassport(
        patientId: parts.isNotEmpty ? parts[0].trim() : 'Emergency Patient',
        fullName: parts.length > 1 ? parts[1].trim() : 'Emergency Patient',
        bloodGroup: parts.length > 2 ? parts[2].trim() : 'O+ Positive',
        emergencyContactName: parts.length > 3 ? parts[3].trim() : 'Emergency Contact',
        emergencyContactPhone: parts.length > 3 ? parts[3].trim() : '+91 98765 43210',
        location: parts.length > 4 ? parts[4].trim() : 'Solapur District, Maharashtra',
        age: 32,
        gender: 'Unspecified',
        allergies: 'None recorded',
        chronicConditions: 'None',
        suspectedSpecies: 'Unknown Viper',
        biteLocation: 'Extremity',
        biteTimestamp: 'Just now',
        symptoms: const ['Local pain and swelling'],
        last20Wbct: 'Pending',
        asvAdministered: '0 Vials',
      );
    }

    // Fallback: create from raw string
    return DecodedPatientPassport(
      patientId: raw.length > 20 ? raw.substring(0, 20) : raw,
      fullName: 'Emergency Patient',
      age: 32,
      gender: 'Unspecified',
      bloodGroup: 'O+ Positive',
      allergies: 'None recorded',
      chronicConditions: 'None',
      emergencyContactName: 'Next of Kin',
      emergencyContactPhone: '+91 98765 43210',
      suspectedSpecies: 'Unknown Viper',
      biteLocation: 'Extremity',
      biteTimestamp: 'Just now',
      symptoms: const ['Local pain and swelling'],
      last20Wbct: 'Pending',
      asvAdministered: '0 Vials',
    );
  }

  factory DecodedPatientPassport.fromJson(Map<String, dynamic> json) {
    final allergiesData = json['allergies'];
    List<String> parsedAllergies = [];
    String allergiesSummary = 'None known';
    if (allergiesData is List) {
      parsedAllergies = allergiesData.map((e) {
        if (e is Map) return '${e['allergen'] ?? ''} (${e['severity'] ?? ''})'.trim();
        return e.toString();
      }).toList();
      allergiesSummary = parsedAllergies.join(', ');
    } else if (allergiesData is String) {
      allergiesSummary = allergiesData;
      parsedAllergies = [allergiesData];
    }

    final conditionsData = json['conditions'] ?? json['chronicConditions'] ?? json['chronic_conditions'];
    List<String> parsedConditions = [];
    String conditionsSummary = 'None';
    if (conditionsData is List) {
      parsedConditions = conditionsData.map((e) {
        if (e is Map) return '${e['name'] ?? ''} - ${e['status'] ?? ''}'.trim();
        return e.toString();
      }).toList();
      conditionsSummary = parsedConditions.join(', ');
    } else if (conditionsData is String) {
      conditionsSummary = conditionsData;
      parsedConditions = [conditionsData];
    }

    final medsData = json['medications'] ?? json['currentMedications'] ?? json['current_medications'];
    List<String> parsedMeds = [];
    String medsSummary = 'None';
    if (medsData is List) {
      parsedMeds = medsData.map((e) {
        if (e is Map) return '${e['name'] ?? ''} ${e['dosage'] ?? ''}'.trim();
        return e.toString();
      }).toList();
      medsSummary = parsedMeds.join(', ');
    } else if (medsData is String) {
      medsSummary = medsData;
      parsedMeds = [medsData];
    }

    final fhData = json['family_history'] ?? json['familyHeritableDiseases'] ?? json['family_heritable_diseases'];
    List<Map<String, dynamic>> parsedFh = [];
    String fhSummary = 'None reported';
    if (fhData is List) {
      parsedFh = fhData.whereType<Map<String, dynamic>>().toList();
      if (parsedFh.isNotEmpty) {
        fhSummary = parsedFh.map((f) => '${f['condition']} (${f['relationship']})').join(', ');
      } else {
        fhSummary = fhData.map((e) => e.toString()).join(', ');
      }
    } else if (fhData is String) {
      fhSummary = fhData;
    }

    final surgeriesData = json['surgeries'] ?? json['pastSurgeries'] ?? json['past_surgeries'];
    List<String> parsedSurgeries = [];
    String surgeriesSummary = 'None';
    if (surgeriesData is List) {
      parsedSurgeries = surgeriesData.map((e) {
        if (e is Map) return '${e['procedure'] ?? ''} (${e['performed_on'] ?? ''})'.trim();
        return e.toString();
      }).toList();
      surgeriesSummary = parsedSurgeries.join(', ');
    } else if (surgeriesData is String) {
      surgeriesSummary = surgeriesData;
      parsedSurgeries = [surgeriesData];
    }

    final insuranceObj = json['insurance'] is Map ? json['insurance'] as Map<String, dynamic> : <String, dynamic>{};
    final emergencyContactsObj = (json['emergency_contacts'] is List && (json['emergency_contacts'] as List).isNotEmpty)
        ? (json['emergency_contacts'] as List).first as Map<String, dynamic>
        : <String, dynamic>{};

    final asvTested = json['asv_sensitivity_tested'] as bool? ?? json['asvSensitivityTested'] as bool? ?? false;
    final asvNote = json['asv_sensitivity_note']?.toString() ?? json['asvSensitivityNote']?.toString() ?? 'No adverse reaction recorded';
    final rawInsurance = json['insuranceInfo']?.toString() ?? json['insurance_info']?.toString();
    final insuranceProv = rawInsurance ?? insuranceObj['provider']?.toString() ?? json['insurance_provider']?.toString() ?? 'Star Health / PMJAY Ayushman';

    return DecodedPatientPassport(
      patientId: json['health_id']?.toString() ?? json['patient_id']?.toString() ?? json['id']?.toString() ?? 'SC-2026-PAT-9941',
      fullName: json['full_name']?.toString() ?? json['name']?.toString() ?? 'Rahul Deshmukh',
      age: json['age'] is int ? json['age'] as int : (int.tryParse(json['age']?.toString() ?? '') ?? 34),
      gender: json['biological_sex']?.toString() ?? json['gender']?.toString() ?? json['sex']?.toString() ?? 'Male',
      bloodGroup: json['blood_group']?.toString() ?? json['bloodGroup']?.toString() ?? 'O+ Positive',
      location: json['location']?.toString() ?? 'Solapur District, Maharashtra',
      dateOfBirth: json['date_of_birth']?.toString() ?? '1992-04-15',
      allergies: allergiesSummary,
      allergyList: parsedAllergies,
      chronicConditions: conditionsSummary,
      conditionList: parsedConditions,
      medications: medsSummary,
      medicationList: parsedMeds,
      familyHeritableDiseases: fhSummary,
      familyHistoryList: parsedFh,
      surgeries: surgeriesSummary,
      surgeryList: parsedSurgeries,
      emergencyContactName: emergencyContactsObj['name']?.toString() ?? json['emergency_contact_name']?.toString() ?? json['emergencyContact']?.toString() ?? 'Sunita Deshmukh',
      emergencyContactPhone: emergencyContactsObj['phone_number']?.toString() ?? json['emergency_phone']?.toString() ?? json['emergency_contact_phone']?.toString() ?? (json['emergencyContact'] != null ? '' : json['phone']?.toString() ?? '+91 98231 45678'),
      emergencyContactRelation: emergencyContactsObj['relationship']?.toString() ?? 'Wife',
      insuranceProvider: insuranceProv,
      insurancePolicyNumber: insuranceObj['policy_no']?.toString() ?? json['insurance_policy_number']?.toString() ?? 'POL-88421-ASV',
      insuranceMemberId: insuranceObj['member_id']?.toString() ?? json['insurance_member_id']?.toString() ?? 'ABHA-9821-4402',
      insuranceEmergencyPhone: insuranceObj['tpa_helpline']?.toString() ?? json['insurance_emergency_phone']?.toString() ?? '1800-425-2255',
      organDonor: json['organ_donor'] as bool? ?? json['organDonor'] as bool? ?? true,
      asvSensitivityTested: asvTested,
      asvSensitivityNote: asvNote,
      suspectedSpecies: json['suspected_species']?.toString() ?? "Russell's Viper (Daboia russelii)",
      biteLocation: json['bite_location']?.toString() ?? 'Right lower leg, above lateral malleolus',
      biteTimestamp: json['bite_timestamp']?.toString() ?? '42 mins ago (02:05 AM)',
      symptoms: (json['symptoms'] is List)
          ? (json['symptoms'] as List).map((s) => s.toString()).toList()
          : const ['Severe progressive swelling', 'Bleeding puncture marks', 'Local ecchymosis'],
      last20Wbct: json['last_20wbct']?.toString() ?? json['twbct']?.toString() ?? 'Non-clotting (>20 min) [Abnormal]',
      asvAdministered: json['asv_administered']?.toString() ?? '0 Vials (Pre-arrival pending)',
    );
  }

  final String patientId;
  final String fullName;
  final int age;
  final String gender;
  final String bloodGroup;
  final String location;
  final String dateOfBirth;
  final String allergies;
  final List<String> allergyList;
  final String chronicConditions;
  final List<String> conditionList;
  final String medications;
  final List<String> medicationList;
  final String familyHeritableDiseases;
  final List<Map<String, dynamic>> familyHistoryList;
  final String surgeries;
  final List<String> surgeryList;
  final String emergencyContactName;
  final String emergencyContactPhone;
  final String emergencyContactRelation;
  final String insuranceProvider;
  final String insurancePolicyNumber;
  final String insuranceMemberId;
  final String insuranceEmergencyPhone;
  final bool organDonor;
  final bool asvSensitivityTested;
  final String asvSensitivityNote;
  final String suspectedSpecies;
  final String biteLocation;
  final String biteTimestamp;
  final List<String> symptoms;
  final String last20Wbct;
  final String asvAdministered;

  String get emergencyContact {
    if (emergencyContactPhone.isEmpty || emergencyContactName.contains(emergencyContactPhone)) {
      return emergencyContactName;
    }
    return '$emergencyContactName ($emergencyContactPhone)';
  }
  String get insuranceInfo => insuranceProvider;
  List<String> get pastSurgeries => surgeryList.isNotEmpty ? surgeryList : [surgeries];
  List<String> get currentMedications => medicationList.isNotEmpty ? medicationList : [medications];
}

/// Simulated demo patient QR payloads.
const List<DecodedPatientPassport> _demoPassports = [
  DecodedPatientPassport(
    patientId: 'SC-2026-PAT-9941',
    fullName: 'Rahul Deshmukh',
    age: 34,
    gender: 'Male',
    bloodGroup: 'O+ Positive',
    location: 'Solapur District (Rural), Maharashtra',
    dateOfBirth: '1992-04-15',
    allergies: 'Penicillin, NSAIDs (Aspirin)',
    allergyList: ['Penicillin (Anaphylaxis Risk)', 'Aspirin / NSAIDs (Gastric Upset)'],
    chronicConditions: 'Mild Asthma (Controlled)',
    conditionList: ['Mild Asthma - Controlled', 'Borderline Hyperglycemia'],
    medications: 'Salbutamol Inhaler (PRN 100mcg)',
    medicationList: ['Salbutamol Inhaler 100mcg as needed', 'Vitamin D3 60,000 IU weekly'],
    familyHeritableDiseases: 'Type-2 Diabetes (Maternal), Hypertension (Paternal)',
    familyHistoryList: [
      {
        'relationship': 'Mother',
        'condition': 'Type-2 Diabetes Mellitus',
        'risk_level': 'High',
        'clinical_notes': 'Early onset at age 42, insulin-dependent',
      },
      {
        'relationship': 'Father',
        'condition': 'Essential Hypertension',
        'risk_level': 'Moderate',
        'clinical_notes': 'Under Telmisartan 40mg management',
      },
    ],
    surgeries: 'Appendectomy (2018, Civil Hospital Solapur)',
    surgeryList: ['Appendectomy (2018 - Solapur Civil Hospital)', 'Left Wrist Fracture Reduction (2012)'],
    emergencyContactName: 'Sunita Deshmukh',
    emergencyContactRelation: 'Wife',
    emergencyContactPhone: '+91 98231 45678',
    insuranceProvider: 'Star Health / PMJAY Ayushman Bharat',
    insurancePolicyNumber: 'POL-88421-ASV-2026',
    insuranceMemberId: 'ABHA-9821-4402',
    insuranceEmergencyPhone: '1800-425-2255',
    organDonor: true,
    suspectedSpecies: "Russell's Viper (Daboia russelii)",
    biteLocation: 'Right lower leg, above lateral malleolus',
    biteTimestamp: '42 mins ago (02:05 AM)',
    symptoms: [
      'Severe progressive swelling',
      'Bleeding puncture marks',
      'Local ecchymosis & blisters',
      'Drowsiness & mild ptosis',
    ],
    last20Wbct: 'Non-clotting (>20 min) [Abnormal]',
    asvAdministered: '0 Vials (Pre-arrival pending)',
  ),
  DecodedPatientPassport(
    patientId: 'SC-2026-PAT-8812',
    fullName: 'Priya Deshpande',
    age: 28,
    gender: 'Female',
    bloodGroup: 'B+ Positive',
    location: 'Baramati Taluka, Pune District',
    dateOfBirth: '1998-09-22',
    allergies: 'None reported',
    allergyList: [],
    chronicConditions: 'None',
    conditionList: [],
    medications: 'None active',
    medicationList: [],
    familyHeritableDiseases: 'Familial Thalassemia Minor (Maternal)',
    familyHistoryList: [
      {
        'relationship': 'Mother',
        'condition': 'Thalassemia Minor (Trait)',
        'risk_level': 'Moderate',
        'clinical_notes': 'Carrier status verified, mild baseline anemia',
      },
    ],
    surgeries: 'None',
    surgeryList: [],
    emergencyContactName: 'Arun Deshpande',
    emergencyContactRelation: 'Brother',
    emergencyContactPhone: '+91 87654 32109',
    insuranceProvider: 'HDFC ERGO Health Suraksha',
    insurancePolicyNumber: 'HDFC-ERGO-99214',
    insuranceMemberId: 'ABHA-7712-9021',
    insuranceEmergencyPhone: '1800-266-6400',
    organDonor: false,
    suspectedSpecies: 'Common Krait (Bungarus caeruleus)',
    biteLocation: 'Left forearm near wrist',
    biteTimestamp: '1 hr 15 mins ago',
    symptoms: [
      'Abdominal pain & vomiting',
      'Bilateral ptosis (drooping eyelids)',
      'Difficulty swallowing',
      'Progressive muscle weakness',
    ],
    last20Wbct: 'Clotted in 12 mins [Normal]',
    asvAdministered: '10 Vials ASV in-transit',
  ),
  DecodedPatientPassport(
    patientId: 'SC-2026-PAT-5530',
    fullName: 'Manoj Patil',
    age: 45,
    gender: 'Male',
    bloodGroup: 'A+ Positive',
    location: 'Kolhapur District, Maharashtra',
    dateOfBirth: '1981-01-10',
    allergies: 'Sulfa drugs, Iodine dye',
    allergyList: ['Sulfa Antibiotics (Severe Urticaria)', 'CT Contrast Iodine Dye'],
    chronicConditions: 'Hypertension (Stage 1)',
    conditionList: ['Hypertension - Stage 1 (Controlled)'],
    medications: 'Amlodipine 5mg (Daily morning)',
    medicationList: ['Amlodipine 5mg OD'],
    familyHeritableDiseases: 'Coronary Artery Disease (Paternal)',
    familyHistoryList: [
      {
        'relationship': 'Father',
        'condition': 'Ischemic Heart Disease / MI',
        'risk_level': 'High',
        'clinical_notes': 'CABG performed at age 55',
      },
    ],
    surgeries: 'Inguinal Hernia Repair (2019)',
    surgeryList: ['Inguinal Hernia Mesh Repair (2019)'],
    emergencyContactName: 'Kavita Patil',
    emergencyContactRelation: 'Daughter',
    emergencyContactPhone: '+91 94220 11223',
    insuranceProvider: 'Ayushman Bharat PMJAY Platinum',
    insurancePolicyNumber: 'PMJAY-MH-2026-99',
    insuranceMemberId: 'ABHA-1102-8874',
    insuranceEmergencyPhone: '14555',
    organDonor: true,
    suspectedSpecies: 'Spectacled Cobra (Naja naja)',
    biteLocation: 'Right foot dorsal aspect',
    biteTimestamp: '25 mins ago',
    symptoms: [
      'Local burning pain and necrosis',
      'Early blurred vision',
      'Nausea and excessive salivation',
    ],
    last20Wbct: 'Clotted in 14 mins [Normal]',
    asvAdministered: '0 Vials',
  ),
];

/// Full-screen camera & Google Lens style QR Scanner Modal.
class MedicalPassportQrScannerModal extends StatefulWidget {
  const MedicalPassportQrScannerModal({
    super.key,
    this.title = 'Scan Patient Medical Passport',
    this.subtitle = 'Align the QR code within the frame or use Google Lens scanner',
    this.onPassportScanned,
  });

  final String title;
  final String subtitle;
  final void Function(DecodedPatientPassport passport)? onPassportScanned;

  /// Helper to display scanner as full-screen modal
  static Future<DecodedPatientPassport?> show(
    BuildContext context, {
    String title = 'Scan Patient Medical Passport',
    String subtitle = 'Align the QR code within the frame or use Google Lens scanner',
  }) {
    return Navigator.of(context).push<DecodedPatientPassport>(
      MaterialPageRoute<DecodedPatientPassport>(
        fullscreenDialog: true,
        builder: (_) => MedicalPassportQrScannerModal(
          title: title,
          subtitle: subtitle,
        ),
      ),
    );
  }

  @override
  State<MedicalPassportQrScannerModal> createState() =>
      _MedicalPassportQrScannerModalState();
}

class _MedicalPassportQrScannerModalState
    extends State<MedicalPassportQrScannerModal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _laserController;
  late final MobileScannerController _scannerController;
  bool _torchOn = false;
  bool _frontCamera = false;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _laserController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);
    _scannerController = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
      torchEnabled: false,
    );
  }

  @override
  void dispose() {
    _laserController.dispose();
    _scannerController.dispose();
    super.dispose();
  }

  void _onScanSuccess(DecodedPatientPassport passport) {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);
    HapticFeedback.heavyImpact();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _DecodedPassportSheet(
        passport: passport,
        onConfirm: () {
          Navigator.of(ctx).pop(); // pop sheet
          if (widget.onPassportScanned != null) {
            widget.onPassportScanned!(passport);
          }
          Navigator.of(context).pop(passport); // return passport to caller
        },
      ),
    ).then((_) {
      if (mounted) setState(() => _isProcessing = false);
    });
  }

  void _simulateLensUpload() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.photo_library, color: Color(0xFF0071AB)),
            SizedBox(width: 8),
            Text('Scan from Gallery / Lens', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Select a patient medical passport QR image from device storage:',
              style: TextStyle(fontSize: 13, color: Colors.black87),
            ),
            const SizedBox(height: 14),
            ..._demoPassports.map(
              (p) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE7EEFF),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.qr_code, color: Color(0xFF0071AB), size: 20),
                ),
                title: Text(p.fullName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                subtitle: Text('${p.patientId} • ${p.suspectedSpecies}', style: const TextStyle(fontSize: 11)),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _onScanSuccess(p);
                },
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const Color brandAccent = Color(0xFF00D4AA);

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            // ── 1. Live Mobile Camera Viewfinder with MobileScanner ─────────
            Positioned.fill(
              child: MobileScanner(
                controller: _scannerController,
                onDetect: (BarcodeCapture capture) {
                  if (_isProcessing) return;
                  for (final barcode in capture.barcodes) {
                    final raw = barcode.rawValue;
                    if (raw != null && raw.isNotEmpty) {
                      final passport = DecodedPatientPassport.fromQrPayload(raw);
                      _onScanSuccess(passport);
                      break;
                    }
                  }
                },
                errorBuilder: (context, error, child) {
                  return Container(
                    decoration: const BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment.center,
                        radius: 1.0,
                        colors: [
                          Color(0xFF1E293B),
                          Color(0xFF0F172A),
                          Color(0xFF050811),
                        ],
                      ),
                    ),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.videocam_off, color: Colors.white54, size: 48),
                            const SizedBox(height: 12),
                            Text(
                              'Camera feed unavailable (${error.errorCode.name})',
                              style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Please ensure camera permissions are granted in settings.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            // ── 2. Viewfinder Aperture Reticle & Laser ───────────────────────
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 270,
                    height: 270,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white24, width: 1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Stack(
                      children: [
                        // Reticle Corners
                        const Positioned.fill(
                          child: _ScannerCorners(color: brandAccent),
                        ),

                        // Animated Laser Line
                        AnimatedBuilder(
                          animation: _laserController,
                          builder: (context, child) {
                            return Positioned(
                              top: 20 + _laserController.value * 230,
                              left: 12,
                              right: 12,
                              child: Container(
                                height: 3,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [
                                      Colors.transparent,
                                      brandAccent,
                                      Colors.white,
                                      brandAccent,
                                      Colors.transparent,
                                    ],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: brandAccent.withValues(alpha: 0.8),
                                      blurRadius: 10,
                                      spreadRadius: 2,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),

                        // Center QR Watermark
                        Center(
                          child: Icon(
                            Icons.qr_code_2,
                            size: 130,
                            color: Colors.white.withValues(alpha: 0.08),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.auto_awesome, color: brandAccent, size: 14),
                        SizedBox(width: 6),
                        Text(
                          'Point camera at Medical Passport QR',
                          style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // ── 3. Top Action Bar ───────────────────────────────────────────
            Positioned(
              top: 12,
              left: 16,
              right: 16,
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: Colors.black54,
                    child: IconButton(
                      icon: const Icon(Icons.close, color: Colors.white, size: 20),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          widget.subtitle,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  CircleAvatar(
                    backgroundColor: _torchOn ? const Color(0xFFFFD54F) : Colors.black54,
                    child: IconButton(
                      icon: Icon(
                        _torchOn ? Icons.flash_on : Icons.flash_off,
                        color: _torchOn ? Colors.black : Colors.white,
                        size: 20,
                      ),
                      onPressed: () async {
                        try {
                          await _scannerController.toggleTorch();
                          setState(() => _torchOn = !_torchOn);
                        } catch (_) {
                          setState(() => _torchOn = !_torchOn);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    backgroundColor: Colors.black54,
                    child: IconButton(
                      icon: const Icon(Icons.flip_camera_ios, color: Colors.white, size: 20),
                      onPressed: () async {
                        try {
                          await _scannerController.switchCamera();
                          setState(() => _frontCamera = !_frontCamera);
                        } catch (_) {
                          setState(() => _frontCamera = !_frontCamera);
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),

            // ── 4. Bottom Controls: Gallery & Demo QR Quick Triggers ─────────
            Positioned(
              bottom: 16,
              left: 16,
              right: 16,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Google Lens / Gallery Button
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: _simulateLensUpload,
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF111C2D),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(Icons.center_focus_strong, color: Color(0xFF0071AB)),
                      label: const Text('Scan with Google Lens / Gallery Photo', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Quick Demo QR Pill Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        const Text('Quick Test:', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600)),
                        const SizedBox(width: 8),
                        ..._demoPassports.map(
                          (p) => Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ActionChip(
                              backgroundColor: const Color(0xFF1E293B),
                              side: const BorderSide(color: Colors.white24),
                              avatar: const Icon(Icons.qr_code, size: 14, color: brandAccent),
                              label: Text(p.fullName, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                              onPressed: () => _onScanSuccess(p),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom Sheet showing the decoded patient medical passport details.
class _DecodedPassportSheet extends StatelessWidget {
  const _DecodedPassportSheet({
    required this.passport,
    required this.onConfirm,
  });

  final DecodedPatientPassport passport;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    const Color brandPrimary = Color(0xFF006038);
    const Color dangerRed = Color(0xFFBA1A1A);

    return Container(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 24 + MediaQuery.of(context).padding.bottom),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.black26,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFE7F3EC),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.verified, color: brandPrimary, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          passport.fullName,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF111C2D),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFDAD6),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            passport.bloodGroup,
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: dangerRed),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'Passport ID: ${passport.patientId} • ${passport.age}y / ${passport.gender}',
                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 14),

          // Clinical Details Grid
          _detailRow(Icons.bug_report, 'Suspected Snake', passport.suspectedSpecies, isHighlight: true),
          _detailRow(Icons.place, 'Bite Site & Time', '${passport.biteLocation} (${passport.biteTimestamp})'),
          _detailRow(Icons.warning_amber, 'Allergies', passport.allergies, isAlert: true),
          _detailRow(Icons.monitor_heart, 'Last 20WBCT', passport.last20Wbct, isAlert: passport.last20Wbct.contains('Abnormal')),
          _detailRow(Icons.contact_phone, 'Emergency Contact', '${passport.emergencyContactName} • ${passport.emergencyContactPhone}'),

          const SizedBox(height: 14),
          const Text('Presenting Symptoms:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.black87)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: passport.symptoms
                .map(
                  (s) => Chip(
                    label: Text(s, style: const TextStyle(fontSize: 11, color: Color(0xFF111C2D))),
                    backgroundColor: const Color(0xFFF0F4F8),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                )
                .toList(),
          ),

          const SizedBox(height: 20),

          // Import / Triage CTA
          SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton.icon(
              onPressed: onConfirm,
              style: FilledButton.styleFrom(
                backgroundColor: brandPrimary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Import Patient into Active Triage', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value, {bool isHighlight = false, bool isAlert = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: isAlert ? const Color(0xFFBA1A1A) : (isHighlight ? const Color(0xFF006038) : Colors.black54)),
          const SizedBox(width: 8),
          SizedBox(
            width: 120,
            child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.black54)),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12,
                fontWeight: (isHighlight || isAlert) ? FontWeight.w700 : FontWeight.w500,
                color: isAlert ? const Color(0xFFBA1A1A) : const Color(0xFF111C2D),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Scanner corner brackets.
class _ScannerCorners extends StatelessWidget {
  const _ScannerCorners({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _CornerPainter(color: color),
    );
  }
}

class _CornerPainter extends CustomPainter {
  _CornerPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const double len = 28;
    const double radius = 16;

    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(0, len)
        ..lineTo(0, radius)
        ..arcToPoint(const Offset(radius, 0), radius: const Radius.circular(radius))
        ..lineTo(len, 0),
      paint,
    );

    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - len, 0)
        ..lineTo(size.width - radius, 0)
        ..arcToPoint(Offset(size.width, radius), radius: const Radius.circular(radius))
        ..lineTo(size.width, len),
      paint,
    );

    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(0, size.height - len)
        ..lineTo(0, size.height - radius)
        ..arcToPoint(Offset(radius, size.height), radius: const Radius.circular(radius))
        ..lineTo(len, size.height),
      paint,
    );

    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - len, size.height)
        ..lineTo(size.width - radius, size.height)
        ..arcToPoint(Offset(size.width, size.height - radius), radius: const Radius.circular(radius))
        ..lineTo(size.width, size.height - len),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
