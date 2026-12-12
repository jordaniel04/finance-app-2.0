import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../core/utils/app_theme.dart';
import '../../domain/services/credit_card_statement.dart';
import '../blocs/auth_cubit.dart';
import '../blocs/auth_state.dart';
import '../blocs/credit_card_cubit.dart';

/// Diálogo para pagar el estado de cuenta mensual de una tarjeta de crédito.
/// Permite desmarcar cuotas, agregar Seguro de desgravamen / cargos y elegir
/// si el dinero sale del Saldo del mes (Banco) o de Ahorros.
Future<void> showPayCardStatementDialog(
  BuildContext context,
  CardStatementSummary statement,
) {
  return showDialog(
    context: context,
    builder: (_) => _PayCardStatementDialog(statement: statement),
  );
}

class _PayCardStatementDialog extends StatefulWidget {
  final CardStatementSummary statement;
  const _PayCardStatementDialog({required this.statement});

  @override
  State<_PayCardStatementDialog> createState() => _PayCardStatementDialogState();
}

class _PayCardStatementDialogState extends State<_PayCardStatementDialog> {
  final _desgravamenController = TextEditingController();
  late final Set<String> _selectedPurchaseIds;
  DateTime _paymentDate = DateTime.now();
  bool _payFromSavings = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selectedPurchaseIds = widget.statement.unpaidLines
        .map((l) => l.purchase.id)
        .toSet();
  }

  @override
  void dispose() {
    _desgravamenController.dispose();
    super.dispose();
  }

  List<StatementLine> get _selectedLines => widget.statement.unpaidLines
      .where((l) => _selectedPurchaseIds.contains(l.purchase.id))
      .toList();

  double get _principalTotal =>
      _selectedLines.fold(0.0, (s, l) => s + l.slice.principal);

  double get _installmentsInterest =>
      _selectedLines.fold(0.0, (s, l) => s + l.slice.interest);

  double get _desgravamen =>
      double.tryParse(_desgravamenController.text.replaceAll(',', '.')) ?? 0.0;

  double get _extraCharges => _installmentsInterest + _desgravamen;

  double get _grandTotal => _principalTotal + _extraCharges;

  Future<void> _pickDate() async {
    final today = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _paymentDate,
      firstDate: DateTime(today.year - 1, 1, 1),
      lastDate: DateTime(today.year + 1, 12, 31),
      locale: const Locale('es', 'PE'),
    );
    if (picked != null) {
      setState(() => _paymentDate = DateTime(
            picked.year,
            picked.month,
            picked.day,
            _paymentDate.hour,
            _paymentDate.minute,
          ));
    }
  }

  Future<void> _submit() async {
    if (_selectedLines.isEmpty && _desgravamen <= 0) return;
    final authState = context.read<AuthCubit>().state;
    if (authState is! Authenticated) return;

    setState(() => _saving = true);
    try {
      await context.read<CreditCardCubit>().settleStatement(
            card: widget.statement.card,
            period: widget.statement.period,
            selectedPurchases: _selectedLines.map((l) => l.purchase).toList(),
            principalTotal: _principalTotal,
            extraCharges: _extraCharges,
            paymentDate: _paymentDate,
            payFromSavings: _payFromSavings,
            userId: authState.user.id,
            createdBy: authState.user.displayName ?? authState.user.email,
          );
      if (!mounted) return;
      Navigator.pop(context);
      final c = AppColors.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Pago de ${widget.statement.card.name} registrado',
            style: TextStyle(color: c.textPrimary),
          ),
          backgroundColor: c.surface,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fmt = NumberFormat.currency(locale: 'en_US', symbol: 'S/.', decimalDigits: 2);
    final dateFmt = DateFormat('EEE d MMM yyyy', 'es_PE');
    final unpaid = widget.statement.unpaidLines;

    return AlertDialog(
      backgroundColor: c.surface,
      title: Text(
        'Pagar ${widget.statement.card.name} (${widget.statement.period})',
        style: TextStyle(color: c.textPrimary, fontSize: 17, fontWeight: FontWeight.bold),
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Selecciona las cuotas incluidas en este pago:',
                style: TextStyle(color: c.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 8),
              ...unpaid.map((line) {
                final checked = _selectedPurchaseIds.contains(line.purchase.id);
                final quotaLabel = line.slice.total > 1
                    ? 'Cuota ${line.slice.index}/${line.slice.total}'
                    : '1 cuota';
                return CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: checked,
                  activeColor: c.primary,
                  title: Text(
                    line.purchase.description,
                    style: TextStyle(color: c.textPrimary, fontSize: 13),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    quotaLabel,
                    style: TextStyle(color: c.textMuted, fontSize: 11),
                  ),
                  secondary: Text(
                    fmt.format(line.slice.amount),
                    style: TextStyle(
                      color: c.textPrimary,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  onChanged: (v) {
                    setState(() {
                      if (v == true) {
                        _selectedPurchaseIds.add(line.purchase.id);
                      } else {
                        _selectedPurchaseIds.remove(line.purchase.id);
                      }
                    });
                  },
                );
              }),
              const Divider(height: 20),
              TextFormField(
                controller: _desgravamenController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                ],
                onChanged: (_) => setState(() {}),
                style: TextStyle(color: c.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Seguro de desgravamen / otros cargos (S/)',
                  hintText: '0.00 (opcional)',
                  helperText: 'Se registra aparte como gasto de Desgravamen / Cargos.',
                  helperMaxLines: 2,
                  labelStyle: TextStyle(color: c.iconMuted, fontSize: 13),
                  filled: true,
                  fillColor: c.inputFill,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: _pickDate,
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'Fecha del pago',
                    labelStyle: TextStyle(color: c.iconMuted, fontSize: 13),
                    filled: true,
                    fillColor: c.inputFill,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: Text(
                    dateFmt.format(_paymentDate),
                    style: TextStyle(color: c.textPrimary, fontSize: 14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '¿De dónde sale este pago?',
                style: TextStyle(color: c.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 6),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Saldo del mes')),
                  ButtonSegment(value: true, label: Text('Ahorros')),
                ],
                selected: {_payFromSavings},
                onSelectionChanged: (s) => setState(() => _payFromSavings = s.first),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.primaryMuted,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    _RowAmount('Cuotas seleccionadas', fmt.format(_principalTotal), c),
                    if (_installmentsInterest > 0)
                      _RowAmount('Interés de cuotas', fmt.format(_installmentsInterest), c),
                    if (_desgravamen > 0)
                      _RowAmount('Desgravamen / cargos', fmt.format(_desgravamen), c),
                    const Divider(height: 12),
                    _RowAmount(
                      _payFromSavings ? 'Total a retirar de Ahorros' : 'Total a salir del Banco',
                      fmt.format(_grandTotal),
                      c,
                      bold: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text('Cancelar', style: TextStyle(color: c.iconMuted)),
        ),
        FilledButton(
          onPressed: (_saving || (_selectedLines.isEmpty && _desgravamen <= 0))
              ? null
              : _submit,
          child: Text(_saving ? 'Guardando...' : 'Confirmar pago'),
        ),
      ],
    );
  }
}

class _RowAmount extends StatelessWidget {
  final String label;
  final String value;
  final AppColors c;
  final bool bold;

  const _RowAmount(this.label, this.value, this.c, {this.bold = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: bold ? c.textPrimary : c.textSecondary,
              fontSize: bold ? 13 : 12,
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: c.textPrimary,
              fontSize: bold ? 14 : 12,
              fontWeight: bold ? FontWeight.bold : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
