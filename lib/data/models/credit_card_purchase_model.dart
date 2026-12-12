import 'package:cloud_firestore/cloud_firestore.dart';
import '../../domain/entities/credit_card_purchase_entity.dart';

class CreditCardPurchaseModel extends CreditCardPurchaseEntity {
  const CreditCardPurchaseModel({
    required super.id,
    required super.cardId,
    required super.description,
    required super.categoryId,
    required super.totalAmount,
    required super.installmentAmount,
    required super.installmentsCount,
    required super.firstBillingMonth,
    super.paidPeriods,
    required super.purchaseDate,
    super.fixedExpenseId,
    super.fixedExpensePeriod,
    required super.userId,
    super.createdBy,
    super.createdAt,
  });

  factory CreditCardPurchaseModel.fromMap(Map<String, dynamic> map, String id) {
    final purchaseDateVal = map['purchaseDate'];
    DateTime parsedPurchaseDate;
    if (purchaseDateVal is Timestamp) {
      parsedPurchaseDate = purchaseDateVal.toDate();
    } else if (purchaseDateVal is String) {
      parsedPurchaseDate = DateTime.tryParse(purchaseDateVal) ?? DateTime.now();
    } else {
      parsedPurchaseDate = DateTime.now();
    }

    final createdAtVal = map['createdAt'];
    final rawPaid = map['paidPeriods'] as List<dynamic>? ?? const [];

    return CreditCardPurchaseModel(
      id: id,
      cardId: map['cardId'] ?? '',
      description: map['description'] ?? '',
      categoryId: map['categoryId'] ?? '',
      totalAmount: (map['totalAmount'] as num?)?.toDouble() ?? 0.0,
      installmentAmount: (map['installmentAmount'] as num?)?.toDouble() ?? 0.0,
      installmentsCount: (map['installmentsCount'] as num?)?.toInt() ?? 1,
      firstBillingMonth: map['firstBillingMonth'] ?? '',
      paidPeriods: rawPaid.map((e) => e.toString()).toList(),
      purchaseDate: parsedPurchaseDate,
      fixedExpenseId: map['fixedExpenseId'] as String?,
      fixedExpensePeriod: map['fixedExpensePeriod'] as String?,
      userId: map['userId'] ?? '',
      createdBy: map['createdBy'] as String?,
      createdAt: createdAtVal is Timestamp ? createdAtVal.toDate() : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'cardId': cardId,
      'description': description,
      'categoryId': categoryId,
      'totalAmount': totalAmount,
      'installmentAmount': installmentAmount,
      'installmentsCount': installmentsCount,
      'firstBillingMonth': firstBillingMonth,
      'paidPeriods': paidPeriods,
      'purchaseDate': Timestamp.fromDate(purchaseDate),
      'userId': userId,
      if (fixedExpenseId != null) 'fixedExpenseId': fixedExpenseId,
      if (fixedExpensePeriod != null) 'fixedExpensePeriod': fixedExpensePeriod,
      if (createdBy != null) 'createdBy': createdBy,
      if (createdAt != null) 'createdAt': Timestamp.fromDate(createdAt!),
    };
  }
}
