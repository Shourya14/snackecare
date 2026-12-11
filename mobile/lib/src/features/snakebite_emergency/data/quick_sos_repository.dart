import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/domain/quick_sos_models.dart';

// -----------------------------------------------------------------------------
// Default Pre-Configured Templates (from Stitch ui/Quick SOS design)
// -----------------------------------------------------------------------------
final List<SosTemplate> defaultSosTemplates = [
  const SosTemplate(
    id: 'preset-default',
    title: 'Active Default',
    categoryTag: null,
    iconName: 'check_circle',
    messageText:
        '“🚨 I may have a snakebite emergency and need urgent medical help. Please call me. My location link is included if available.”',
    footerNote: 'Prepares SMS for your saved contact; you review and send it',
    isCustom: false,
  ),
  const SosTemplate(
    id: 'preset-field',
    title: 'Field / Farmland',
    categoryTag: 'Field / Farmland',
    iconName: 'agriculture',
    messageText:
        '“⚠️ Possible snakebite emergency near an agricultural field. Please call me. I will contact 112 for emergency transport.”',
    footerNote: 'Add a landmark, then call 112 or prepare a contact SMS',
    isCustom: false,
  ),
  const SosTemplate(
    id: 'preset-bystander',
    title: 'Bystander Assisting',
    categoryTag: 'Bystander Assisting',
    iconName: 'support_agent',
    messageText:
        '“Assisting an unconscious person after a possible snakebite. Please call me. I am contacting 112.”',
    footerNote: 'Prepare an emergency message and call 112 yourself',
    isCustom: false,
  ),
];

