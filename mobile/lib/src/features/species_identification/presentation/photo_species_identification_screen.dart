import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:snakecare_mobile/src/core/theme/app_theme.dart';
import 'package:snakecare_mobile/src/features/regional_identifier/presentation/regional_identifier_screen.dart';
import 'package:snakecare_mobile/src/features/species_identification/data/local_species_classifier.dart';
import 'package:snakecare_mobile/src/features/species_identification/domain/species_prediction.dart';

class PhotoSpeciesIdentificationScreen extends StatefulWidget {
  const PhotoSpeciesIdentificationScreen({
    super.key,
    required this.onEmergencyHelp,
  });

  final VoidCallback onEmergencyHelp;

  @override
  State<PhotoSpeciesIdentificationScreen> createState() =>
      _PhotoSpeciesIdentificationScreenState();
}

class _PhotoSpeciesIdentificationScreenState
    extends State<PhotoSpeciesIdentificationScreen> {
  final ImagePicker _picker = ImagePicker();
  Uint8List? _imageBytes;
  SpeciesPrediction? _prediction;
  bool _working = false;
  String? _message;

  Future<void> _choose(ImageSource source) async {
    final selected = await _picker.pickImage(
      source: source,
      imageQuality: 95,
      maxWidth: 3000,
      maxHeight: 3000,
    );
    if (selected == null) return;
    final bytes = await selected.readAsBytes();
    if (bytes.length > 8 * 1024 * 1024) {
      setState(() {
        _message = 'This image is too large. Choose one under 8 MB.';
        _prediction = null;
        _imageBytes = null;
      });
      return;
    }
    setState(() {
      _working = true;
      _message = null;
      _prediction = null;
      _imageBytes = bytes;
    });
    LocalSpeciesClassifier? classifier;
    try {
      classifier = await LocalSpeciesClassifier.load();
      final result = await classifier.predict(bytes);
      if (mounted) setState(() => _prediction = result);
    } on PhotoQualityException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } on SpeciesModelUnavailableException catch (error) {
      if (mounted) setState(() => _message = error.toString());
    } catch (error, stackTrace) {
      debugPrint('Species model inference failed: $error\n$stackTrace');
      if (mounted) {
        setState(() => _message =
            'Unable to identify from this photo. Try another image or seek expert help.');
      }
    } finally {
      await classifier?.close();
      if (mounted) setState(() => _working = false);
    }
  }

  void _compareWithRegion() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => RegionalIdentifierScreen(
        onEmergencyHelp: widget.onEmergencyHelp,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.light,
      child: Builder(
        builder: (context) => Scaffold(
          backgroundColor: AppTheme.surface,
          appBar: AppBar(title: const Text('Advisory photo identification')),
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
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: <Widget>[
                    Card(
                      color: AppTheme.light.colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(kIsWeb
                            ? 'BioCLIP2 advisory model · 40 classes. The supplied metrics report 72.1% top-1 accuracy on 620 held-out photos. Big Four recall: cobra 80% (15 photos), common krait 87.5% (16), Russell’s viper 100% (5), and saw-scaled viper 50% (4). Label order matches the supplied metric classes, but metrics are not hash-linked to this ONNX file. Calibration and exact image preprocessing are not supplied; the reject threshold is provisional and scores are uncalibrated. Do not delay medical care after a suspected bite.'
                            : 'This device is still using the older MobileNetV3 model, not BioCLIP2. Its supplied report gives 35.3% top-1 accuracy on 620 test photos, and the model has no non-snake negative class. Treat every result as uncertain. Do not delay medical care after a suspected bite.'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_imageBytes != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          width: double.infinity,
                          height: 280,
                          color: AppTheme.surfaceContainerLow,
                          alignment: Alignment.center,
                          child: Image.memory(
                            _imageBytes!,
                            width: double.infinity,
                            height: 280,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      children: <Widget>[
                        FilledButton.icon(
                          onPressed: _working
                              ? null
                              : () => _choose(ImageSource.camera),
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: const Text('Take photo'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _working
                              ? null
                              : () => _choose(ImageSource.gallery),
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('Choose photo'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (_working)
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              LinearProgressIndicator(),
                              SizedBox(height: 10),
                              Text(kIsWeb
                                  ? 'Analyzing with the local BioCLIP2 model. The first analysis may take longer while the model loads.'
                                  : 'Analyzing with the on-device MobileNetV3 model.'),
                            ],
                          ),
                        ),
                      ),
                    if (_message != null)
                      Card(
                        color: AppTheme.light.colorScheme.errorContainer,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(_message!),
                        ),
                      ),
                    if (_prediction case final prediction?) ...<Widget>[
                      _advisorySummary(context, prediction),
                      if (prediction.abstained)
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                                'No reliable species match. The model cannot confirm or rule out a cobra, krait, or viper from this photo. Keep distance and seek urgent medical care after a suspected bite.'),
                          ),
                        ),
                      Text(
                        prediction.abstained
                            ? 'Low-confidence candidates (not identifications)'
                            : 'Advisory candidates',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      for (final candidate in prediction.candidates)
                        _candidateCard(context, candidate),
                      if (prediction.lessReliable)
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                                'Not commonly recorded in your area, so treat this result as less reliable.'),
                          ),
                        ),
                      TextButton.icon(
                        onPressed: _compareWithRegion,
                        icon: const Icon(Icons.travel_explore),
                        label: const Text('Compare with snakes in your region'),
                      ),
                    ],
                    if (_prediction == null && !_working)
                      OutlinedButton.icon(
                        onPressed: _compareWithRegion,
                        icon: const Icon(Icons.travel_explore),
                        label: const Text('Open offline regional identifier'),
                      ),
                    const SizedBox(height: 12),
                    const Text(
                      'Photo-based identification can be wrong. Do not delay medical care. Do not approach or handle the snake.',
                    ),
                    const Text(
                        'A suspected bite still needs urgent professional medical care.'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _candidateCard(BuildContext context, SpeciesCandidate candidate) {
    final name = candidate.commonNames['en'] ?? candidate.speciesId;
    final percent = (candidate.modelScore * 100).toStringAsFixed(1);
    return Card(
      child: ListTile(
        title: Text(name),
        subtitle: Text(
            'Possible candidate · ${candidate.badge} · ${kIsWeb ? 'BioCLIP2 raw score' : 'MobileNetV3 score'} $percent%${kIsWeb ? ' (uncalibrated)' : ''}'),
        trailing: const Icon(Icons.info_outline),
        onTap: () => _showCandidateDetails(context, candidate),
      ),
    );
  }

  Widget _advisorySummary(
    BuildContext context,
    SpeciesPrediction prediction,
  ) {
    final top =
        prediction.candidates.isEmpty ? null : prediction.candidates.first;
    final name = top == null
        ? 'No candidate available'
        : top.commonNames['en'] ?? top.speciesId;
    final score =
        top == null ? null : (top.modelScore * 100).toStringAsFixed(1);
    return Card(
      color: AppTheme.light.colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Photo analysis',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              prediction.abstained
                  ? 'No reliable identification · leading candidate: $name'
                  : 'Possible species: $name',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (score != null)
              Text(kIsWeb
                  ? 'Raw BioCLIP2 score: $score% (uncalibrated; not a danger percentage)'
                  : 'MobileNetV3 model score: $score% (not a danger percentage)'),
            Text('Regional records: ${top?.badge ?? 'not available'}'),
            const Text('Temperature and habitat are not inputs to this model.'),
            const SizedBox(height: 12),
            const Text(
                'Danger level: cannot be reliably estimated from a photo.'),
            const Text(
                'Antivenom: a clinician must decide whether it is needed and which treatment to use.'),
            const SizedBox(height: 8),
            const Text(
                'Precautions: stay away from the snake and do not handle or capture it. If a bite may have occurred, keep the person still, immobilize the bitten limb, and seek emergency care immediately. Do not cut, suck, ice, or apply a tourniquet.'),
          ],
        ),
      ),
    );
  }

  void _showCandidateDetails(BuildContext context, SpeciesCandidate candidate) {
    final name = candidate.commonNames['en'] ?? candidate.speciesId;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              Text('Scientific identifier: ${candidate.speciesId}'),
              Text('Region: ${candidate.badge}'),
              Text(
                  '${kIsWeb ? 'Raw BioCLIP2 score' : 'MobileNetV3 score'}: ${(candidate.modelScore * 100).toStringAsFixed(1)}%${kIsWeb ? ' (not calibrated)' : ''}'),
              Text(
                  'Medical significance: ${candidate.medicalSignificance.replaceAll('_', ' ')}'),
              const SizedBox(height: 12),
              const Text(
                  'This is a model candidate, not a confirmed identification. Do not approach or handle the snake. A suspected bite needs urgent medical care.'),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onEmergencyHelp();
                },
                icon: const Icon(Icons.health_and_safety),
                label: const Text('Go to emergency help'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
