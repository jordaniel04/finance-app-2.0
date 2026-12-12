import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../core/utils/app_theme.dart';
import '../../core/utils/icon_map.dart';
import '../../domain/entities/category_entity.dart';
import '../../domain/entities/credit_card_entity.dart';
import '../../domain/entities/credit_card_purchase_entity.dart';
import '../../domain/services/credit_card_statement.dart';
import '../blocs/auth_cubit.dart';
import '../blocs/auth_state.dart';
import '../blocs/credit_card_cubit.dart';
import '../blocs/credit_card_state.dart';
import '../blocs/transaction_cubit.dart';
import '../widgets/pay_card_statement_dialog.dart';

class CreditCardsPage extends StatefulWidget {
  final String? initialCardId;
  final String? initialPeriod;

  const CreditCardsPage({
    super.key,
    this.initialCardId,
    this.initialPeriod,
  });

  @override
  State<CreditCardsPage> createState() => _CreditCardsPageState();
}

class _CreditCardsPageState extends State<CreditCardsPage> {
  String? _selectedCardId;
  late String _selectedPeriod;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedCardId = widget.initialCardId;
    _selectedPeriod = widget.initialPeriod ??
        '${now.year}-${now.month.toString().padLeft(2, '0')}';
    context.read<CreditCardCubit>().load();
  }

  String _formatPeriod(String yyyyMm) {
    final parts = yyyyMm.split('-');
    final dt = DateTime(int.parse(parts[0]), int.parse(parts[1]), 1);
    final m = DateFormat.MMMM('es_PE').format(dt);
    final cap = m.isEmpty ? m : m[0].toUpperCase() + m.substring(1);
    return '$cap ${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fmt = NumberFormat.currency(locale: 'en_US', symbol: 'S/.', decimalDigits: 2);

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.surface,
        elevation: 0,
        title: Text(
          'Tarjetas de crédito',
          style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Agregar tarjeta',
            icon: Icon(Icons.add_card_rounded, color: c.primary),
            onPressed: () => _showCardDialog(context),
          ),
        ],
      ),
      body: BlocBuilder<CreditCardCubit, CreditCardState>(
        builder: (context, state) {
          if (state is CreditCardLoading || state is CreditCardInitial) {
            return Center(child: CircularProgressIndicator(color: c.primary));
          }
          if (state is CreditCardError) {
            return Center(
              child: Text(state.message, style: TextStyle(color: c.textSecondary)),
            );
          }
          final loaded = state as CreditCardLoaded;
          if (loaded.cards.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.credit_card_outlined, size: 52, color: c.textMuted),
                    const SizedBox(height: 12),
                    Text(
                      'Aún no tienes tarjetas registradas',
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Agrega tu tarjeta (ej. CMR) con su día de cierre y pago para llevar tus compras en cuotas, cargos automáticos y desgravamen sin duplicar gastos.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: c.textSecondary, fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => _showCardDialog(context),
                      icon: const Icon(Icons.add),
                      label: const Text('Agregar tarjeta'),
                    ),
                  ],
                ),
              ),
            );
          }

          final selectedCard = loaded.cardById(_selectedCardId) ?? loaded.cards.first;
          final statement = buildCardStatement(
            card: selectedCard,
            purchases: loaded.purchases,
            period: _selectedPeriod,
          );
          final categories = context.read<TransactionCubit>().allCategories;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Selector de tarjeta
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: loaded.cards.map((card) {
                    final isSelected = card.id == selectedCard.id;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(card.name),
                        selected: isSelected,
                        onSelected: (_) => setState(() => _selectedCardId = card.id),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),

              // Tarjeta resumen + botón editar
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: c.surfaceBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.credit_card_rounded, color: c.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                selectedCard.name,
                                style: TextStyle(
                                  color: c.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                'Cierre día ${selectedCard.closingDay} · Pago día ${selectedCard.dueDay}',
                                style: TextStyle(color: c.textMuted, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Editar tarjeta',
                          icon: Icon(Icons.edit_outlined, color: c.iconMuted, size: 20),
                          onPressed: () => _showCardDialog(context, card: selectedCard),
                        ),
                      ],
                    ),
                    const Divider(height: 20),
                    // Navegación de período del estado de cuenta
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          icon: Icon(Icons.chevron_left, color: c.textPrimary),
                          onPressed: () => setState(
                            () => _selectedPeriod = shiftPeriod(_selectedPeriod, -1),
                          ),
                        ),
                        Column(
                          children: [
                            Text(
                              'Estado de cuenta · ${_formatPeriod(_selectedPeriod)}',
                              style: TextStyle(
                                color: c.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            Text(
                              'Vence ${DateFormat('d MMM yyyy', 'es_PE').format(statement.dueDate)}',
                              style: TextStyle(color: c.textMuted, fontSize: 11),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: Icon(Icons.chevron_right, color: c.textPrimary),
                          onPressed: () => setState(
                            () => _selectedPeriod = shiftPeriod(_selectedPeriod, 1),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _MetricBox(
                            label: 'Por pagar este cierre',
                            value: fmt.format(statement.pendingAmount),
                            color: statement.pendingAmount > 0
                                ? AppColors.expense
                                : AppColors.income,
                            c: c,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _MetricBox(
                            label: 'Cuotas futuras',
                            value: fmt.format(statement.futureDebt),
                            color: c.textPrimary,
                            c: c,
                          ),
                        ),
                      ],
                    ),
                    if (statement.overduePriorDebt > 0) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.danger.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.warning_amber_rounded,
                                color: AppColors.danger, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Tienes ${fmt.format(statement.overduePriorDebt)} impagos en cierres anteriores.',
                                style: const TextStyle(
                                    color: AppColors.danger, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (statement.unpaidLines.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () =>
                              showPayCardStatementDialog(context, statement),
                          icon: const Icon(Icons.payments_outlined),
                          label: Text(
                            'Pagar estado de cuenta (${fmt.format(statement.pendingAmount)})',
                          ),
                        ),
                      ),
                    ] else if (statement.lines.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.check_circle_rounded,
                              color: AppColors.income, size: 18),
                          const SizedBox(width: 6),
                          Text(
                            'Cierre pagado (${fmt.format(statement.paidAmount)})',
                            style: const TextStyle(
                              color: AppColors.income,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Detalle de cuotas del cierre
              Text(
                'CONSUMOS EN ESTE CIERRE',
                style: TextStyle(
                  color: c.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(height: 8),
              if (statement.lines.isEmpty)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: c.surfaceBorder),
                  ),
                  child: Text(
                    'No hay cuotas programadas para ${_formatPeriod(_selectedPeriod)}.',
                    style: TextStyle(color: c.textMuted, fontSize: 13),
                    textAlign: TextAlign.center,
                  ),
                )
              else
                ...statement.lines.map(
                  (line) => _StatementLineTile(
                    line: line,
                    categories: categories,
                    onDeletePurchase: line.purchase.hasAnyPaidInstallment
                        ? null
                        : () => _confirmDeletePurchase(context, line.purchase),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmDeletePurchase(
    BuildContext context,
    CreditCardPurchaseEntity purchase,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Eliminar compra con tarjeta?'),
        content: Text(
          'Se eliminará "${purchase.description}" de la tarjeta y su transacción vinculada en Reportes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await context.read<CreditCardCubit>().deletePurchase(purchase.id);
    }
  }

  Future<void> _showCardDialog(
    BuildContext context, {
    CreditCardEntity? card,
  }) {
    return showDialog(
      context: context,
      builder: (_) => _CreditCardFormDialog(card: card),
    );
  }
}

class _MetricBox extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final AppColors c;

  const _MetricBox({
    required this.label,
    required this.value,
    required this.color,
    required this.c,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: c.textMuted, fontSize: 11)),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatementLineTile extends StatelessWidget {
  final StatementLine line;
  final List<CategoryEntity> categories;
  final VoidCallback? onDeletePurchase;

  const _StatementLineTile({
    required this.line,
    required this.categories,
    this.onDeletePurchase,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fmt = NumberFormat.currency(locale: 'en_US', symbol: 'S/.', decimalDigits: 2);
    final dateFmt = DateFormat('d MMM', 'es_PE');

    CategoryEntity? cat;
    for (final item in categories) {
      if (item.id == line.purchase.categoryId) {
        cat = item;
        break;
      }
    }

    final quotaText = line.slice.total > 1
        ? 'Cuota ${line.slice.index}/${line.slice.total}'
        : '1 cuota';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.surfaceBorder),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: (cat != null ? Color(cat.colorValue) : c.primary)
                .withValues(alpha: 0.16),
            child: Icon(
              cat != null ? iconDataFromName(cat.iconName) : Icons.credit_card,
              color: cat != null ? Color(cat.colorValue) : c.primary,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line.purchase.description,
                  style: TextStyle(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${cat?.name ?? 'Sin categoría'} · $quotaText · ${dateFmt.format(line.purchase.purchaseDate)}',
                  style: TextStyle(color: c.textMuted, fontSize: 11),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                fmt.format(line.slice.amount),
                style: TextStyle(
                  color: line.slice.isPaid ? AppColors.income : c.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              Text(
                line.slice.isPaid ? 'Pagada' : 'Pendiente',
                style: TextStyle(
                  color: line.slice.isPaid ? AppColors.income : c.textMuted,
                  fontSize: 10,
                ),
              ),
            ],
          ),
          if (onDeletePurchase != null)
            IconButton(
              tooltip: 'Eliminar compra',
              icon: Icon(Icons.delete_outline, color: c.iconMuted, size: 18),
              onPressed: onDeletePurchase,
            ),
        ],
      ),
    );
  }
}

class _CreditCardFormDialog extends StatefulWidget {
  final CreditCardEntity? card;
  const _CreditCardFormDialog({this.card});

  @override
  State<_CreditCardFormDialog> createState() => _CreditCardFormDialogState();
}

class _CreditCardFormDialogState extends State<_CreditCardFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _closingDayController;
  late final TextEditingController _dueDayController;
  late bool _active;

  bool get _isEditing => widget.card != null;

  @override
  void initState() {
    super.initState();
    final card = widget.card;
    _nameController = TextEditingController(text: card?.name ?? '');
    _closingDayController =
        TextEditingController(text: (card?.closingDay ?? 20).toString());
    _dueDayController =
        TextEditingController(text: (card?.dueDay ?? 5).toString());
    _active = card?.active ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _closingDayController.dispose();
    _dueDayController.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final authState = context.read<AuthCubit>().state;
    if (authState is! Authenticated) return;
    final user = authState.user;

    final entity = CreditCardEntity(
      id: widget.card?.id ?? const Uuid().v4(),
      name: _nameController.text.trim(),
      closingDay: int.parse(_closingDayController.text),
      dueDay: int.parse(_dueDayController.text),
      active: _active,
      createdBy: widget.card?.createdBy ?? (user.displayName ?? user.email),
      createdAt: widget.card?.createdAt ?? DateTime.now(),
    );

    context.read<CreditCardCubit>().saveCard(entity);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return AlertDialog(
      backgroundColor: c.surface,
      title: Text(
        _isEditing ? 'Editar tarjeta' : 'Nueva tarjeta',
        style: TextStyle(color: c.textPrimary),
      ),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Nombre de la tarjeta',
                hintText: 'Ej. CMR, BCP Visa',
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Ingresa un nombre' : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _closingDayController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Día de cierre',
                      helperText: '1–31',
                    ),
                    validator: (v) {
                      final n = int.tryParse(v ?? '');
                      return (n == null || n < 1 || n > 31) ? '1–31' : null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _dueDayController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Día de pago',
                      helperText: '1–31',
                    ),
                    validator: (v) {
                      final n = int.tryParse(v ?? '');
                      return (n == null || n < 1 || n > 31) ? '1–31' : null;
                    },
                  ),
                ),
              ],
            ),
            if (_isEditing) ...[
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Activa'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _save, child: const Text('Guardar')),
      ],
    );
  }
}
