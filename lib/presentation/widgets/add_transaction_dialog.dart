import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../core/utils/app_theme.dart';
import '../../core/utils/icon_map.dart';
import '../../domain/entities/credit_card_entity.dart';
import '../../domain/entities/credit_card_purchase_entity.dart';
import '../../domain/entities/savings_movement_entity.dart';
import '../../domain/entities/transaction_entity.dart';
import '../../domain/entities/transaction_type.dart';
import '../../domain/entities/category_entity.dart';
import '../blocs/credit_card_cubit.dart';
import '../blocs/credit_card_state.dart';
import '../blocs/savings_cubit.dart';
import '../blocs/transaction_cubit.dart';
import '../blocs/transaction_state.dart';
import '../blocs/auth_cubit.dart';
import '../blocs/auth_state.dart';

enum _PaymentSource { cash, card, savings }

class AddTransactionDialog extends StatefulWidget {
  final TransactionEntity? transaction;
  final Set<String>? allowedCategoryIds;
  final bool allowMoveToSavings;

  const AddTransactionDialog({
    super.key,
    this.transaction,
    this.allowedCategoryIds,
    this.allowMoveToSavings = true,
  });

  @override
  State<AddTransactionDialog> createState() => _AddTransactionDialogState();
}

class _AddTransactionDialogState extends State<AddTransactionDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final TextEditingController _descriptionController;
  late TransactionType _selectedType;
  CategoryEntity? _selectedCategory;
  late DateTime _selectedDate;

  // Medio de pago (solo al crear un gasto nuevo)
  _PaymentSource _paymentSource = _PaymentSource.cash;
  bool get _payWithCard => _paymentSource == _PaymentSource.card;
  String? _selectedCardId;
  int _installmentsCount = 1;
  final TextEditingController _installmentAmountController =
      TextEditingController();
  bool _installmentAmountEdited = false;
  String? _firstBillingMonth;

  bool get _isEditing => widget.transaction != null;
  static const _loanCategoryIds = {
    'exp_prestamo',
    'inc_prestamo',
    'inc_devolucion',
  };
  static const _savingsCategoryIds = {kSavingsWithdrawalCategoryId};

  bool get _isReadOnly =>
      _isEditing &&
      (widget.transaction!.loanId != null ||
          widget.transaction!.savingsMovementId != null ||
          widget.transaction!.cardPurchaseId != null ||
          widget.transaction!.cardSettlementPeriod != null ||
          _loanCategoryIds.contains(widget.transaction!.categoryId) ||
          _savingsCategoryIds.contains(widget.transaction!.categoryId));

  // Solo se puede mover a Ahorros un ingreso normal ya guardado (no uno
  // generado automáticamente por préstamos/ahorros, ni uno nuevo sin guardar).
  bool get _canMoveToSavings =>
      widget.allowMoveToSavings &&
      _isEditing &&
      !_isReadOnly &&
      widget.transaction!.type == TransactionType.income;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: _isEditing ? widget.transaction!.amount.toString() : '',
    );
    _descriptionController = TextEditingController(
      text: _isEditing ? widget.transaction!.description : '',
    );
    _selectedType =
        _isEditing ? widget.transaction!.type : TransactionType.expense;
    _selectedDate = _isEditing ? widget.transaction!.date : DateTime.now();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<TransactionCubit>().loadCategories();
    });
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    _installmentAmountController.dispose();
    super.dispose();
  }

  void _syncInstallmentAmount() {
    if (_installmentAmountEdited) return;
    final total = double.tryParse(_amountController.text.replaceAll(',', '.'));
    if (total != null && total > 0) {
      final each = total / _installmentsCount;
      _installmentAmountController.text = each.toStringAsFixed(2);
    } else {
      _installmentAmountController.text = '';
    }
  }

  void _syncBillingMonth(List<CreditCardEntity> cards) {
    if (cards.isEmpty) return;
    final card = cards.firstWhere(
      (c) => c.id == _selectedCardId,
      orElse: () => cards.first,
    );
    _selectedCardId = card.id;
    _firstBillingMonth = card.suggestFirstBillingMonth(_selectedDate);
  }

  Future<void> _selectDate() async {
    final c = AppColors.of(context);
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
      locale: const Locale('es', 'PE'),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
                primary: c.primary,
                surface: c.surface,
              ),
        ),
        child: child!,
      ),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
        if (_payWithCard) {
          final cards = context.read<CreditCardCubit>().activeCards;
          _syncBillingMonth(cards);
        }
      });
    }
  }

  InputDecoration _inputDecoration(String label, AppColors c) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: c.iconMuted),
      filled: true,
      fillColor: c.inputFill,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.inputBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.inputBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.primary),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return BlocBuilder<TransactionCubit, TransactionState>(
      builder: (context, state) {
        List<CategoryEntity> categories = [];
        if (state is TransactionLoaded) {
          categories = state.categories.where((cat) {
            if (cat.type != _selectedType) return false;
            final allowed = widget.allowedCategoryIds;
            if (allowed != null && !allowed.contains(cat.id)) return false;
            return true;
          }).toList();
          if (_isEditing && _selectedCategory == null) {
            try {
              _selectedCategory = categories
                  .firstWhere((cat) => cat.id == widget.transaction!.categoryId);
            } catch (_) {}
          }
        }
        if (_selectedCategory != null &&
            !categories.any((cat) => cat.id == _selectedCategory!.id)) {
          _selectedCategory = null;
        }

        return Dialog(
          backgroundColor: c.surface,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 420),
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Título
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _isReadOnly
                              ? 'Detalle de Transacción'
                              : _isEditing
                                  ? 'Editar Transacción'
                                  : 'Nueva Transacción',
                          style: TextStyle(
                              color: c.textPrimary,
                              fontSize: 20,
                              fontWeight: FontWeight.bold),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_canMoveToSavings)
                              IconButton(
                                icon: Icon(Icons.savings_outlined,
                                    color: c.primary),
                                tooltip: 'Mover a Ahorros',
                                onPressed: _moveToSavings,
                              ),
                            if (_isEditing && !_isReadOnly)
                              IconButton(
                                icon: const Icon(Icons.delete_outline,
                                    color: AppColors.danger),
                                onPressed: _deleteTransaction,
                              ),
                          ],
                        ),
                      ],
                    ),
                    if (_isReadOnly) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: c.primaryMuted,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.link_rounded,
                                size: 14, color: c.primary),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Generada automáticamente. Solo lectura.',
                                style: TextStyle(
                                    color: c.primary, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (_isEditing) ...[
                      const SizedBox(height: 4),
                      if (widget.transaction!.createdBy != null)
                        Text(
                          'Creado por ${widget.transaction!.createdBy!}${widget.transaction!.createdAt != null ? ' · ${DateFormat('d/M/yyyy HH:mm').format(widget.transaction!.createdAt!)}' : ''}',
                          style: TextStyle(color: c.textMuted, fontSize: 11),
                        ),
                      if (widget.transaction!.updatedBy != null && widget.transaction!.updatedAt != null)
                        Text(
                          'Editado por ${widget.transaction!.updatedBy!} · ${DateFormat('d/M/yyyy HH:mm').format(widget.transaction!.updatedAt!)}',
                          style: TextStyle(color: c.textMuted, fontSize: 11),
                        ),
                      const SizedBox(height: 4),
                    ],
                    const SizedBox(height: 20),

                    // Toggle tipo
                    Text('Tipo de Transacción',
                        style:
                            TextStyle(color: c.textSecondary, fontSize: 13)),
                    const SizedBox(height: 8),
                    _buildTypeToggle(c),
                    const SizedBox(height: 20),

                    // Categoría
                    DropdownButtonFormField<CategoryEntity>(
                      initialValue: _selectedCategory,
                      dropdownColor: c.surfaceVariant,
                      decoration: _inputDecoration('Categoría', c),
                      style: TextStyle(color: c.textPrimary),
                      icon: Icon(Icons.arrow_drop_down, color: c.iconMuted),
                      items: categories.map((cat) {
                        return DropdownMenuItem<CategoryEntity>(
                          value: cat,
                          child: Row(
                            children: [
                              Icon(
                                iconDataFromName(cat.iconName),
                                color: Color(cat.colorValue),
                                size: 20,
                              ),
                              const SizedBox(width: 12),
                              Text(cat.name,
                                  style: TextStyle(color: c.textPrimary)),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: _isReadOnly
                          ? null
                          : (value) =>
                              setState(() => _selectedCategory = value),
                      validator: _isReadOnly
                          ? null
                          : (value) =>
                              value == null ? 'Selecciona una categoría' : null,
                    ),
                    const SizedBox(height: 16),

                    // Monto
                    TextFormField(
                      controller: _amountController,
                      readOnly: _isReadOnly,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                            RegExp(r'^\d*\.?\d*')),
                      ],
                      onChanged: (_) {
                        if (_payWithCard && !_installmentAmountEdited) {
                          setState(_syncInstallmentAmount);
                        }
                      },
                      style: TextStyle(color: c.textPrimary, fontSize: 16),
                      decoration: _inputDecoration('Monto', c),
                      validator: _isReadOnly
                          ? null
                          : (value) {
                              if (value == null || value.isEmpty) {
                                return 'Ingresa un monto';
                              }
                              if (double.tryParse(value) == null) {
                                return 'Monto inválido';
                              }
                              return null;
                            },
                    ),
                    const SizedBox(height: 16),

                    // Descripción
                    TextFormField(
                      controller: _descriptionController,
                      readOnly: _isReadOnly,
                      style: TextStyle(color: c.textPrimary, fontSize: 16),
                      decoration: _inputDecoration('Descripción', c),
                      validator: _isReadOnly
                          ? null
                          : (value) =>
                              (value == null || value.isEmpty)
                                  ? 'Ingresa una descripción'
                                  : null,
                    ),
                    const SizedBox(height: 16),

                    // Fecha
                    InkWell(
                      onTap: _isReadOnly ? null : _selectDate,
                      borderRadius: BorderRadius.circular(12),
                      child: InputDecorator(
                        decoration: _inputDecoration('Fecha', c).copyWith(
                          suffixIcon: Icon(Icons.calendar_today_rounded,
                              color: c.iconMuted, size: 20),
                        ),
                        child: Text(
                          DateFormat('d/M/yyyy').format(_selectedDate),
                          style:
                              TextStyle(color: c.textPrimary, fontSize: 16),
                        ),
                      ),
                    ),
                    if (!_isEditing && _selectedType == TransactionType.expense)
                      _buildPaymentMethodSection(c),
                    const SizedBox(height: 24),

                    // Botones
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: Text(
                            _isReadOnly ? 'Cerrar' : 'Cancelar',
                            style: TextStyle(color: c.iconMuted),
                          ),
                        ),
                        if (!_isReadOnly) ...[
                          const SizedBox(width: 12),
                          ElevatedButton(
                            onPressed: _submitForm,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: c.primary,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 24, vertical: 12),
                            ),
                            child: Text(
                              _isEditing ? 'Actualizar' : 'Guardar',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTypeToggle(AppColors c) {
    return Container(
      decoration: BoxDecoration(
        color: c.inputFill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.inputBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: _TypeButton(
              label: 'Ingreso',
              isSelected: _selectedType == TransactionType.income,
              color: AppColors.income,
              onTap: _isReadOnly
                  ? () {}
                  : () => setState(() {
                        _selectedType = TransactionType.income;
                        _selectedCategory = null;
                      }),
            ),
          ),
          Expanded(
            child: _TypeButton(
              label: 'Gasto',
              isSelected: _selectedType == TransactionType.expense,
              color: AppColors.expense,
              onTap: _isReadOnly
                  ? () {}
                  : () => setState(() {
                        _selectedType = TransactionType.expense;
                        _selectedCategory = null;
                      }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentMethodSection(AppColors c) {
    return BlocBuilder<CreditCardCubit, CreditCardState>(
      builder: (context, ccState) {
        final cards = ccState is CreditCardLoaded
            ? ccState.activeCards
            : context.read<CreditCardCubit>().activeCards;
        final activeSource =
            (_paymentSource == _PaymentSource.card && cards.isEmpty)
                ? _PaymentSource.cash
                : _paymentSource;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            Text('Medio de pago',
                style: TextStyle(color: c.textSecondary, fontSize: 13)),
            const SizedBox(height: 8),
            SegmentedButton<_PaymentSource>(
              segments: [
                const ButtonSegment(
                  value: _PaymentSource.cash,
                  label: Text('Saldo del mes'),
                ),
                const ButtonSegment(
                  value: _PaymentSource.savings,
                  label: Text('Ahorros'),
                ),
                if (cards.isNotEmpty)
                  const ButtonSegment(
                    value: _PaymentSource.card,
                    label: Text('Tarjeta'),
                  ),
              ],
              selected: {activeSource},
              onSelectionChanged: (sel) {
                setState(() {
                  _paymentSource = sel.first;
                  if (_payWithCard) {
                    _installmentAmountEdited = false;
                    _syncBillingMonth(cards);
                    _syncInstallmentAmount();
                  }
                });
              },
            ),
            if (_paymentSource == _PaymentSource.savings) ...[
              const SizedBox(height: 8),
              Text(
                'Se descontará de Ahorros con esta categoría, sin restar del saldo del mes.',
                style: TextStyle(color: c.textMuted, fontSize: 12),
              ),
            ],
            if (_payWithCard) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: cards.any((x) => x.id == _selectedCardId)
                    ? _selectedCardId
                    : cards.first.id,
                dropdownColor: c.surfaceVariant,
                decoration: _inputDecoration('Tarjeta', c),
                style: TextStyle(color: c.textPrimary),
                items: cards
                    .map((card) => DropdownMenuItem(
                          value: card.id,
                          child: Text(card.name,
                              style: TextStyle(color: c.textPrimary)),
                        ))
                    .toList(),
                onChanged: (v) {
                  setState(() {
                    _selectedCardId = v;
                    _syncBillingMonth(cards);
                  });
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _installmentsCount,
                      dropdownColor: c.surfaceVariant,
                      decoration: _inputDecoration('Cuotas', c),
                      style: TextStyle(color: c.textPrimary),
                      items: const [1, 2, 3, 4, 6, 9, 12, 18, 24]
                          .map((n) => DropdownMenuItem(
                                value: n,
                                child: Text(n == 1 ? '1 cuota' : '$n cuotas',
                                    style: TextStyle(color: c.textPrimary)),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() {
                          _installmentsCount = v;
                          _installmentAmountEdited = false;
                          _syncInstallmentAmount();
                        });
                      },
                    ),
                  ),
                  if (_installmentsCount > 1) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _installmentAmountController,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                              RegExp(r'^\d*\.?\d{0,2}')),
                        ],
                        onChanged: (_) => _installmentAmountEdited = true,
                        style: TextStyle(color: c.textPrimary, fontSize: 15),
                        decoration: _inputDecoration('Monto cuota', c),
                        validator: (v) {
                          if (!_payWithCard) return null;
                          final n = double.tryParse((v ?? '').replaceAll(',', '.'));
                          return (n == null || n <= 0) ? 'Inválido' : null;
                        },
                      ),
                    ),
                  ],
                ],
              ),
              if (_firstBillingMonth != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text(
                      _installmentsCount == 1
                          ? 'Se paga en cierre:'
                          : '1ra cuota en cierre:',
                      style: TextStyle(color: c.textSecondary, fontSize: 12),
                    ),
                    const Spacer(),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.chevron_left, color: c.textPrimary, size: 18),
                      onPressed: () => setState(() =>
                          _firstBillingMonth = shiftPeriod(_firstBillingMonth!, -1)),
                    ),
                    Text(
                      _firstBillingMonth!,
                      style: TextStyle(
                        color: c.primary,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.chevron_right, color: c.textPrimary, size: 18),
                      onPressed: () => setState(() =>
                          _firstBillingMonth = shiftPeriod(_firstBillingMonth!, 1)),
                    ),
                  ],
                ),
              ],
            ],
          ],
        );
      },
    );
  }

  void _submitForm() {
    if (!_formKey.currentState!.validate()) return;
    final authState = context.read<AuthCubit>().state;
    if (authState is! Authenticated) return;

    final amount = double.parse(_amountController.text.replaceAll(',', '.'));
    final c = AppColors.of(context);

    if (!_isEditing &&
        _selectedType == TransactionType.expense &&
        _payWithCard &&
        _selectedCardId != null &&
        _firstBillingMonth != null) {
      final instAmount = _installmentsCount == 1
          ? amount
          : (double.tryParse(
                  _installmentAmountController.text.replaceAll(',', '.')) ??
              (amount / _installmentsCount));

      final purchase = CreditCardPurchaseEntity(
        id: const Uuid().v4(),
        cardId: _selectedCardId!,
        description: _descriptionController.text.trim(),
        categoryId: _selectedCategory!.id,
        totalAmount: amount,
        installmentAmount: instAmount,
        installmentsCount: _installmentsCount,
        firstBillingMonth: _firstBillingMonth!,
        purchaseDate: _selectedDate,
        userId: authState.user.id,
        createdBy: authState.user.displayName ?? authState.user.email,
        createdAt: DateTime.now(),
      );

      context.read<CreditCardCubit>().addPurchase(purchase);
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _installmentsCount == 1
                ? 'Compra registrada en tarjeta'
                : 'Compra en $_installmentsCount cuotas registrada en tarjeta',
            style: TextStyle(color: c.textPrimary),
          ),
          backgroundColor: c.surface,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      );
      return;
    }

    if (!_isEditing &&
        _selectedType == TransactionType.expense &&
        _paymentSource == _PaymentSource.savings) {
      final movementId = const Uuid().v4();
      final txId = const Uuid().v4();
      final actor = authState.user.displayName ?? authState.user.email;
      final desc = _descriptionController.text.trim();

      final movement = SavingsMovementEntity(
        id: movementId,
        type: SavingsMovementType.withdrawal,
        amount: amount,
        description: desc,
        date: _selectedDate,
        linkedTransactionId: txId,
        createdBy: actor,
      );

      final transaction = TransactionEntity(
        id: txId,
        amount: amount,
        description: desc,
        date: _selectedDate,
        categoryId: _selectedCategory!.id,
        type: TransactionType.expense,
        userId: authState.user.id,
        createdAt: DateTime.now(),
        createdBy: actor,
        savingsMovementId: movementId,
      );

      context.read<SavingsCubit>().addMovementWithTransaction(
            movement: movement,
            transaction: transaction,
          );
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gasto registrado desde Ahorros',
              style: TextStyle(color: c.textPrimary)),
          backgroundColor: c.surface,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      );
      return;
    }

    final transaction = TransactionEntity(
      id: _isEditing ? widget.transaction!.id : const Uuid().v4(),
      amount: amount,
      description: _descriptionController.text,
      date: _selectedDate,
      categoryId: _selectedCategory!.id,
      type: _selectedType,
      userId: _isEditing ? widget.transaction!.userId : authState.user.id,
      createdAt: _isEditing ? widget.transaction!.createdAt : DateTime.now(),
      createdBy: _isEditing ? widget.transaction!.createdBy : (authState.user.displayName ?? authState.user.email),
      updatedAt: _isEditing ? DateTime.now() : null,
      updatedBy: _isEditing ? (authState.user.displayName ?? authState.user.email) : null,
    );

    if (_isEditing) {
      context.read<TransactionCubit>().updateTransaction(transaction);
    } else {
      context.read<TransactionCubit>().addTransaction(transaction);
    }

    Navigator.pop(context);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _isEditing ? 'Transacción actualizada' : 'Transacción guardada',
          style: TextStyle(color: c.textPrimary),
        ),
        backgroundColor: c.surface,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  void _moveToSavings() {
    final c = AppColors.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text('Mover a Ahorros', style: TextStyle(color: c.textPrimary)),
        content: Text(
          'Este ingreso dejará de contar en tu balance mensual y pasará a tu '
          'saldo de Ahorros. ¿Continuar?',
          style: TextStyle(color: c.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancelar', style: TextStyle(color: c.iconMuted)),
          ),
          TextButton(
            onPressed: () {
              final tx = widget.transaction!;
              context.read<SavingsCubit>().addMovement(
                    SavingsMovementEntity(
                      id: const Uuid().v4(),
                      type: SavingsMovementType.deposit,
                      amount: tx.amount,
                      description: tx.description,
                      date: tx.date,
                      createdBy: tx.createdBy,
                    ),
                  );
              context.read<TransactionCubit>().deleteTransaction(tx.id);
              Navigator.pop(ctx);
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Movido a Ahorros',
                      style: TextStyle(color: c.textPrimary)),
                  backgroundColor: c.surface,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
              );
            },
            child: Text('Mover', style: TextStyle(color: c.primary)),
          ),
        ],
      ),
    );
  }

  void _deleteTransaction() {
    final c = AppColors.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title:
            Text('Eliminar', style: TextStyle(color: c.textPrimary)),
        content: Text(
          '¿Estás seguro de eliminar esta transacción?',
          style: TextStyle(color: c.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child:
                Text('Cancelar', style: TextStyle(color: c.iconMuted)),
          ),
          TextButton(
            onPressed: () {
              context
                  .read<TransactionCubit>()
                  .deleteTransaction(widget.transaction!.id);
              Navigator.pop(ctx);
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Transacción eliminada',
                      style: TextStyle(color: c.textPrimary)),
                  backgroundColor: c.surface,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
              );
            },
            child: const Text('Eliminar',
                style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
  }
}

class _TypeButton extends StatelessWidget {
  final String label;
  final bool isSelected;
  final Color color;
  final VoidCallback onTap;

  const _TypeButton({
    required this.label,
    required this.isSelected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            color: isSelected ? Colors.white : c.iconMuted,
            fontSize: 14,
          ),
        ),
      ),
    );
  }
}
