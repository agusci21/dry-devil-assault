import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';

/// Selector táctil de interfaces de red.
///
/// Usa botones grandes (`DdButton`) en una `Wrap`, nunca desplegables de texto.
/// Las interfaces virtuales (docker, bridges, VPN…) se ocultan por defecto y se
/// muestran con el toggle `Interfaces virtuales`. La selección se comunica al
/// llamador mediante [onSelect]; deshabilitarlo es responsabilidad de quien lo
/// usa (el motor bloquea la interfaz mientras corre).
final class BettercapInterfaceSelector extends StatefulWidget {
  const BettercapInterfaceSelector({
    super.key,
    required this.interfaces,
    required this.selected,
    required this.onSelect,
    this.enabled = true,
  });

  final List<BettercapInterface> interfaces;
  final String? selected;
  final ValueChanged<String> onSelect;
  final bool enabled;

  @override
  State<BettercapInterfaceSelector> createState() =>
      _BettercapInterfaceSelectorState();
}

class _BettercapInterfaceSelectorState
    extends State<BettercapInterfaceSelector> {
  bool _showVirtual = false;

  @override
  Widget build(BuildContext context) {
    if (widget.interfaces.isEmpty) {
      return const DdText(
        'Sin interfaces disponibles',
        key: ValueKey<String>('bettercap-interface-empty'),
        variant: DdTextVariant.caption,
        color: AppColors.warning,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    final hasVirtual = widget.interfaces.any(
      (interface) => interface.isVirtual,
    );
    final visible = widget.interfaces.where(
      (interface) =>
          !interface.isVirtual ||
          _showVirtual ||
          interface.name == widget.selected,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasVirtual) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: DdButton(
              key: const ValueKey<String>('bettercap-interfaces-virtual'),
              label: 'Interfaces virtuales',
              icon: Icons.lan_outlined,
              dense: true,
              selected: _showVirtual,
              onPressed: () => setState(() => _showVirtual = !_showVirtual),
            ),
          ),
          const SizedBox(height: DdSpacing.xs),
        ],
        Wrap(
          spacing: DdSpacing.xs,
          runSpacing: DdSpacing.xs,
          children: [
            for (final interface in visible)
              SizedBox(
                width: 108,
                child: DdButton(
                  key: ValueKey<String>(
                    'bettercap-interface-${interface.name}',
                  ),
                  label: interface.name,
                  dense: true,
                  selected: interface.name == widget.selected,
                  onPressed: widget.enabled
                      ? () => widget.onSelect(interface.name)
                      : null,
                ),
              ),
          ],
        ),
      ],
    );
  }
}
