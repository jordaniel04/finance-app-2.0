import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/utils/app_theme.dart';
import '../blocs/savings_cubit.dart';
import 'savings_page.dart';

const _pinLength = 4;

/// Pantalla de acceso al módulo de Ahorros: pide un PIN antes de mostrar
/// cualquier dato. Si aún no existe un PIN configurado, permite crearlo.
class SavingsPinGate extends StatefulWidget {
  const SavingsPinGate({super.key});

  @override
  State<SavingsPinGate> createState() => _SavingsPinGateState();
}

class _SavingsPinGateState extends State<SavingsPinGate> {
  final _pinController = TextEditingController();
  final _confirmController = TextEditingController();
  bool? _pinExists;
  bool _unlocked = false;
  String? _error;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _checkPinExists();
  }

  Future<void> _checkPinExists() async {
    final exists = await context.read<SavingsCubit>().hasPin();
    if (mounted) setState(() => _pinExists = exists);
  }

  Future<void> _submit() async {
    final pin = _pinController.text.trim();
    if (pin.length != _pinLength) {
      setState(() => _error = 'El PIN debe tener $_pinLength dígitos.');
      return;
    }

    setState(() {
      _checking = true;
      _error = null;
    });

    final cubit = context.read<SavingsCubit>();

    if (_pinExists == false) {
      if (pin != _confirmController.text.trim()) {
        setState(() {
          _checking = false;
          _error = 'Los PIN no coinciden.';
        });
        return;
      }
      await cubit.setPin(pin);
      if (mounted) setState(() => _unlocked = true);
      return;
    }

    final valid = await cubit.verifyPin(pin);
    if (!mounted) return;
    setState(() {
      _checking = false;
      if (valid) {
        _unlocked = true;
      } else {
        _error = 'PIN incorrecto.';
        _pinController.clear();
      }
    });
  }

  @override
  void dispose() {
    _pinController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_unlocked) return const SavingsPage();

    final c = AppColors.of(context);

    if (_pinExists == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final isSettingUp = _pinExists == false;

    return Scaffold(
      appBar: AppBar(title: const Text('Ahorros')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline_rounded, size: 56, color: c.primary),
                const SizedBox(height: 16),
                Text(
                  isSettingUp ? 'Crea un PIN para Ahorros' : 'Ingresa tu PIN',
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  isSettingUp
                      ? 'Este PIN protegerá el acceso a tus ahorros.'
                      : 'Módulo protegido por seguridad.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.textMuted, fontSize: 13),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _pinController,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  maxLength: _pinLength,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.textPrimary, fontSize: 22, letterSpacing: 8),
                  decoration: InputDecoration(
                    counterText: '',
                    filled: true,
                    fillColor: c.inputFill,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: c.inputBorder),
                    ),
                  ),
                ),
                if (isSettingUp) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _confirmController,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    maxLength: _pinLength,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.textPrimary, fontSize: 22, letterSpacing: 8),
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: 'Confirma el PIN',
                      hintStyle: TextStyle(color: c.textMuted, fontSize: 14),
                      filled: true,
                      fillColor: c.inputFill,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: c.inputBorder),
                      ),
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: AppColors.danger)),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _checking ? null : _submit,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: _checking
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(isSettingUp ? 'Crear PIN' : 'Ingresar'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
