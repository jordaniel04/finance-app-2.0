import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/app_theme.dart';
import '../../core/utils/icon_map.dart';
import '../../domain/entities/category_entity.dart';
import '../../domain/entities/savings_movement_entity.dart';
import '../../domain/entities/transaction_entity.dart';
import '../../domain/entities/transaction_type.dart';
import '../blocs/auth_cubit.dart';
import '../blocs/auth_state.dart';
import '../blocs/savings_cubit.dart';
import '../blocs/savings_state.dart';
import '../blocs/transaction_cubit.dart';
import '../blocs/transaction_state.dart';

const _savingsWithdrawalCategoryId = 'exp_retiro_ahorro';

class SavingsPage extends StatefulWidget {
  const SavingsPage({super.key});

  @override
  State<SavingsPage> createState() => _SavingsPageState();
}

class _SavingsPageState extends State<SavingsPage> {
  final _currencyFmt = NumberFormat.currency(locale: 'es_PE', symbol: 'S/.');
  bool _amountsVisible = false;

  @override
  void initState() {
    super.initState();
    context.read<SavingsCubit>().loadMovements();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ahorros'),
        actions: [
          IconButton(
            tooltip: _amountsVisible ? 'Ocultar montos' : 'Mostrar montos',
            icon: Icon(_amountsVisible
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined),
            onPressed: () =>
                setState(() => _amountsVisible = !_amountsVisible),
          ),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.extended(
            heroTag: 'fab_savings_split',
            onPressed: () => _showSplitDialog(context),
            icon: const Icon(Icons.call_split_rounded),
            label: const Text('Dividir ingreso'),
            backgroundColor: c.surfaceVariant,
            foregroundColor: c.textPrimary,
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              FloatingActionButton.extended(
                heroTag: 'fab_savings_withdraw',
                onPressed: () => _showWithdrawDialog(context),
                icon: const Icon(Icons.remove_circle_outline),
                label: const Text('Retirar'),
                backgroundColor: c.surfaceVariant,
                foregroundColor: c.textPrimary,
              ),
              const SizedBox(width: 12),
              FloatingActionButton.extended(
                heroTag: 'fab_savings_deposit',
                onPressed: () => _showDepositDialog(context),
                icon: const Icon(Icons.add),
                label: const Text('Depositar'),
              ),
            ],
          ),
        ],
      ),
      body: BlocBuilder<SavingsCubit, SavingsState>(
        builder: (context, state) {
          if (state is SavingsLoading || state is SavingsInitial) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state is SavingsError) {
            return Center(
              child: Text(state.message, style: TextStyle(color: c.textMuted)),
            );
          }

          final loaded = state as SavingsLoaded;

          return Column(
            children: [
              Container(
                margin: const EdgeInsets.all(16),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: c.surfaceBorder),
                ),
                child: Column(
                  children: [
                    Text('Saldo en Ahorros',
                        style: TextStyle(color: c.textMuted, fontSize: 13)),
                    const SizedBox(height: 8),
                    Text(
                      _amountsVisible
                          ? _currencyFmt.format(loaded.balance)
                          : '••••••',
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: loaded.movements.isEmpty
                    ? Center(
                        child: Text('Sin movimientos todavía.',
                            style: TextStyle(color: c.textMuted)),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 96),
                        itemCount: loaded.movements.length,
                        itemBuilder: (context, index) {
                          final m = loaded.movements[index];
                          final isDeposit =
                              m.type == SavingsMovementType.deposit;
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: (isDeposit
                                      ? AppColors.income
                                      : AppColors.expense)
                                  .withValues(alpha: 0.15),
                              child: Icon(
                                isDeposit
                                    ? Icons.arrow_downward_rounded
                                    : Icons.arrow_upward_rounded,
                                color: isDeposit
                                    ? AppColors.income
                                    : AppColors.expense,
                                size: 20,
                              ),
                            ),
                            onTap: () => _showEditDialog(context, m),
                            title: Text(m.description,
                                style: TextStyle(color: c.textPrimary)),
                            subtitle: Text(
                              DateFormat('dd MMM yyyy', 'es_PE').format(m.date),
                              style: TextStyle(color: c.textMuted, fontSize: 12),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _amountsVisible
                                      ? '${isDeposit ? '+' : '-'}${_currencyFmt.format(m.amount)}'
                                      : '••••••',
                                  style: TextStyle(
                                    color: isDeposit
                                        ? AppColors.income
                                        : AppColors.expense,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                IconButton(
                                  icon: Icon(Icons.delete_outline,
                                      size: 20, color: c.iconMuted),
                                  onPressed: () =>
                                      _confirmDeleteMovement(context, m),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _confirmDeleteMovement(BuildContext context, SavingsMovementEntity m) {
    final c = AppColors.of(context);
    final isWithdrawal = m.type == SavingsMovementType.withdrawal;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar movimiento'),
        content: Text(
          isWithdrawal
              ? 'Esto eliminará el retiro y también el gasto vinculado en '
                  'tus transacciones. ¿Continuar?'
              : '¿Eliminar este depósito de Ahorros?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () {
              context.read<SavingsCubit>().deleteMovement(m.id);
              if (m.linkedTransactionId != null) {
                context
                    .read<TransactionCubit>()
                    .deleteTransaction(m.linkedTransactionId!);
              }
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Movimiento eliminado',
                      style: TextStyle(color: c.textPrimary)),
                  backgroundColor: c.surface,
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            child: const Text('Eliminar', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
  }

  void _showEditDialog(BuildContext context, SavingsMovementEntity m) {
    showDialog(
      context: context,
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: context.read<SavingsCubit>()),
          BlocProvider.value(value: context.read<TransactionCubit>()),
        ],
        child: _EditMovementDialog(movement: m),
      ),
    );
  }

  void _showSplitDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: context.read<SavingsCubit>()),
          BlocProvider.value(value: context.read<TransactionCubit>()),
          BlocProvider.value(value: context.read<AuthCubit>()),
        ],
        child: const _SplitIncomeDialog(),
      ),
    );
  }

  void _showDepositDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => BlocProvider.value(
        value: context.read<SavingsCubit>(),
        child: const _DepositDialog(),
      ),
    );
  }

  void _showWithdrawDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: context.read<SavingsCubit>()),
          BlocProvider.value(value: context.read<TransactionCubit>()),
          BlocProvider.value(value: context.read<AuthCubit>()),
        ],
        child: const _WithdrawDialog(),
      ),
    );
  }
}

