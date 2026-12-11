import 'package:tflite_flutter/tflite_flutter.dart';

import 'species_model_runtime_contract.dart';

Future<SpeciesModelRuntime> loadSpeciesModel(String assetPath) async {
  final interpreter = await Interpreter.fromAsset(
    assetPath,
    options: InterpreterOptions()..threads = 2,
  );
  return _TfliteSpeciesModelRuntime(interpreter);
}

class _TfliteSpeciesModelRuntime implements SpeciesModelRuntime {
  _TfliteSpeciesModelRuntime(this._interpreter);

  final Interpreter _interpreter;

  @override
  Future<void> run(SpeciesTensorInput input, SpeciesTensorOutput output) async {
    _interpreter.run(input, output);
  }

  @override
  Future<void> close() async => _interpreter.close();
}
