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

const _savingsWithdrawalCategoryId = kSavingsWithdrawalCategoryId;
final _soles = NumberFormat.currency(locale: 'es_PE', symbol: 'S/.');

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

  /// Saldo actual de Ahorros, o 0 si todavía no cargó.
  double _currentBalance(BuildContext context) {
    final state = context.read<SavingsCubit>().state;
    return state is SavingsLoaded ? state.balance : 0;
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
                            onTap: () => m.loanId != null
                                ? _showLoanLocked(context)
                                : _showEditDialog(context, m, loaded.balance),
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
                                  onPressed: () => m.loanId != null
                                      ? _showLoanLocked(context)
                                      : _confirmDeleteMovement(context, m),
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

  /// Los movimientos de préstamos se controlan desde Préstamos: aquí son de solo lectura.
  void _showLoanLocked(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Gestiona este movimiento desde Préstamos.'),
        behavior: SnackBarBehavior.floating,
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
              // Movimiento y transacción vinculada se borran en un solo lote.
              context.read<SavingsCubit>().deleteMovementWithLinked(
                    movementId: m.id,
                    linkedTransactionId: m.linkedTransactionId,
                  );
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

  void _showEditDialog(
      BuildContext context, SavingsMovementEntity m, double balance) {
    showDialog(
      context: context,
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: context.read<SavingsCubit>()),
          BlocProvider.value(value: context.read<AuthCubit>()),
        ],
        child: _EditMovementDialog(movement: m, balance: balance),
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
          BlocProvider.value(value: context.read<AuthCubit>()),
        ],
        child: _WithdrawDialog(availableBalance: _currentBalance(context)),
      ),
    );
  }
}

// ─── Helpers de fecha y saldo compartidos por los diálogos ──────────────────

/// Abre el selector de fecha. No permite fechas futuras: un movimiento a
/// futuro distorsionaría el saldo actual.
Future<DateTime?> _pickSavingsDate(BuildContext context, DateTime current) {
  final today = DateTime.now();
  return showDatePicker(
    context: context,
    initialDate: current.isAfter(today) ? today : current,
    firstDate: DateTime(2000),
    lastDate: today,
    locale: const Locale('es', 'PE'),
  );
}

/// Cambia el día conservando la hora original, para no alterar el orden de
/// los movimientos del mismo día.
DateTime _withPickedDay(DateTime original, DateTime picked) => DateTime(
      picked.year,
      picked.month,
      picked.day,
      original.hour,
      original.minute,
    );

/// Saldo que tendría Ahorros si un movimiento pasa de (oldType, oldAmount)
/// a (newType, newAmount).
double _projectedBalance(
  double current,
  SavingsMovementType oldType,
  double oldAmount,
  SavingsMovementType newType,
  double newAmount,
) {
  double signed(SavingsMovementType type, double amount) =>
      type == SavingsMovementType.deposit ? amount : -amount;
  return current - signed(oldType, oldAmount) + signed(newType, newAmount);
}

class _SavingsDateField extends StatelessWidget {
  final DateTime date;
  final ValueChanged<DateTime> onChanged;

  const _SavingsDateField({required this.date, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: () async {
        final picked = await _pickSavingsDate(context, date);
        if (picked != null) onChanged(_withPickedDay(date, picked));
      },
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Fecha',
          suffixIcon: Icon(Icons.calendar_today_outlined, size: 18),
        ),
        child: Text(DateFormat('d/M/yyyy').format(date)),
      ),
    );
  }
}

// ─── Depositar ──────────────────────────────────────────────────────────────

class _DepositDialog extends StatefulWidget {
  const _DepositDialog();

  @override
  State<_DepositDialog> createState() => _DepositDialogState();
}

