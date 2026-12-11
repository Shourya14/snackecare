import 'dart:convert';

/// Represents a pre-configured or user-defined Quick SOS message template.
class SosTemplate {
  const SosTemplate({
    required this.id,
    required this.title,
    required this.messageText,
    required this.footerNote,
    this.categoryTag,
    this.iconName = 'emergency',
    this.isCustom = false,
    this.createdAt,
  });

  final String id;
  final String title;
  final String messageText;
  final String footerNote;
  final String? categoryTag;
  final String iconName;
  final bool isCustom;
  final DateTime? createdAt;

  SosTemplate copyWith({
    String? id,
    String? title,
    String? messageText,
    String? footerNote,
    String? categoryTag,
    String? iconName,
    bool? isCustom,
    DateTime? createdAt,
  }) {
    return SosTemplate(
      id: id ?? this.id,
      title: title ?? this.title,
      messageText: messageText ?? this.messageText,
      footerNote: footerNote ?? this.footerNote,
      categoryTag: categoryTag ?? this.categoryTag,
      iconName: iconName ?? this.iconName,
      isCustom: isCustom ?? this.isCustom,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'messageText': messageText,
      'footerNote': footerNote,
      'categoryTag': categoryTag,
      'iconName': iconName,
      'isCustom': isCustom,
      'createdAt': createdAt?.toIso8601String(),
    };
  }

  factory SosTemplate.fromMap(Map<String, dynamic> map) {
    return SosTemplate(
      id: map['id'] as String? ?? 'default',
      title: map['title'] as String? ?? 'Emergency SOS',
      messageText: map['messageText'] as String? ?? '',
      footerNote: map['footerNote'] as String? ?? '',
      categoryTag: map['categoryTag'] as String?,
      iconName: map['iconName'] as String? ?? 'emergency',
      isCustom: map['isCustom'] as bool? ?? false,
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt'] as String)
          : null,
    );
  }

  String toJson() => json.encode(toMap());

  factory SosTemplate.fromJson(String source) =>
      SosTemplate.fromMap(json.decode(source) as Map<String, dynamic>);
}

/// Settings and toggles for the emergency circle recipients.
class EmergencyCircleSettings {
  const EmergencyCircleSettings({
    this.notifyEms = true,
    this.notifyFamily = true,
    this.includeMedicalPassport = true,
    this.emergencyContactPhone = '',
    this.patientName = 'Shridhar Birajdar',
    this.bloodGroup = 'O+',
    this.ageGender = '22M',
    this.allergies = 'No allergies',
    this.familyContactsCount = 0,
  });

  final bool notifyEms;
  final bool notifyFamily;
  final bool includeMedicalPassport;
  final String emergencyContactPhone;
  final String patientName;
  final String bloodGroup;
  final String ageGender;
  final String allergies;
  final int familyContactsCount;

  int get linkedNodesCount {
    int count = 0;
    if (notifyEms) count++;
    if (notifyFamily && emergencyContactPhone.trim().isNotEmpty) count++;
    return count;
  }

  EmergencyCircleSettings copyWith({
    bool? notifyEms,
    bool? notifyFamily,
    bool? includeMedicalPassport,
    String? emergencyContactPhone,
    String? patientName,
    String? bloodGroup,
    String? ageGender,
    String? allergies,
    int? familyContactsCount,
  }) {
    return EmergencyCircleSettings(
      notifyEms: notifyEms ?? this.notifyEms,
      notifyFamily: notifyFamily ?? this.notifyFamily,
      includeMedicalPassport:
          includeMedicalPassport ?? this.includeMedicalPassport,
      emergencyContactPhone:
          emergencyContactPhone ?? this.emergencyContactPhone,
      patientName: patientName ?? this.patientName,
      bloodGroup: bloodGroup ?? this.bloodGroup,
      ageGender: ageGender ?? this.ageGender,
      allergies: allergies ?? this.allergies,
      familyContactsCount: familyContactsCount ?? this.familyContactsCount,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'notifyEms': notifyEms,
      'notifyFamily': notifyFamily,
      'includeMedicalPassport': includeMedicalPassport,
      'emergencyContactPhone': emergencyContactPhone,
      'patientName': patientName,
      'bloodGroup': bloodGroup,
      'ageGender': ageGender,
      'allergies': allergies,
      'familyContactsCount': familyContactsCount,
    };
  }

  factory EmergencyCircleSettings.fromMap(Map<String, dynamic> map) {
    return EmergencyCircleSettings(
      notifyEms: map['notifyEms'] as bool? ?? true,
      notifyFamily: map['notifyFamily'] as bool? ?? true,
      includeMedicalPassport: map['includeMedicalPassport'] as bool? ?? true,
      emergencyContactPhone: map['emergencyContactPhone'] as String? ?? '',
      patientName: map['patientName'] as String? ?? 'Shridhar Birajdar',
      bloodGroup: map['bloodGroup'] as String? ?? 'O+',
      ageGender: map['ageGender'] as String? ?? '22M',
      allergies: map['allergies'] as String? ?? 'No allergies',
      familyContactsCount: map['familyContactsCount'] as int? ?? 3,
    );
  }

  String toJson() => json.encode(toMap());

  factory EmergencyCircleSettings.fromJson(String source) =>
      EmergencyCircleSettings.fromMap(
          json.decode(source) as Map<String, dynamic>);
}