class _DepositDialog extends StatefulWidget {
  const _DepositDialog();

  @override
  State<_DepositDialog> createState() => _DepositDialogState();
}

class _DepositDialogState extends State<_DepositDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    final amount = double.parse(_amountController.text.replaceAll(',', '.'));
    final authState = context.read<AuthCubit>().state;
    final userId = authState is Authenticated ? authState.user.id : null;

    context.read<SavingsCubit>().addMovement(
          SavingsMovementEntity(
            id: const Uuid().v4(),
            type: SavingsMovementType.deposit,
            amount: amount,
            description: _descriptionController.text.trim(),
            date: DateTime.now(),
            createdBy: userId,
          ),
        );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Depositar en Ahorros'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
              ],
              decoration: const InputDecoration(labelText: 'Monto (S/.)'),
              validator: (v) {
                final value = double.tryParse((v ?? '').replaceAll(',', '.'));
                if (value == null || value <= 0) return 'Ingresa un monto válido.';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descriptionController,
              decoration: const InputDecoration(
                labelText: 'Descripción',
                hintText: 'Ej. Gratificación julio',
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Describe el origen.' : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Depositar')),
      ],
    );
  }
}

class _WithdrawDialog extends StatefulWidget {
  const _WithdrawDialog();

  @override
  State<_WithdrawDialog> createState() => _WithdrawDialogState();
}

