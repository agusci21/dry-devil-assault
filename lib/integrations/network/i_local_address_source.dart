/// Boundary that resolves the reachable IPv4 address of this host.
abstract interface class ILocalAddressSource {
  /// Best address to advertise to a phone on the same network, or `null`.
  Future<String?> primaryAddress();
}
