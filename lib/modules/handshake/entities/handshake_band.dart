/// Band selection for untargeted captures and scans.
enum HandshakeBand {
  auto('Auto'),
  only24('2,4 GHz'),
  only5('5 GHz');

  const HandshakeBand(this.label);

  final String label;
}

/// Narrows an [HandshakeBand.auto] request to the bands the adapter supports.
///
/// [supportedBands] uses the `iw` numbering: `1` is the 2.4 GHz band and `2`
/// is the 5 GHz band (`Band 1:` / `Band 2:` in `iw phy <phy> info`). An
/// explicit request is returned untouched. With both bands, or with no known
/// capabilities, `auto` keeps its legacy `abg` behaviour; a 2.4-only adapter
/// captures with `bg` and a 5-only adapter with `a`.
HandshakeBand resolveBandForAdapter(
  HandshakeBand requested,
  Set<int> supportedBands,
) {
  if (requested != HandshakeBand.auto) return requested;
  final has24 = supportedBands.contains(1);
  final has5 = supportedBands.contains(2);
  if (has24 && !has5) return HandshakeBand.only24;
  if (has5 && !has24) return HandshakeBand.only5;
  return HandshakeBand.auto;
}
