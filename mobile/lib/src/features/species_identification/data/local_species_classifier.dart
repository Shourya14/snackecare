import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'package:snakecare_mobile/src/core/config/app_config.dart';
import 'package:snakecare_mobile/src/features/offline_resilience/data/offline_resilience_store.dart';
import 'package:snakecare_mobile/src/features/regional_identifier/domain/regional_ranking.dart';
import 'package:snakecare_mobile/src/features/species_identification/domain/species_prediction.dart';
import 'package:snakecare_mobile/src/features/species_identification/data/species_model_runtime_contract.dart';
import 'species_model_runtime_web.dart'
    if (dart.library.io) 'species_model_runtime_native.dart' as model_runtime;

class PhotoQualityException implements Exception {
  const PhotoQualityException(this.message);
  final String message;
  @override
  String toString() => message;
}

class SpeciesModelUnavailableException implements Exception {
  const SpeciesModelUnavailableException([
    this.message =
        'The local photo-analysis service is unavailable. Start SnakeCare with run-preview.bat and retry.',
  ]);

  final String message;

  @override
  String toString() => message;
}

class LocalSpeciesClassifier {
  LocalSpeciesClassifier._(
    this._runtime,
    this._labels,
    this._bioclipLabels,
    this._regionPack,
  );

  static const String modelAsset = kIsWeb
      ? 'assets/species/species_model.onnx'
      : 'assets/species/species_model.tflite';
  static const String labelsAsset = 'assets/species/labels.json';
  static const String bioclipLabelsAsset =
      'assets/species/bioclip2_labels.json';
  static const int imageSize = 224;
  static final Dio _api = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 5),
    sendTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 25),
  ));

  final SpeciesModelRuntime? _runtime;
  final Map<String, dynamic> _labels;
  final Map<String, dynamic> _bioclipLabels;
  final Map<String, dynamic> _regionPack;

  static Future<LocalSpeciesClassifier> load({
    String regionAsset = 'assets/regions/IN-MH-PUNE.json',
  }) async {
    try {
      final labels = jsonDecode(await rootBundle.loadString(labelsAsset))
          as Map<String, dynamic>;
      final bioclipLabels =
          jsonDecode(await rootBundle.loadString(bioclipLabelsAsset))
              as Map<String, dynamic>;
      final region = jsonDecode(await rootBundle.loadString(regionAsset))
          as Map<String, dynamic>;
      final runtime =
          kIsWeb ? null : await model_runtime.loadSpeciesModel(modelAsset);
      return LocalSpeciesClassifier._(runtime, labels, bioclipLabels, region);
    } on FlutterError {
      throw const SpeciesModelUnavailableException();
    } on PlatformException {
      throw const SpeciesModelUnavailableException();
    } on UnsupportedError {
      throw const SpeciesModelUnavailableException();
    } on ArgumentError {
      throw const SpeciesModelUnavailableException();
    } on StateError {
      throw const SpeciesModelUnavailableException();
    }
  }

  Future<SpeciesPrediction> predict(Uint8List bytes) async {
    final source = img.decodeImage(bytes);
    if (source == null)
      throw const PhotoQualityException(
          'This image could not be opened. Try another photo.');
    final oriented = img.bakeOrientation(source);
    _checkQuality(oriented);
    final bioclipLabelList = (_bioclipLabels['labels'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final tfliteLabelList =
        (_labels['labels'] as List<dynamic>).cast<Map<String, dynamic>>();

    Map<String, dynamic> activeMeta = _labels;
    List<Map<String, dynamic>> labels = tfliteLabelList;
    List<double> scores;

    if (kIsWeb) {
      activeMeta = _bioclipLabels;
      labels = bioclipLabelList;
      scores = await _predictWithLocalApi(bytes, bioclipLabelList.length);
    } else {
      try {
        scores = await _predictWithLocalApi(bytes, bioclipLabelList.length);
        activeMeta = _bioclipLabels;
        labels = bioclipLabelList;
      } on PhotoQualityException {
        rethrow;
      } catch (_) {
        if (_runtime == null) rethrow;
        final inputImage = _centerCrop(oriented);
        final input = <List<List<List<double>>>>[
          List<List<List<double>>>.generate(
            imageSize,
            (y) => List<List<double>>.generate(
              imageSize,
              (x) => <double>[
                inputImage.getPixel(x, y).r.toDouble(),
                inputImage.getPixel(x, y).g.toDouble(),
                inputImage.getPixel(x, y).b.toDouble(),
              ],
            ),
          ),
        ];
        final output = <List<double>>[
          List<double>.filled(tfliteLabelList.length, 0.0),
        ];
        await _runtime.run(input, output);
        scores = output.single;
      }
    }
    if (scores.length != labels.length) {
      throw StateError(
          'The model returned ${scores.length} scores for ${labels.length} labels.');
    }
    final areProbabilities =
        (activeMeta['scores_are_probabilities'] as bool?) ?? false;
    final probabilities = areProbabilities
        ? scores
        : calibratedSoftmax(scores, (activeMeta['temperature'] as num).toDouble());
    final modelOrder =
        List<int>.generate(probabilities.length, (index) => index)
          ..sort((a, b) => probabilities[b].compareTo(probabilities[a]));
    final modelScore = probabilities[modelOrder.first];
    final margin =
        probabilities[modelOrder.first] - probabilities[modelOrder[1]];
    final threshold =
        ((activeMeta['abstain_threshold'] as num?) ?? 0.87).toDouble();
    final minimumMargin =
        ((activeMeta['minimum_margin'] as num?) ?? 0).toDouble();
    final topModelLabel = labels[modelOrder.first];
    final abstained = shouldAbstain(
      modelScore: modelScore,
      topTwoMargin: margin,
      confidenceThreshold: threshold,
      minimumMargin: minimumMargin,
      topIsNotSnake: topModelLabel['species_id'] == 'not_a_snake' ||
          topModelLabel['species_id'] == 'other_snake',
    );

    final regionalSpecies =
        (_regionPack['species'] as List<dynamic>).cast<Map<String, dynamic>>();
    final ranked = <({int index, double score, bool recorded, int count})>[];
    for (var index = 0; index < labels.length; index++) {
      final speciesId = labels[index]['species_id'] as String;
      final regionRecord =
          regionalSpecies.cast<Map<String, dynamic>?>().firstWhere(
                (item) => item?['species_id'] == speciesId,
                orElse: () => null,
              );
      final recorded = regionRecord?['status'] == 'recorded';
      final occurrenceCount =
          (regionRecord?['occurrence_count'] as num?)?.toInt() ?? 0;
      final prior = regionalPrior(speciesId, occurrenceCount, recorded);
      ranked.add((
        index: index,
        score: probabilities[index] * prior,
        recorded: recorded,
        count: occurrenceCount
      ));
    }
    ranked.sort((a, b) => b.score.compareTo(a.score));
    final scoreTotal = ranked.fold<double>(0, (sum, item) => sum + item.score);
    final candidates = ranked.take(3).map((item) {
      final label = labels[item.index];
      final names = (label['common_names'] as Map<String, dynamic>? ?? const {})
          .map((key, value) => MapEntry(key, value.toString()));
      return SpeciesCandidate(
        speciesId: label['species_id'] as String,
        commonNames: names,
        modelScore: probabilities[item.index],
        regionalScore: item.score / (scoreTotal == 0 ? 1 : scoreTotal),
        recorded: item.recorded,
        medicalSignificance:
            (label['medical_significance'] as String?) ?? 'not_reviewed',
      );
    }).toList();
    final topSpeciesId = topModelLabel['species_id'] as String;
    final topRegionRecord =
        regionalSpecies.cast<Map<String, dynamic>?>().firstWhere(
              (item) => item?['species_id'] == topSpeciesId,
              orElse: () => null,
            );
    return SpeciesPrediction(
      abstained: abstained,
      modelScore: modelScore,
      candidates: candidates,
      topPredictionRecorded: topRegionRecord?['status'] == 'recorded',
    );
  }

  Future<void> close() => _runtime?.close() ?? Future<void>.value();

  Future<List<double>> _predictWithLocalApi(
    Uint8List photoBytes,
    int labelCount,
  ) async {
    final baseUrl =
        OfflineResilienceStore.apiBaseUrlOverride ?? AppConfig.apiBaseUrl;
    final endpoint = Uri.parse(baseUrl).replace(
      path: '/api/v1/species/identify',
      query: null,
      fragment: null,
    );
    try {
      final response = await _api.postUri<dynamic>(
        endpoint,
        data: photoBytes,
        options: Options(
          contentType: 'application/octet-stream',
          responseType: ResponseType.json,
        ),
      );
      final body = response.data as Map<String, dynamic>;
      final values = (body['probabilities'] as List<dynamic>)
          .map((value) => (value as num).toDouble())
          .toList();
      if (values.length != labelCount) {
        throw StateError(
            'The local model returned ${values.length} scores for $labelCount labels.');
      }
      return values;
    } on DioException catch (error) {
      if (error.response?.statusCode == 422) {
        final body = error.response?.data;
        final detail =
            body is Map<String, dynamic> ? body['detail']?.toString() : null;
        throw PhotoQualityException(
          detail ?? 'This photo could not be processed. Try another image.',
        );
      }
      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout) {
        throw const SpeciesModelUnavailableException(
          'The local BioCLIP2 service is not running. Start the project with run-preview.bat and retry.',
        );
      }
      throw const SpeciesModelUnavailableException(
        'The local BioCLIP2 service could not finish the analysis. Retry or open the offline regional identifier.',
      );
    }
  }

  static img.Image _centerCrop(img.Image source) {
    final side = math.min(source.width, source.height);
    final left = (source.width - side) ~/ 2;
    final top = (source.height - side) ~/ 2;
    final crop =
        img.copyCrop(source, x: left, y: top, width: side, height: side);
    return img.copyResize(crop, width: imageSize, height: imageSize);
  }

  static void _checkQuality(img.Image source) {
    if (source.width < 128 || source.height < 128) {
      throw const PhotoQualityException(
          'The photo is too small to assess clearly. Try a larger image.');
    }
    var brightness = 0.0;
    final strideX = math.max(1, source.width ~/ 100);
    final strideY = math.max(1, source.height ~/ 100);
    var count = 0;
    for (var y = 0; y < source.height; y += strideY) {
      for (var x = 0; x < source.width; x += strideX) {
        final pixel = source.getPixel(x, y);
        brightness += 0.299 * pixel.r + 0.587 * pixel.g + 0.114 * pixel.b;
        count++;
      }
    }
    if (brightness / count < 18) {
      throw const PhotoQualityException(
          'The photo is too dark. Try a brighter image from farther away.');
    }
    var laplacianSquares = 0.0;
    var laplacianTotal = 0.0;
    var edgeCount = 0;
    for (var y = 1; y < source.height - 1; y += strideY) {
      for (var x = 1; x < source.width - 1; x += strideX) {
        double gray(int px, int py) {
          final pixel = source.getPixel(px, py);
          return 0.299 * pixel.r + 0.587 * pixel.g + 0.114 * pixel.b;
        }

        final center = gray(x, y);
        final edge = 4 * center -
            gray(x - 1, y) -
            gray(x + 1, y) -
            gray(x, y - 1) -
            gray(x, y + 1);
        laplacianTotal += edge;
        laplacianSquares += edge * edge;
        edgeCount++;
      }
    }
    final edgeVariance =
        laplacianSquares / edgeCount - math.pow(laplacianTotal / edgeCount, 2);
    if (edgeVariance < 2.0) {
      throw const PhotoQualityException(
          'The photo appears blurry. Try a clearer image from farther away.');
    }
  }
}
