import 'package:equatable/equatable.dart';
import 'transaction_type.dart';

/// Categoría de los retiros de Ahorros que se gastan. Son gastos reales, pero el dinero
/// nunca pasó por el saldo general, así que se muestran aparte de Egresos.
const kSavingsWithdrawalCategoryId = 'exp_retiro_ahorro';

class TransactionEntity extends Equatable {
  final String id;
  final double amount;
  final String description;
  final DateTime date;
  final String categoryId;
  final TransactionType type;
  final String userId;
  final DateTime? createdAt;
  final String? createdBy;
  final DateTime? updatedAt;
  final String? updatedBy;
  final String? loanId;
  final String? savingsMovementId;

  /// Gasto fijo al que pertenece este pago (null si es un gasto normal).
  final String? fixedExpenseId;

  /// Mes que cubre el pago de un gasto fijo, formato `yyyy-MM`.
  final String? period;

  const TransactionEntity({
    required this.id,
    required this.amount,
    required this.description,
    required this.date,
    required this.categoryId,
    required this.type,
    required this.userId,
    this.createdAt,
    this.createdBy,
    this.updatedAt,
    this.updatedBy,
    this.loanId,
    this.savingsMovementId,
    this.fixedExpenseId,
    this.period,
  });

  /// Gasto que sale de Ahorros (no de Egresos ni del saldo general).
  bool get isFundedFromSavings => categoryId == kSavingsWithdrawalCategoryId;

  @override
  List<Object?> get props => [
    id,
    amount,
    description,
    date,
    categoryId,
    type,
    userId,
    createdAt,
    createdBy,
    updatedAt,
    updatedBy,
    loanId,
    savingsMovementId,
    fixedExpenseId,
    period,
  ];
}
