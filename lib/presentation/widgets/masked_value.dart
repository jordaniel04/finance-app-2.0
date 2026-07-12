import 'package:flutter/material.dart';
import '../../core/utils/app_theme.dart';

/// Valor monetario oculto por defecto (••••••), que se revela al tocar.
/// Mismo patrón usado en el resumen del Dashboard, extraído para reuso.
class MaskedValue extends StatefulWidget {
  final String value;
  final TextStyle style;

  const MaskedValue({super.key, required this.value, required this.style});

  @override
  State<MaskedValue> createState() => _MaskedValueState();
}

class _MaskedValueState extends State<MaskedValue> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return GestureDetector(
      onTap: () => setState(() => _visible = !_visible),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_visible ? widget.value : '••••••', style: widget.style),
          const SizedBox(width: 6),
          Icon(
            _visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            size: 16,
            color: c.iconMuted,
          ),
        ],
      ),
    );
  }
}
