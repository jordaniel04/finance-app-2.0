import 'package:cloud_firestore/cloud_firestore.dart';
import '../../domain/entities/fixed_expense_entity.dart';

class FixedExpenseModel extends FixedExpenseEntity {
  const FixedExpenseModel({
    required super.id,
    required super.name,
    required super.categoryId,
    required super.expectedAmount,
    required super.dayOfMonth,
    required super.startMonth,
    super.endMonth,
    super.active,
    super.defaultCardId,
    super.createdBy,
    super.createdAt,
  });

  factory FixedExpenseModel.fromMap(Map<String, dynamic> map, String id) {
    final createdAt = map['createdAt'];
    return FixedExpenseModel(
      id: id,
      name: map['name'] ?? '',
      categoryId: map['categoryId'] ?? '',
      expectedAmount: (map['expectedAmount'] ?? 0.0).toDouble(),
      dayOfMonth: (map['dayOfMonth'] ?? 1).toInt(),
      startMonth: map['startMonth'] ?? '',
      endMonth: map['endMonth'] as String?,
      active: map['active'] ?? true,
      defaultCardId: map['defaultCardId'] as String?,
      createdBy: map['createdBy'] ?? '',
      createdAt: createdAt is Timestamp ? createdAt.toDate() : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'categoryId': categoryId,
      'expectedAmount': expectedAmount,
      'dayOfMonth': dayOfMonth,
      'startMonth': startMonth,
      'active': active,
      'createdBy': createdBy,
      if (endMonth != null) 'endMonth': endMonth,
      if (defaultCardId != null) 'defaultCardId': defaultCardId,
      if (createdAt != null) 'createdAt': Timestamp.fromDate(createdAt!),
    };
  }
}
