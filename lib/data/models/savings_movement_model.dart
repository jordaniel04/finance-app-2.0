import 'package:cloud_firestore/cloud_firestore.dart';
import '../../domain/entities/savings_movement_entity.dart';

class SavingsMovementModel extends SavingsMovementEntity {
  const SavingsMovementModel({
    required super.id,
    required super.type,
    required super.amount,
    required super.description,
    required super.date,
    super.linkedTransactionId,
    super.createdBy,
    super.splitTotalAmount,
    super.loanId,
  });

  factory SavingsMovementModel.fromMap(Map<String, dynamic> map, String id) {
    DateTime parseDate(dynamic value) {
      if (value is Timestamp) return value.toDate();
      if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
      return DateTime.now();
    }

    final type = map['type'] == 'withdrawal'
        ? SavingsMovementType.withdrawal
        : SavingsMovementType.deposit;

    return SavingsMovementModel(
      id: id,
      type: type,
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      description: map['description'] as String? ?? '',
      date: parseDate(map['date']),
      linkedTransactionId: map['linkedTransactionId'] as String?,
      createdBy: map['createdBy'] as String?,
      splitTotalAmount: (map['splitTotalAmount'] as num?)?.toDouble(),
      loanId: map['loanId'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'type': type == SavingsMovementType.withdrawal ? 'withdrawal' : 'deposit',
      'amount': amount,
      'description': description,
      'date': Timestamp.fromDate(date),
      if (linkedTransactionId != null) 'linkedTransactionId': linkedTransactionId,
      if (createdBy != null) 'createdBy': createdBy,
      if (splitTotalAmount != null) 'splitTotalAmount': splitTotalAmount,
      if (loanId != null) 'loanId': loanId,
    };
  }
}
