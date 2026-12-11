import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:snakecare_mobile/src/core/theme/app_theme.dart';

List<Map<String, dynamic>> filterRegionCandidates(
  List<Map<String, dynamic>> species,
  Map<String, String> answers,
) =>
    species.where((item) {
      final tags = (item['decision_tags'] as Map<String, dynamic>?) ?? const {};
      return answers.entries.every((answer) {
        final values = (tags[answer.key] as List<dynamic>?)?.cast<String>();
        return values == null ||
            values
                .map((value) => value.toLowerCase())
                .contains(answer.value.toLowerCase());
      });
    }).toList();

/// Offline, advisory region shortlist. Region packs contain no coordinates.
class RegionalIdentifierScreen extends StatefulWidget {
  const RegionalIdentifierScreen({super.key, required this.onEmergencyHelp});

  final VoidCallback onEmergencyHelp;

  @override
  State<RegionalIdentifierScreen> createState() =>
      _RegionalIdentifierScreenState();
}

class _RegionalIdentifierScreenState extends State<RegionalIdentifierScreen> {
  static const _bigFourIds = <String>{
    'naja_naja',
    'bungarus_caeruleus',
    'daboia_russelii',
    'echis_carinatus',
  };
  Map<String, dynamic>? _pack;
  List<Map<String, dynamic>> _regions = const [];
  final Map<String, String> _answers = <String, String>{};
  String _region = 'IN-MH-PUNE';

  @override
  void initState() {
    super.initState();
    _loadRegions();
  }

  Future<void> _loadRegions() async {
    try {
      final raw = await rootBundle.loadString('assets/regions/index.json');
      final regions =
          (jsonDecode(raw) as List<dynamic>).cast<Map<String, dynamic>>();
      if (!mounted) return;
      setState(() {
        _regions = regions;
        if (!regions.any((region) => region['code'] == _region) &&
            regions.isNotEmpty) {
          _region = regions.first['code'] as String;
        }
      });
      await _loadPack();
    } catch (_) {
      await _loadPack();
    }
  }

