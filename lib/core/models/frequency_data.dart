/// Data model for real-time frequency analysis results.
/// Each value is normalized to the range 0.0 – 1.0.
class FrequencyData {
  /// Low frequencies (20–250 Hz) — kick drums, bass guitar, sub-bass
  final double bass;

  /// Mid frequencies (250–4000 Hz) — vocals, guitars, snare
  final double mids;

  /// High frequencies (4000–20000 Hz) — hi-hats, cymbals, sibilance
  final double treble;

  /// Overall energy across all bands
  final double energy;

  /// Timestamp of this sample (microseconds from playback start)
  final int timestampUs;

  const FrequencyData({
    required this.bass,
    required this.mids,
    required this.treble,
    required this.energy,
    this.timestampUs = 0,
  });

  /// All zeros — silence
  static const FrequencyData silence = FrequencyData(
    bass: 0.0,
    mids: 0.0,
    treble: 0.0,
    energy: 0.0,
  );

  /// Clamps all values to 0.0–1.0
  FrequencyData get clamped => FrequencyData(
        bass: bass.clamp(0.0, 1.0),
        mids: mids.clamp(0.0, 1.0),
        treble: treble.clamp(0.0, 1.0),
        energy: energy.clamp(0.0, 1.0),
        timestampUs: timestampUs,
      );

  @override
  String toString() =>
      'FrequencyData(bass: ${bass.toStringAsFixed(2)}, mids: ${mids.toStringAsFixed(2)}, treble: ${treble.toStringAsFixed(2)}, energy: ${energy.toStringAsFixed(2)})';
}