class _WithdrawDialogState extends State<_WithdrawDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    final amount = double.parse(_amountController.text.replaceAll(',', '.'));
    final description = _descriptionController.text.trim();
    final authState = context.read<AuthCubit>().state;
    final userId = authState is Authenticated ? authState.user.id : null;

    final movementId = const Uuid().v4();
    final transactionId = const Uuid().v4();
    final now = DateTime.now();

    // El retiro se ve como un gasto normal del mes (visible en Dashboard/Reportes),
    // y se resta del saldo de Ahorros — nunca se registra como ingreso.
    context.read<TransactionCubit>().addTransaction(
          TransactionEntity(
            id: transactionId,
            amount: amount,
            description: description,
            date: now,
            categoryId: _savingsWithdrawalCategoryId,
            type: TransactionType.expense,
            userId: userId ?? '',
            createdAt: now,
            createdBy: userId,
            savingsMovementId: movementId,
          ),
        );

    context.read<SavingsCubit>().addMovement(
          SavingsMovementEntity(
            id: movementId,
            type: SavingsMovementType.withdrawal,
            amount: amount,
            description: description,
            date: now,
            linkedTransactionId: transactionId,
            createdBy: userId,
          ),
        );

    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Retirar de Ahorros'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
              ],
              decoration: const InputDecoration(labelText: 'Monto (S/.)'),
              validator: (v) {
                final value = double.tryParse((v ?? '').replaceAll(',', '.'));
                if (value == null || value <= 0) return 'Ingresa un monto válido.';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descriptionController,
              decoration: const InputDecoration(
                labelText: '¿Para qué es? (obligatorio)',
                hintText: 'Ej. Compra de celular',
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Debes indicar el motivo del retiro.'
                  : null,
            ),
            const SizedBox(height: 8),
            const Text(
              'Este monto se registrará como gasto del mes y se descontará de tus ahorros.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Retirar')),
      ],
    );
  }
}

class _EditMovementDialog extends StatefulWidget {
  final SavingsMovementEntity movement;
  const _EditMovementDialog({required this.movement});

  @override
  State<_EditMovementDialog> createState() => _EditMovementDialogState();
}

class _EditMovementDialogState extends State<_EditMovementDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final TextEditingController _descriptionController;

  @override
  void initState() {
    super.initState();
    _amountController =
        TextEditingController(text: widget.movement.amount.toString());
    _descriptionController =
        TextEditingController(text: widget.movement.description);
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    final amount = double.parse(_amountController.text.replaceAll(',', '.'));
    final description = _descriptionController.text.trim();
    final m = widget.movement;

    if (m.splitTotalAmount != null && amount > m.splitTotalAmount!) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El monto a Ahorros no puede superar el total original.'),
        ),
      );
      return;
    }

    context.read<SavingsCubit>().updateMovement(
          SavingsMovementEntity(
            id: m.id,
            type: m.type,
            amount: amount,
            description: description,
            date: m.date,
            linkedTransactionId: m.linkedTransactionId,
            createdBy: m.createdBy,
            splitTotalAmount: m.splitTotalAmount,
          ),
        );

    // Si tiene transacción vinculada, se mantiene sincronizada automáticamente:
    // - Si viene de "Dividir ingreso" (splitTotalAmount != null), el monto del
    //   mes se recalcula como total - montoAhorros, para que la suma no cambie.
    // - Si es un retiro simple, el monto del mes es igual al del retiro.
    if (m.linkedTransactionId != null) {
      final transactionCubit = context.read<TransactionCubit>();
      final linked = transactionCubit.allTransactions
          .where((t) => t.id == m.linkedTransactionId)
          .firstOrNull;
      if (linked != null) {
        final linkedAmount =
            m.splitTotalAmount != null ? m.splitTotalAmount! - amount : amount;
        transactionCubit.updateTransaction(
          TransactionEntity(
            id: linked.id,
            amount: linkedAmount,
            description: description,
            date: linked.date,
            categoryId: linked.categoryId,
            type: linked.type,
            userId: linked.userId,
            createdAt: linked.createdAt,
            createdBy: linked.createdBy,
            updatedAt: DateTime.now(),
            updatedBy: linked.createdBy,
            savingsMovementId: linked.savingsMovementId,
          ),
        );
      }
    }

    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final splitTotal = widget.movement.splitTotalAmount;
    return AlertDialog(
      title: const Text('Editar movimiento'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (splitTotal != null) ...[
              Text(
                'Este depósito viene de un ingreso dividido de '
                'S/.${splitTotal.toStringAsFixed(2)}. Si cambias el monto aquí, '
                'el monto del mes se ajustará automáticamente.',
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
              ],
              decoration: const InputDecoration(labelText: 'Monto (S/.)'),
              validator: (v) {
                final value = double.tryParse((v ?? '').replaceAll(',', '.'));
                if (value == null || value <= 0) return 'Ingresa un monto válido.';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descriptionController,
              decoration: const InputDecoration(labelText: 'Descripción'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Ingresa una descripción.' : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Guardar')),
      ],
    );
  }
}

class _SplitIncomeDialog extends StatefulWidget {
  const _SplitIncomeDialog();