  Future<void> _loadPack() async {
    final raw = await rootBundle.loadString('assets/regions/$_region.json');
    if (mounted) {
      setState(() => _pack = jsonDecode(raw) as Map<String, dynamic>);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pack = _pack;
    final questions =
        (pack?['decision_questions'] as List<dynamic>?) ?? const <dynamic>[];
    final species = (pack?['species'] as List<dynamic>?) ?? const <dynamic>[];
    final candidates = filterRegionCandidates(
      species.cast<Map<String, dynamic>>(),
      _answers,
    )..sort((a, b) {
        final aImportant = _bigFourIds.contains(a['species_id']);
        final bImportant = _bigFourIds.contains(b['species_id']);
        return (bImportant ? 1 : 0).compareTo(aImportant ? 1 : 0);
      });
    return Theme(
      data: AppTheme.light,
      child: Scaffold(
        appBar: AppBar(title: const Text('Snakes of your region')),
        body: Column(
          children: <Widget>[
            MaterialBanner(
              content: const Text(
                'Keep distance from the snake. Do not handle it. Do not delay medical care.',
              ),
              leading: const Icon(Icons.health_and_safety),
              actions: <Widget>[
                TextButton(
                  onPressed: widget.onEmergencyHelp,
                  child: const Text('Go to emergency help'),
                ),
              ],
            ),
            Expanded(
              child: pack == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: <Widget>[
                        DropdownButtonFormField<String>(
                          initialValue: _regions
                                  .any((region) => region['code'] == _region)
                              ? _region
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'Choose state and district',
                          ),
                          items: _regions
                              .map((region) => DropdownMenuItem<String>(
                                    value: region['code'] as String,
                                    child: Text(region['level'] == 'district'
                                        ? '${region['state']} · ${region['name']}'
                                        : region['name'] as String),
                                  ))
                              .toList(),
                          hint: const Text('Loading available regions…'),
                          onChanged: (value) async {
                            if (value == null) return;
                            setState(() {
                              _region = value;
                              _answers.clear();
                              _pack = null;
                            });
                            await _loadPack();
                          },
                        ),
                        const SizedBox(height: 16),
                        Text(
                          '${species.length} species in this offline pack',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (species.isNotEmpty)
                          const Padding(
                            padding: EdgeInsets.only(top: 4, bottom: 8),
                            child: Text(
                              'GBIF records are incomplete. “Possible” means no source record was confirmed at this region level; it does not mean the snake is absent.',
                            ),
                          ),
                        if (species.isEmpty)
                          const Card(
                            child: Padding(
                              padding: EdgeInsets.all(16),
                              child: Text(
                                'This pack has no imported, reviewed species records yet. Ask a local wildlife authority for help identifying a snake.',
                              ),
                            ),
                          ),
                        for (final rawQuestion in questions) ...<Widget>[
                          _question(
                              context, rawQuestion as Map<String, dynamic>),
                          const SizedBox(height: 8),
                        ],
                        if (questions.isNotEmpty)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 8),
                            child: Text(
                              'These observations are only clues. Species-specific visual filters are awaiting local expert review, so questions may not remove candidates.',
                            ),
                          ),
                        if (candidates.isNotEmpty) ...<Widget>[
                          const Text(
                            'Big Four species are shown first. Their significance source is awaiting reviewer sign-off; treat every snake as potentially dangerous.',
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${candidates.length} possible candidates',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          for (final raw in candidates)
                            _speciesCard(context, raw),
                        ],
                        if (_answers.isNotEmpty && candidates.isEmpty)
                          const Text(
                            'No candidates match those details in this pack. Answers may be uncertain; seek trained help.',
                          ),
                        const SizedBox(height: 16),
                        const Text(
                          'Region information is a hint and may be incomplete. Identification cannot determine medical urgency.',
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _question(BuildContext context, Map<String, dynamic> question) {
    final id = question['id'] as String;
    final answers = (question['answers'] as List<dynamic>).cast<String>();
    return DropdownButtonFormField<String>(
      // ignore: deprecated_member_use
      value: _answers[id],
      decoration: InputDecoration(labelText: question['prompt'] as String),
      items: answers
          .map((answer) => DropdownMenuItem(value: answer, child: Text(answer)))
          .toList(),
      onChanged: (value) => setState(() {
        if (value == null || value.toLowerCase() == 'unknown') {
          _answers.remove(id);
        } else {
          _answers[id] = value;
        }
      }),
    );
  }

  Widget _speciesCard(BuildContext context, Map<String, dynamic> species) {
    final names = (species['common_names'] as Map<String, dynamic>?) ??
        const <String, dynamic>{};
    final features =
        (species['visual_features'] as List<dynamic>?)?.cast<String>() ??
            const <String>[];
    final photo = species['photo'] as Map<String, dynamic>?;
    final hasReviewedDecisionTags =
        (species['decision_tags'] as Map<String, dynamic>?)?.isNotEmpty ??
            false;
    final attribution =
        species['attribution'] as String? ?? 'Photo attribution unavailable';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              (names['en'] as String?) ?? species['species_id'] as String,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(species['scientific_name'] as String? ??
                species['species_id'] as String),
            const SizedBox(height: 4),
            Text(species['status'] == 'recorded'
                ? 'Recorded in this region · ${species['occurrence_count']} GBIF records'
                : 'Possible candidate · no confirmed local record'),
            if (_bigFourIds.contains(species['species_id']))
              const Text('Big Four species · significance review pending'),
            if (names['hi'] != null || names['mr'] != null)
              Text(
                'Hindi: ${names['hi'] ?? '—'} · Marathi: ${names['mr'] ?? '—'}',
              ),
            for (final feature in features.take(3)) Text('• $feature'),
            Text(
              'Size: ${species['size'] ?? 'Not available'} · Active: ${species['active_time'] ?? 'Not available'}',
            ),
            Text('Habitat: ${species['habitat'] ?? 'Not available'}'),
            if (photo?['asset'] != null)
              Image.asset(
                photo!['asset'] as String,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            Text(attribution),
            if (species['look_alike_group'] != null)
              Text('Look-alike warning: ${species['look_alike_group']}'),
            if (_answers.isNotEmpty && !hasReviewedDecisionTags)
              const Text(
                  'This pack has no reviewed visual filters for this species.'),
          ],
        ),
      ),
    );
  }
}
