typedef SpeciesTensorInput = List<List<List<List<double>>>>;
typedef SpeciesTensorOutput = List<List<double>>;

abstract interface class SpeciesModelRuntime {
  Future<void> run(SpeciesTensorInput input, SpeciesTensorOutput output);
  Future<void> close();
}
