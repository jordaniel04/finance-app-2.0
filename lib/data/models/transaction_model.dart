import 'package:cloud_firestore/cloud_firestore.dart';
import '../../domain/entities/transaction_entity.dart';
import '../../domain/entities/transaction_type.dart';

class TransactionModel extends TransactionEntity {
  const TransactionModel({
    required super.id,
    required super.amount,
    required super.description,
    required super.date,
    required super.categoryId,
    required super.type,
    required super.userId,
    super.createdAt,
    super.createdBy,
    super.updatedAt,
    super.updatedBy,
    super.loanId,
    super.savingsMovementId,
    super.fixedExpenseId,
    super.period,
    super.creditCardId,
    super.cardPurchaseId,
    super.installmentsCount,
    super.cardSettlementPeriod,
  });

  factory TransactionModel.fromMap(Map<String, dynamic> map, String id) {
    DateTime parsedDate;
    final dynamic dateValue = map['date'];

    if (dateValue is Timestamp) {
      parsedDate = dateValue.toDate();
    } else if (dateValue is String) {
      parsedDate = DateTime.tryParse(dateValue) ?? DateTime.now();
    } else if (dateValue is int) {
      parsedDate = DateTime.fromMillisecondsSinceEpoch(dateValue);
    } else {
      parsedDate = DateTime.now();
    }

    DateTime? parsedCreatedAt;
    final dynamic createdAtValue = map['createdAt'];
    if (createdAtValue is Timestamp) {
      parsedCreatedAt = createdAtValue.toDate();
    }

    DateTime? parsedUpdatedAt;
    final dynamic updatedAtValue = map['updatedAt'];
    if (updatedAtValue is Timestamp) {
      parsedUpdatedAt = updatedAtValue.toDate();
    }

    return TransactionModel(
      id: id,
      amount: (map['amount'] ?? 0.0).toDouble(),
      description: map['description'] ?? '',
      date: parsedDate,
      categoryId: map['categoryId'] ?? '',
      type: map['type'] == 'income'
          ? TransactionType.income
          : TransactionType.expense,
      userId: map['userId'] ?? '',
      createdAt: parsedCreatedAt,
      createdBy: map['createdBy'] as String?,
      updatedAt: parsedUpdatedAt,
      updatedBy: map['updatedBy'] as String?,
      loanId: map['loanId'] as String?,
      savingsMovementId: map['savingsMovementId'] as String?,
      fixedExpenseId: map['fixedExpenseId'] as String?,
      period: map['period'] as String?,
      creditCardId: map['creditCardId'] as String?,
      cardPurchaseId: map['cardPurchaseId'] as String?,
      installmentsCount: (map['installmentsCount'] as num?)?.toInt(),
      cardSettlementPeriod: map['cardSettlementPeriod'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'amount': amount,
      'description': description,
      'date': Timestamp.fromDate(date),
      'categoryId': categoryId,
      'type': type == TransactionType.income ? 'income' : 'expense',
      'userId': userId,
      if (createdAt != null) 'createdAt': Timestamp.fromDate(createdAt!),
      if (createdBy != null) 'createdBy': createdBy,
      if (updatedAt != null) 'updatedAt': Timestamp.fromDate(updatedAt!),
      if (updatedBy != null) 'updatedBy': updatedBy,
      if (loanId != null) 'loanId': loanId,
      if (savingsMovementId != null) 'savingsMovementId': savingsMovementId,
      if (fixedExpenseId != null) 'fixedExpenseId': fixedExpenseId,
      if (period != null) 'period': period,
      if (creditCardId != null) 'creditCardId': creditCardId,
      if (cardPurchaseId != null) 'cardPurchaseId': cardPurchaseId,
      if (installmentsCount != null) 'installmentsCount': installmentsCount,
      if (cardSettlementPeriod != null)
        'cardSettlementPeriod': cardSettlementPeriod,
    };
  }
}
