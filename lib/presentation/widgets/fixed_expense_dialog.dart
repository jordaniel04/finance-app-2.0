import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../domain/entities/category_entity.dart';
import '../../domain/entities/fixed_expense_entity.dart';
import '../../domain/entities/transaction_type.dart';
import '../../domain/services/fixed_expense_status.dart';
import '../blocs/auth_cubit.dart';
import '../blocs/auth_state.dart';
import '../blocs/credit_card_cubit.dart';
import '../blocs/fixed_expense_cubit.dart';
import '../blocs/transaction_cubit.dart';

/// Crea un gasto fijo (si [expense] es null) o edita/elimina uno existente.
Future<void> showFixedExpenseDialog(
  BuildContext context, {
  FixedExpenseEntity? expense,
}) {
  return showDialog(
    context: context,
    builder: (_) => _FixedExpenseDialog(expense: expense),
  );
}

class _FixedExpenseDialog extends StatefulWidget {
  final FixedExpenseEntity? expense;
  const _FixedExpenseDialog({this.expense});

  @override
  State<_FixedExpenseDialog> createState() => _FixedExpenseDialogState();
}

class _FixedExpenseDialogState extends State<_FixedExpenseDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late final TextEditingController _dayController;
  late String? _categoryId;
  late String? _defaultCardId;
  late bool _active;

  bool get _isEditing => widget.expense != null;

  @override
  void initState() {
    super.initState();
    final e = widget.expense;
    _nameController = TextEditingController(text: e?.name ?? '');
    _amountController = TextEditingController(
      text: e != null ? e.expectedAmount.toStringAsFixed(2) : '',
    );
    _dayController = TextEditingController(text: e?.dayOfMonth.toString() ?? '');
    _categoryId = e?.categoryId;
    _defaultCardId = e?.defaultCardId;
    _active = e?.active ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _dayController.dispose();
    super.dispose();
  }

  List<CategoryEntity> get _expenseCategories => context
      .read<TransactionCubit>()
      .allCategories
      .where((c) => c.type == TransactionType.expense)
      .toList();

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final authState = context.read<AuthCubit>().state;
    if (authState is! Authenticated) return;
    final user = authState.user;
    final now = DateTime.now();
    final e = widget.expense;

    final expense = FixedExpenseEntity(
      id: e?.id ?? const Uuid().v4(),
      name: _nameController.text.trim(),
      categoryId: _categoryId!,
      expectedAmount: double.parse(_amountController.text.replaceAll(',', '.')),
      dayOfMonth: int.parse(_dayController.text),
      startMonth: e?.startMonth ?? periodKey(now.year, now.month),
      endMonth: e?.endMonth,
      active: _isEditing ? _active : true,
      defaultCardId: _defaultCardId,
      createdBy: e?.createdBy ?? (user.displayName ?? user.email),
      createdAt: e?.createdAt ?? now,
    );

    context.read<FixedExpenseCubit>().save(expense);
    Navigator.pop(context);
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Eliminar gasto fijo?'),
        content: const Text(
          'Se quita de la lista de compromisos. Los pagos ya registrados se conservan como gastos normales.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    context.read<FixedExpenseCubit>().delete(widget.expense!.id);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final categories = _expenseCategories;
    return AlertDialog(
      title: Text(_isEditing ? 'Editar gasto fijo' : 'Nuevo gasto fijo'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Nombre (ej. Luz, Celular)'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Escribe un nombre' : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: categories.any((c) => c.id == _categoryId) ? _categoryId : null,
                decoration: const InputDecoration(labelText: 'Categoría'),
                items: [
                  for (final c in categories)
                    DropdownMenuItem(value: c.id, child: Text(c.name)),
                ],
                onChanged: (v) => setState(() => _categoryId = v),
                validator: (v) => v == null ? 'Elige una categoría' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Monto aproximado (S/)',
                  helperText: 'Referencia: cada pago puede variar',
                ),
                validator: (v) {
                  final n = double.tryParse((v ?? '').replaceAll(',', '.'));
                  return (n == null || n <= 0) ? 'Monto inválido' : null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _dayController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Día de vencimiento (1–31)',
                ),
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  return (n == null || n < 1 || n > 31) ? 'Entre 1 y 31' : null;
                },
              ),
              if (context.read<CreditCardCubit>().activeCards.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: context
                          .read<CreditCardCubit>()
                          .activeCards
                          .any((c) => c.id == _defaultCardId)
                      ? _defaultCardId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Medio de pago habitual',
                    helperText: 'Ej. débito automático con CMR',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Saldo del mes (Banco)'),
                    ),
                    for (final card in context.read<CreditCardCubit>().activeCards)
                      DropdownMenuItem<String?>(
                        value: card.id,
                        child: Text('Tarjeta ${card.name}'),
                      ),
                  ],
                  onChanged: (v) => setState(() => _defaultCardId = v),
                ),
              ],
              if (_isEditing) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Activo'),
                  subtitle: const Text('Inactivo = no aparece en compromisos del mes'),
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (_isEditing)
          TextButton(
            onPressed: _confirmDelete,
            child: const Text('Eliminar', style: TextStyle(color: Colors.red)),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(onPressed: _save, child: const Text('Guardar')),
      ],
    );
  }
}

/// Formato corto para fechas de vencimiento, ej. "5 dic".
String shortDueDate(DateTime d) => DateFormat('d MMM', 'es_PE').format(d);
