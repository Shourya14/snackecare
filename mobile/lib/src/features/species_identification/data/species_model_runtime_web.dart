import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'species_model_runtime_contract.dart';

Future<SpeciesModelRuntime> loadSpeciesModel(String assetPath) async {
  final data = await rootBundle.load(assetPath);
  final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  final session = await _createSession(bytes.toJS).toDart;
  return _OnnxSpeciesModelRuntime(session);
}

@JS('snakeCareOrt.create')
external JSPromise<JSObject> _createSession(JSUint8Array modelBytes);

@JS('snakeCareOrt.run')
external JSPromise<JSFloat32Array> _runInference(
  JSObject session,
  JSFloat32Array input,
);

@JS('snakeCareOrt.release')
external JSPromise<JSAny?> _releaseSession(JSObject session);

class _OnnxSpeciesModelRuntime implements SpeciesModelRuntime {
  _OnnxSpeciesModelRuntime(this._session);

  final JSObject _session;

  @override
  Future<void> run(SpeciesTensorInput input, SpeciesTensorOutput output) async {
    final values = Float32List(224 * 224 * 3);
    var cursor = 0;
    for (final row in input.single) {
      for (final pixel in row) {
        for (final channel in pixel) {
          values[cursor++] = channel.toDouble();
        }
      }
    }
    final result = (await _runInference(_session, values.toJS).toDart).toDart;
    if (result.length != output.single.length) {
      throw StateError('Species model output size does not match labels.');
    }
    for (var index = 0; index < result.length; index++) {
      output.single[index] = result[index].toDouble();
    }
  }

  @override
  Future<void> close() async {
    await _releaseSession(_session).toDart;
  }
}