class _DepositDialogState extends State<_DepositDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  DateTime _date = DateTime.now();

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
            date: _date,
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
            const SizedBox(height: 12),
            _SavingsDateField(
              date: _date,
              onChanged: (d) => setState(() => _date = d),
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

// ─── Retirar ────────────────────────────────────────────────────────────────

class _WithdrawDialog extends StatefulWidget {
  final double availableBalance;

  const _WithdrawDialog({required this.availableBalance});

  @override
  State<_WithdrawDialog> createState() => _WithdrawDialogState();
}

class _WithdrawDialogState extends State<_WithdrawDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  DateTime _date = DateTime.now();
  String _selectedCategoryId = _savingsWithdrawalCategoryId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<TransactionCubit>().loadCategories();
    });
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
    final authState = context.read<AuthCubit>().state;
    final userId = authState is Authenticated ? authState.user.id : null;

    final movementId = const Uuid().v4();
    final transactionId = const Uuid().v4();

    // El retiro se ve como un gasto normal del mes (visible en Dashboard/Reportes),
    // y se resta del saldo de Ahorros — nunca se registra como ingreso.
    // Movimiento y gasto se guardan en un solo lote (todo o nada).
    context.read<SavingsCubit>().addMovementWithTransaction(
          movement: SavingsMovementEntity(
            id: movementId,
            type: SavingsMovementType.withdrawal,
            amount: amount,
            description: description,
            date: _date,
            linkedTransactionId: transactionId,
            createdBy: userId,
          ),
          transaction: TransactionEntity(
            id: transactionId,
            amount: amount,
            description: description,
            date: _date,
            categoryId: _selectedCategoryId,
            type: TransactionType.expense,
            userId: userId ?? '',
            createdAt: DateTime.now(),
            createdBy: userId,
            savingsMovementId: movementId,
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
              decoration: InputDecoration(
                labelText: 'Monto (S/.)',
                helperText: 'Disponible: ${_soles.format(widget.availableBalance)}',
              ),
              validator: (v) {
                final value = double.tryParse((v ?? '').replaceAll(',', '.'));
                if (value == null || value <= 0) return 'Ingresa un monto válido.';
                if (value > widget.availableBalance) {
                  return 'Saldo insuficiente en Ahorros.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descriptionController,
              decoration: const InputDecoration(
                labelText: '¿Para qué es? (obligatorio)',
                hintText: 'Ej. Muebles consultorio',
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Debes indicar el motivo del retiro.'
                  : null,
            ),
            const SizedBox(height: 12),
            BlocBuilder<TransactionCubit, TransactionState>(
              builder: (context, txState) {
                final cats = context
                    .read<TransactionCubit>()
                    .allCategories
                    .where((cat) => cat.type == TransactionType.expense)
                    .toList();
                if (cats.isEmpty) return const SizedBox.shrink();
                final effectiveId = cats.any((c) => c.id == _selectedCategoryId)
                    ? _selectedCategoryId
                    : _savingsWithdrawalCategoryId;
                return DropdownButtonFormField<String>(
                  initialValue: cats.any((c) => c.id == effectiveId)
                      ? effectiveId
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Categoría del gasto',
                    helperText: 'Ej. Útiles Terapias para que aparezca en su reporte.',
                    helperMaxLines: 2,
                  ),
                  items: cats
                      .map((cat) => DropdownMenuItem<String>(
                            value: cat.id,
                            child: Text(cat.name),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _selectedCategoryId = v);
                  },
                );
              },
            ),
            const SizedBox(height: 12),
            _SavingsDateField(
              date: _date,
              onChanged: (d) => setState(() => _date = d),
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

// ─── Editar ─────────────────────────────────────────────────────────────────

class _EditMovementDialog extends StatefulWidget {
  final SavingsMovementEntity movement;
  final double balance;

  const _EditMovementDialog({required this.movement, required this.balance});

  @override
  State<_EditMovementDialog> createState() => _EditMovementDialogState();
}

class _EditMovementDialogState extends State<_EditMovementDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final TextEditingController _descriptionController;
  late DateTime _date;
  late SavingsMovementType _type;
  String? _selectedCategoryId;

  /// Los depósitos de "Dividir ingreso" (o con gasto vinculado) no pueden
  /// convertirse en retiro: su ingreso del mes quedaría desligado.
  bool get _isLinkedDeposit =>
      widget.movement.splitTotalAmount != null ||
      (widget.movement.type == SavingsMovementType.deposit &&
          widget.movement.linkedTransactionId != null);

  @override
  void initState() {
    super.initState();
    _amountController =
        TextEditingController(text: widget.movement.amount.toString());
    _descriptionController =
        TextEditingController(text: widget.movement.description);
    _date = widget.movement.date;
    _type = widget.movement.type;
    if (widget.movement.type == SavingsMovementType.withdrawal &&
        widget.movement.linkedTransactionId != null) {
      final allTxs = context.read<TransactionCubit>().allTransactions;
      for (final tx in allTxs) {
        if (tx.id == widget.movement.linkedTransactionId) {
          _selectedCategoryId = tx.categoryId;
          break;
        }
      }
    }
    _selectedCategoryId ??= _savingsWithdrawalCategoryId;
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

    final projected = _projectedBalance(
        widget.balance, m.type, m.amount, _type, amount);
    if (projected < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Con este monto el saldo quedaría en ${_soles.format(projected)}.'),
        ),
      );
      return;
    }

    final cubit = context.read<SavingsCubit>();
    final typeChanged = _type != m.type;

    if (!typeChanged) {
      // Si tiene transacción vinculada, se sincroniza en el MISMO lote:
      // - "Dividir ingreso" (splitTotalAmount != null): el monto del mes es
      //   total - montoAhorros, para que la suma no cambie.
      // - Retiro simple: el monto del gasto es igual al del retiro.
      // La fecha y la descripción siempre se copian al gasto/ingreso vinculado.
      final linkedAmount =
          m.splitTotalAmount != null ? m.splitTotalAmount! - amount : amount;

      cubit.updateMovementWithLinked(
        movement: SavingsMovementEntity(
          id: m.id,
          type: m.type,
          amount: amount,
          description: description,
          date: _date,
          linkedTransactionId: m.linkedTransactionId,
          createdBy: m.createdBy,
          splitTotalAmount: m.splitTotalAmount,
        ),
        linked: m.linkedTransactionId == null
            ? null
            : (
                id: m.linkedTransactionId!,
                amount: linkedAmount,
                description: description,
                date: _date,
                categoryId: m.type == SavingsMovementType.withdrawal
                    ? _selectedCategoryId
                    : null,
              ),
      );
    } else {
      // Cambio de tipo: quita el gasto vinculado (retiro → depósito) o crea
      // uno nuevo (depósito → retiro), todo en un solo lote.
      final authState = context.read<AuthCubit>().state;
      final userId = authState is Authenticated ? authState.user.id : null;
      final newTransactionId = _type == SavingsMovementType.withdrawal
          ? const Uuid().v4()
          : null;

      cubit.changeMovementType(
        movement: SavingsMovementEntity(
          id: m.id,
          type: _type,
          amount: amount,
          description: description,
          date: _date,
          linkedTransactionId: newTransactionId,
          createdBy: m.createdBy,
        ),
        removeTransactionId:
            m.type == SavingsMovementType.withdrawal ? m.linkedTransactionId : null,
        addTransaction: newTransactionId == null
            ? null
            : TransactionEntity(
                id: newTransactionId,
                amount: amount,
                description: description,
                date: _date,
                categoryId: _selectedCategoryId ?? _savingsWithdrawalCategoryId,
                type: TransactionType.expense,
                userId: userId ?? '',
                createdAt: DateTime.now(),
                createdBy: userId,
                savingsMovementId: m.id,
              ),
      );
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
            if (_isLinkedDeposit)
              const Text(
                'Este depósito no se puede convertir en retiro porque '
                'está vinculado a un ingreso.',
                style: TextStyle(fontSize: 12),
              )
            else
              SegmentedButton<SavingsMovementType>(
                segments: const [
                  ButtonSegment(
                    value: SavingsMovementType.deposit,
                    label: Text('Depósito'),
                  ),
                  ButtonSegment(
                    value: SavingsMovementType.withdrawal,
                    label: Text('Retiro'),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: (s) => setState(() => _type = s.first),
              ),
            const SizedBox(height: 12),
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
            if (_type == SavingsMovementType.withdrawal) ...[
              const SizedBox(height: 12),
              Builder(
                builder: (context) {
                  final cats = context
                      .read<TransactionCubit>()
                      .allCategories
                      .where((cat) => cat.type == TransactionType.expense)
                      .toList();
                  if (cats.isEmpty) return const SizedBox.shrink();
                  return DropdownButtonFormField<String>(
                    initialValue: cats.any((c) => c.id == _selectedCategoryId)
                        ? _selectedCategoryId
                        : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Categoría del gasto'),
                    items: cats
                        .map((cat) => DropdownMenuItem<String>(
                              value: cat.id,
                              child: Text(cat.name),
                            ))
                        .toList(),
                    onChanged: (v) => setState(() => _selectedCategoryId = v),
                  );
                },
              ),
            ],
            const SizedBox(height: 12),
            _SavingsDateField(
              date: _date,
              onChanged: (d) => setState(() => _date = d),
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

// ─── Dividir ingreso ────────────────────────────────────────────────────────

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
  DateTime _date = DateTime.now();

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

    final transactionId = const Uuid().v4();
    final movementId = const Uuid().v4();

    // Ingreso del mes (visible en Dashboard/Reportes) y depósito a Ahorros
    // (invisible en Dashboard/Reportes) se guardan en un solo lote.
    // splitTotalAmount guarda el total original para recalcular el mes al editar.
    context.read<SavingsCubit>().addMovementWithTransaction(
          movement: SavingsMovementEntity(
            id: movementId,
            type: SavingsMovementType.deposit,
            amount: savingsAmount,
            description: description,
            date: _date,
            linkedTransactionId: transactionId,
            createdBy: userId,
            splitTotalAmount: total,
          ),
          transaction: TransactionEntity(
            id: transactionId,
            amount: total - savingsAmount,
            description: description,
            date: _date,
            categoryId: _selectedCategory!.id,
            type: TransactionType.income,
            userId: userId ?? '',
            createdAt: DateTime.now(),
            createdBy: userId,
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
                const SizedBox(height: 12),
                _SavingsDateField(
                  date: _date,
                  onChanged: (d) => setState(() => _date = d),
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
