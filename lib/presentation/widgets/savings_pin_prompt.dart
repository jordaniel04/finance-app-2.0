import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../blocs/savings_cubit.dart';

/// Pide el PIN de Ahorros antes de una operación que mueve dinero de Ahorros
/// fuera de su pantalla protegida. Devuelve true solo si el PIN es correcto.
Future<bool> showSavingsPinPrompt(BuildContext context) async {
  final cubit = context.read<SavingsCubit>();

  if (!await cubit.hasPin()) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Primero crea el PIN de Ahorros desde Configuración.'),
        ),
      );
    }
    return false;
  }
  if (!context.mounted) return false;

  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: const _SavingsPinDialog(),
    ),
  );
  return ok ?? false;
}

class _SavingsPinDialog extends StatefulWidget {
  const _SavingsPinDialog();

  @override
  State<_SavingsPinDialog> createState() => _SavingsPinDialogState();
}

class _SavingsPinDialogState extends State<_SavingsPinDialog> {
  final _pinController = TextEditingController();
  String? _error;
  bool _checking = false;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final pin = _pinController.text.trim();
    if (pin.length != 4) {
      setState(() => _error = 'El PIN debe tener 4 dígitos.');
      return;
    }

    setState(() {
      _checking = true;
      _error = null;
    });

    final valid = await context.read<SavingsCubit>().verifyPin(pin);
    if (!mounted) return;

    if (valid) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _checking = false;
      _error = 'PIN incorrecto.';
      _pinController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('PIN de Ahorros'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Confirma tu PIN para mover dinero de Ahorros.',
            style: TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pinController,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 4,
            textAlign: TextAlign.center,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              counterText: '',
              errorText: _error,
            ),
            onSubmitted: (_) => _verify(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _checking ? null : _verify,
          child: const Text('Confirmar'),
        ),
      ],
    );
  }
}
