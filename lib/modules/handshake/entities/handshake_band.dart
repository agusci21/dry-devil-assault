/// Band selection for untargeted captures and scans.
enum HandshakeBand {
  auto('Auto'),
  only24('2,4 GHz'),
  only5('5 GHz');

  const HandshakeBand(this.label);

  final String label;
}
