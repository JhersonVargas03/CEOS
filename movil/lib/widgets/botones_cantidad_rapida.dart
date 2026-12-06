import 'package:flutter/material.dart';
import '../core/theme/ceos_colors.dart';

/// Fila de botones rápidos (+1, +5, +10) para agilizar el ingreso de cantidades.
class BotonesCantidadRapida extends StatelessWidget {
  final TextEditingController controller;
  final int? maxValor;

  const BotonesCantidadRapida({
    super.key,
    required this.controller,
    this.maxValor,
  });

  void _sumar(int delta) {
    final actual = int.tryParse(controller.text.trim()) ?? 0;
    var nuevo = actual + delta;
    if (maxValor != null && nuevo > maxValor!) {
      nuevo = maxValor!;
    }
    if (nuevo > 0) {
      controller.text = nuevo.toString();
      controller.selection = TextSelection.fromPosition(
        TextPosition(offset: controller.text.length),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [1, 5, 10].map((delta) {
          return ActionChip(
            label: Text('+$delta'),
            labelStyle: const TextStyle(
              fontWeight: FontWeight.w600,
              color: CeosColors.areaOdontologia,
            ),
            side: BorderSide(color: CeosColors.areaOdontologia.withValues(alpha: 0.35)),
            visualDensity: VisualDensity.compact,
            onPressed: () => _sumar(delta),
          );
        }).toList(),
      ),
    );
  }
}

