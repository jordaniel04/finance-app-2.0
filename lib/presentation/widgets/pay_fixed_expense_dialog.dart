import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../domain/entities/credit_card_purchase_entity.dart';
import '../../domain/entities/transaction_entity.dart';
import '../../domain/entities/transaction_type.dart';
import '../../domain/services/fixed_expense_status.dart';
import '../blocs/auth_cubit.dart';
import '../blocs/auth_state.dart';
import '../blocs/credit_card_cubit.dart';
import '../blocs/transaction_cubit.dart';

/// Registra el pago real de un gasto fijo como una transacción de gasto normal.
/// El monto llega precargado con la referencia y el usuario lo corrige si cambió.
Future<void> showPayFixedExpenseDialog(
  BuildContext context,
  FixedExpenseMonthItem item,
) {
  return showDialog(
    context: context,
    builder: (_) => _PayFixedExpenseDialog(item: item),
  );
}

class _PayFixedExpenseDialog extends StatefulWidget {
  final FixedExpenseMonthItem item;
  const _PayFixedExpenseDialog({required this.item});

  @override
  State<_PayFixedExpenseDialog> createState() => _PayFixedExpenseDialogState();
}

class _PayFixedExpenseDialogState extends State<_PayFixedExpenseDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late DateTime _date;
  String? _selectedCardId;
  String? _billingMonth;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: widget.item.reference.toStringAsFixed(2),
    );
    _date = DateTime.now();
    final cards = context.read<CreditCardCubit>().activeCards;
    final defaultId = widget.item.expense.defaultCardId;
    if (defaultId != null && cards.any((c) => c.id == defaultId)) {
      _selectedCardId = defaultId;
      final card = cards.firstWhere((c) => c.id == defaultId);
      _billingMonth = card.suggestFirstBillingMonth(_date);
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(today.year - 1, 1, 1),
      lastDate: today,
      locale: const Locale('es', 'PE'),
    );
    if (picked != null) {
      setState(() {
        _date = DateTime(picked.year, picked.month, picked.day, _date.hour, _date.minute);
        if (_selectedCardId != null) {
          final card = context.read<CreditCardCubit>().cardById(_selectedCardId);
          if (card != null) {
            _billingMonth = card.suggestFirstBillingMonth(_date);
          }
        }
      });
    }
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final authState = context.read<AuthCubit>().state;
    if (authState is! Authenticated) return;
    final user = authState.user;
    final expense = widget.item.expense;
    final amount = double.parse(_amountController.text.replaceAll(',', '.'));

    if (_selectedCardId != null && _billingMonth != null) {
      final purchase = CreditCardPurchaseEntity(
        id: const Uuid().v4(),
        cardId: _selectedCardId!,
        description: expense.name,
        categoryId: expense.categoryId,
        totalAmount: amount,
        installmentAmount: amount,
        installmentsCount: 1,
        firstBillingMonth: _billingMonth!,
        purchaseDate: _date,
        fixedExpenseId: expense.id,
        fixedExpensePeriod: widget.item.period,
        userId: user.id,
        createdBy: user.displayName ?? user.email,
        createdAt: DateTime.now(),
      );
      context.read<CreditCardCubit>().addPurchase(purchase);
    } else {
      final tx = TransactionEntity(
        id: const Uuid().v4(),
        amount: amount,
        description: expense.name,
        date: _date,
        categoryId: expense.categoryId,
        type: TransactionType.expense,
        userId: user.id,
        createdAt: DateTime.now(),
        createdBy: user.displayName ?? user.email,
        fixedExpenseId: expense.id,
        period: widget.item.period,
      );
      context.read<TransactionCubit>().addTransaction(tx);
    }
    Navigator.pop(context);

    final c = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${expense.name} registrado'),
        backgroundColor: c.surface,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final dateFmt = DateFormat("EEE d MMM yyyy", 'es_PE');
    final refText = item.usualMin != null
        ? 'Promedio de tus últimos pagos (rango S/ ${item.usualMin!.toStringAsFixed(0)}–${item.usualMax!.toStringAsFixed(0)})'
        : 'Monto aproximado declarado';

    return AlertDialog(
      title: Text('Pagar ${item.expense.name}'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _amountController,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Monto pagado (S/)',
                helperText: refText,
                helperMaxLines: 2,
              ),
              validator: (v) {
                final n = double.tryParse((v ?? '').replaceAll(',', '.'));
                return (n == null || n <= 0) ? 'Monto inválido' : null;
              },
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: _pickDate,
              child: InputDecorator(
                decoration: const InputDecoration(labelText: 'Fecha del pago'),
                child: Text(dateFmt.format(_date)),
              ),
            ),
            if (context.read<CreditCardCubit>().activeCards.isNotEmpty) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue: _selectedCardId,
                decoration: const InputDecoration(labelText: 'Pagado con'),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Saldo del mes (Banco)'),
                  ),
                  for (final card in context.read<CreditCardCubit>().activeCards)
                    DropdownMenuItem<String?>(
                      value: card.id,
                      child: Text('Tarjeta ${card.name} (1 cuota)'),
                    ),
                ],
                onChanged: (v) {
                  setState(() {
                    _selectedCardId = v;
                    if (v != null) {
                      final card = context.read<CreditCardCubit>().cardById(v);
                      _billingMonth = card?.suggestFirstBillingMonth(_date);
                    } else {
                      _billingMonth = null;
                    }
                  });
                },
              ),
              if (_billingMonth != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(
                      'Se cobra en cierre:',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const Spacer(),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.chevron_left, size: 18),
                      onPressed: () => setState(
                        () => _billingMonth = shiftPeriod(_billingMonth!, -1),
                      ),
                    ),
                    Text(
                      _billingMonth!,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.chevron_right, size: 18),
                      onPressed: () => setState(
                        () => _billingMonth = shiftPeriod(_billingMonth!, 1),
                      ),
                    ),
                  ],
                ),
              ],
            ],
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Corresponde a ${DateFormat('MMMM yyyy', 'es_PE').format(DateTime(int.parse(item.period.substring(0, 4)), int.parse(item.period.substring(5, 7))))}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(onPressed: _save, child: const Text('Registrar pago')),
      ],
    );
  }
}
