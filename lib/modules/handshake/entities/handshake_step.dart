/// Wizard steps of the handshake capture module.
enum HandshakeStep {
  adapter('Adaptador'),
  target('Red objetivo'),
  options('Opciones'),
  confirm('Confirmar');

  const HandshakeStep(this.label);

  final String label;
}