// -----------------------------------------------------------------------------
// QuickSosRepository - Persistent Offline Storage Layer
// -----------------------------------------------------------------------------
class QuickSosRepository {
  QuickSosRepository({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const String _templatesKey = 'snakecare_quick_sos_templates_v1';
  static const String _activeTemplateKey = 'snakecare_quick_sos_active_id_v1';
  static const String _circleSettingsKey = 'snakecare_quick_sos_circle_v1';

  // In-memory fallback cache to ensure instant UI responsiveness and testing
  List<SosTemplate> _cachedTemplates = List.from(defaultSosTemplates);
  String _activeTemplateId = 'preset-default';
  EmergencyCircleSettings _cachedSettings = const EmergencyCircleSettings();

  Future<void> init() async {
    try {
      final activeId = await _storage.read(key: _activeTemplateKey);
      if (activeId != null && activeId.isNotEmpty) {
        _activeTemplateId = activeId;
      }

      final circleJson = await _storage.read(key: _circleSettingsKey);
      if (circleJson != null && circleJson.isNotEmpty) {
        _cachedSettings = EmergencyCircleSettings.fromJson(circleJson);
      }

      final templatesJson = await _storage.read(key: _templatesKey);
      if (templatesJson != null && templatesJson.isNotEmpty) {
        final List<dynamic> decoded =
            json.decode(templatesJson) as List<dynamic>;
        final customList = decoded
            .map((item) => SosTemplate.fromMap(item as Map<String, dynamic>))
            .toList();

        // Merge defaults with custom saved templates
        final Map<String, SosTemplate> map = {
          for (final t in defaultSosTemplates) t.id: t,
        };
        for (final t in customList) {
          map[t.id] = t;
        }
        _cachedTemplates = map.values.toList();
      }
    } catch (_) {
      // Fall back to in-memory state on non-supported platforms / storage errors
    }
  }

  List<SosTemplate> getTemplates() => List.unmodifiable(_cachedTemplates);

  String getActiveTemplateId() => _activeTemplateId;

  SosTemplate getActiveTemplate() {
    return _cachedTemplates.firstWhere(
      (t) => t.id == _activeTemplateId,
      orElse: () => _cachedTemplates.first,
    );
  }

  EmergencyCircleSettings getCircleSettings() => _cachedSettings;

  Future<void> setActiveTemplateId(String id) async {
    _activeTemplateId = id;
    try {
      await _storage.write(key: _activeTemplateKey, value: id);
    } catch (_) {}
  }

  Future<void> saveTemplate(SosTemplate template) async {
    final index = _cachedTemplates.indexWhere((t) => t.id == template.id);
    if (index >= 0) {
      _cachedTemplates[index] = template;
    } else {
      _cachedTemplates.add(template);
    }
    await _persistTemplates();
  }

  Future<void> deleteTemplate(String id) async {
    _cachedTemplates.removeWhere((t) => t.id == id);
    if (_activeTemplateId == id) {
      _activeTemplateId = defaultSosTemplates.first.id;
      await setActiveTemplateId(_activeTemplateId);
    }
    await _persistTemplates();
  }

  Future<void> saveCircleSettings(EmergencyCircleSettings settings) async {
    _cachedSettings = settings;
    try {
      await _storage.write(
        key: _circleSettingsKey,
        value: settings.toJson(),
      );
    } catch (_) {}
  }

  Future<void> _persistTemplates() async {
    try {
      final customList = _cachedTemplates.where((t) => t.isCustom).toList();
      final encoded = json.encode(customList.map((t) => t.toMap()).toList());
      await _storage.write(key: _templatesKey, value: encoded);
    } catch (_) {}
  }
}

// -----------------------------------------------------------------------------
// Riverpod State & Providers
// -----------------------------------------------------------------------------
final quickSosRepositoryProvider = Provider<QuickSosRepository>((ref) {
  final repo = QuickSosRepository();
  repo.init();
  return repo;
});

class QuickSosState {
  const QuickSosState({
    required this.templates,
    required this.activeTemplateId,
    required this.circleSettings,
    this.isTransmitting = false,
    this.transmissionSent = false,
    this.transmissionCount = 0,
  });

  final List<SosTemplate> templates;
  final String activeTemplateId;
  final EmergencyCircleSettings circleSettings;
  final bool isTransmitting;
  final bool transmissionSent;
  final int transmissionCount;

  SosTemplate get activeTemplate => templates.firstWhere(
        (t) => t.id == activeTemplateId,
        orElse: () => templates.first,
      );

  QuickSosState copyWith({
    List<SosTemplate>? templates,
    String? activeTemplateId,
    EmergencyCircleSettings? circleSettings,
    bool? isTransmitting,
    bool? transmissionSent,
    int? transmissionCount,
  }) {
    return QuickSosState(
      templates: templates ?? this.templates,
      activeTemplateId: activeTemplateId ?? this.activeTemplateId,
      circleSettings: circleSettings ?? this.circleSettings,
      isTransmitting: isTransmitting ?? this.isTransmitting,
      transmissionSent: transmissionSent ?? this.transmissionSent,
      transmissionCount: transmissionCount ?? this.transmissionCount,
    );
  }
}

class QuickSosNotifier extends StateNotifier<QuickSosState> {
  QuickSosNotifier(this._repository)
      : super(
          QuickSosState(
            templates: _repository.getTemplates(),
            activeTemplateId: _repository.getActiveTemplateId(),
            circleSettings: _repository.getCircleSettings(),
          ),
        ) {
    _load();
  }

  final QuickSosRepository _repository;

  Future<void> _load() async {
    await _repository.init();
    state = state.copyWith(
      templates: _repository.getTemplates(),
      activeTemplateId: _repository.getActiveTemplateId(),
      circleSettings: _repository.getCircleSettings(),
    );
  }

  Future<void> selectActiveTemplate(String id) async {
    await _repository.setActiveTemplateId(id);
    state = state.copyWith(activeTemplateId: id);
  }

  Future<void> addCustomTemplate({
    required String title,
    required String messageText,
    String? categoryTag,
    String iconName = 'emergency',
  }) async {
    final newTemplate = SosTemplate(
      id: 'custom-${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      messageText: messageText,
      categoryTag: categoryTag ?? 'Custom Alert',
      iconName: iconName,
      footerNote: 'Custom Preset • 1-Tap Ready',
      isCustom: true,
      createdAt: DateTime.now(),
    );
    await _repository.saveTemplate(newTemplate);
    await _repository.setActiveTemplateId(newTemplate.id);
    state = state.copyWith(
      templates: _repository.getTemplates(),
      activeTemplateId: newTemplate.id,
    );
  }

  Future<void> editTemplate(SosTemplate template) async {
    await _repository.saveTemplate(template);
    state = state.copyWith(templates: _repository.getTemplates());
  }

  Future<void> deleteTemplate(String id) async {
    await _repository.deleteTemplate(id);
    state = state.copyWith(
      templates: _repository.getTemplates(),
      activeTemplateId: _repository.getActiveTemplateId(),
    );
  }

  Future<void> toggleEms(bool value) async {
    final updated = state.circleSettings.copyWith(notifyEms: value);
    await _repository.saveCircleSettings(updated);
    state = state.copyWith(circleSettings: updated);
  }

  Future<void> toggleFamily(bool value) async {
    final updated = state.circleSettings.copyWith(notifyFamily: value);
    await _repository.saveCircleSettings(updated);
    state = state.copyWith(circleSettings: updated);
  }

  Future<void> toggleMedicalPassport(bool value) async {
    final updated =
        state.circleSettings.copyWith(includeMedicalPassport: value);
    await _repository.saveCircleSettings(updated);
    state = state.copyWith(circleSettings: updated);
  }

  Future<void> saveEmergencyContactPhone(String phone) async {
    final updated =
        state.circleSettings.copyWith(emergencyContactPhone: phone.trim());
    await _repository.saveCircleSettings(updated);
    state = state.copyWith(circleSettings: updated);
  }

  void setTransmitting(bool transmitting) {
    state = state.copyWith(isTransmitting: transmitting);
  }

  void recordSosActivation() {
    state = state.copyWith(
      transmissionSent: false,
      transmissionCount: state.transmissionCount + 1,
    );
  }
}

final quickSosControllerProvider =
    StateNotifierProvider<QuickSosNotifier, QuickSosState>((ref) {
  final repo = ref.watch(quickSosRepositoryProvider);
  return QuickSosNotifier(repo);
});
