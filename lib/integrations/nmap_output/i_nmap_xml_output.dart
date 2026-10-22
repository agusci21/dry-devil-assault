/// Scratch XML file written by nmap and read once the process exits.
///
/// The app deliberately does not persist scan reports (see the nmap flow
/// document), so implementations must delete the file after reading it.
abstract interface class INmapXmlOutput {
  /// Absolute path passed to `nmap -oX`.
  String get path;

  /// Reads the report and deletes the scratch file.
  ///
  /// Returns `null` when the file is missing, unreadable or larger than the
  /// configured memory bound.
  Future<String?> readAndDelete();
}

/// Creates isolated scratch files for nmap XML reports.
abstract interface class INmapXmlOutputFactory {
  Future<INmapXmlOutput> create();
}
