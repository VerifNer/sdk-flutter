/// How the chip was opened.
enum AccessProtocol {
  /// Password Authenticated Connection Establishment (newer documents).
  pace,

  /// Basic Access Control.
  bac,
}

/// What a chip reading sends: the files untouched, base64. The server checks
/// them (passive authentication); the phone decides nothing.
final class ChipData {
  /// What a chip reading sends.
  const ChipData({
    required this.sod,
    required this.dg1,
    this.dg2,
    this.accessProtocol,
  });

  /// EF.SOD: the signed hashes of every data group.
  final String sod;

  /// EF.DG1: the chip's copy of the MRZ.
  final String dg1;

  /// EF.DG2: the encoded portrait (JPEG or JPEG 2000).
  final String? dg2;

  /// How the chip was opened, for logs and support. Not reported on iOS.
  final AccessProtocol? accessProtocol;

  /// The API's `chip` field.
  Map<String, String> toJson() => {
        'sod': sod,
        'dg1': dg1,
        if (dg2 != null) 'dg2': dg2!,
      };

  /// Never the contents: they are personal data.
  @override
  String toString() => 'ChipData(…)';
}
