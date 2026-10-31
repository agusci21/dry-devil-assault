/// Filtro cíclico de la vista `Eventos (crudo)`.
///
/// Los prefijos siguen el contrato de Bettercap (§6.4). Los tags desconocidos
/// solo aparecen en [all]; nunca se descartan del buffer.
enum BettercapEventFilter {
  all('Todos'),
  hosts('Hosts'),
  traffic('Tráfico'),
  spoof('Spoof'),
  system('Sistema');

  const BettercapEventFilter(this.label);

  /// Etiqueta del control cíclico.
  final String label;

  /// Siguiente filtro en el ciclo de la UI.
  BettercapEventFilter get next {
    return values[(index + 1) % values.length];
  }

  /// Indica si [tag] entra en este filtro.
  bool matches(String tag) {
    return switch (this) {
      BettercapEventFilter.all => true,
      BettercapEventFilter.hosts => tag.startsWith('endpoint.'),
      BettercapEventFilter.traffic => tag.startsWith('net.sniff.'),
      BettercapEventFilter.spoof =>
        tag.startsWith('arp.spoof.') ||
            tag.startsWith('dns.spoof.') ||
            tag.startsWith('http.proxy.') ||
            tag.startsWith('https.proxy.'),
      BettercapEventFilter.system =>
        tag == 'sys.log' ||
            tag.startsWith('session.') ||
            tag.startsWith('mod.'),
    };
  }
}