  @override
  State<_SplitIncomeDialog> createState() => _SplitIncomeDialogState();
}

class _SplitIncomeDialogState extends State<_SplitIncomeDialog> {
  final _formKey = GlobalKey<FormState>();
  final _totalController = TextEditingController();
  final _savingsController = TextEditingController();
  final _descriptionController = TextEditingController();
  CategoryEntity? _selectedCategory;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<TransactionCubit>().loadCategories();
    });
  }

  @override
  void dispose() {
    _totalController.dispose();
    _savingsController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  double get _monthAmount {
    final total = double.tryParse(_totalController.text.replaceAll(',', '.')) ?? 0;
    final savings = double.tryParse(_savingsController.text.replaceAll(',', '.')) ?? 0;
    final result = total - savings;
    return result < 0 ? 0 : result;
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    final total = double.parse(_totalController.text.replaceAll(',', '.'));
    final savingsAmount = double.parse(_savingsController.text.replaceAll(',', '.'));
    final description = _descriptionController.text.trim();
    final authState = context.read<AuthCubit>().state;
    final userId = authState is Authenticated ? authState.user.id : null;
    final now = DateTime.now();

    final transactionId = const Uuid().v4();
    final movementId = const Uuid().v4();

    // Parte que queda en el flujo mensual (visible en Dashboard/Reportes).
    context.read<TransactionCubit>().addTransaction(
          TransactionEntity(
            id: transactionId,
            amount: total - savingsAmount,
            description: description,
            date: now,
            categoryId: _selectedCategory!.id,
            type: TransactionType.income,
            userId: userId ?? '',
            createdAt: now,
            createdBy: userId,
          ),
        );

    // Parte que va a Ahorros (invisible en Dashboard/Reportes). Guarda el
    // total original para poder recalcular el monto del mes si se edita.
    context.read<SavingsCubit>().addMovement(
          SavingsMovementEntity(
            id: movementId,
            type: SavingsMovementType.deposit,
            amount: savingsAmount,
            description: description,
            date: now,
            linkedTransactionId: transactionId,
            createdBy: userId,
            splitTotalAmount: total,
          ),
        );

    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<TransactionCubit, TransactionState>(
      builder: (context, state) {
        final categories = state is TransactionLoaded
            ? state.categories
                .where((cat) => cat.type == TransactionType.income)
                .toList()
            : <CategoryEntity>[];

        return AlertDialog(
          title: const Text('Dividir ingreso'),
          content: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _totalController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
                  ],
                  decoration: const InputDecoration(labelText: 'Monto total (S/.)'),
                  onChanged: (_) => setState(() {}),
                  validator: (v) {
                    final value = double.tryParse((v ?? '').replaceAll(',', '.'));
                    if (value == null || value <= 0) return 'Ingresa un monto válido.';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _savingsController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
                  ],
                  decoration:
                      const InputDecoration(labelText: '¿Cuánto va a Ahorros? (S/.)'),
                  onChanged: (_) => setState(() {}),
                  validator: (v) {
                    final total =
                        double.tryParse(_totalController.text.replaceAll(',', '.')) ?? 0;
                    final value = double.tryParse((v ?? '').replaceAll(',', '.'));
                    if (value == null || value < 0) return 'Ingresa un monto válido.';
                    if (value > total) return 'No puede superar el monto total.';
                    return null;
                  },
                ),
                const SizedBox(height: 8),
                Text('Al mes: S/.${_monthAmount.toStringAsFixed(2)}'),
                const SizedBox(height: 12),
                DropdownButtonFormField<CategoryEntity>(
                  initialValue: _selectedCategory,
                  decoration: const InputDecoration(labelText: 'Categoría'),
                  items: categories.map((cat) {
                    return DropdownMenuItem<CategoryEntity>(
                      value: cat,
                      child: Row(
                        children: [
                          Icon(iconDataFromName(cat.iconName), size: 18),
                          const SizedBox(width: 8),
                          Text(cat.name),
                        ],
                      ),
                    );
                  }).toList(),
                  onChanged: (value) => setState(() => _selectedCategory = value),
                  validator: (value) =>
                      value == null ? 'Selecciona una categoría' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'Descripción',
                    hintText: 'Ej. Gratificación julio',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Ingresa una descripción.'
                      : null,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(onPressed: _submit, child: const Text('Guardar')),
          ],
        );
      },
    );
  }
}
