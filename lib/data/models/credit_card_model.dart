import 'package:cloud_firestore/cloud_firestore.dart';
import '../../domain/entities/credit_card_entity.dart';

class CreditCardModel extends CreditCardEntity {
  const CreditCardModel({
    required super.id,
    required super.name,
    required super.closingDay,
    required super.dueDay,
    super.active,
    super.createdBy,
    super.createdAt,
  });

  factory CreditCardModel.fromMap(Map<String, dynamic> map, String id) {
    final createdAt = map['createdAt'];
    return CreditCardModel(
      id: id,
      name: map['name'] ?? '',
      closingDay: (map['closingDay'] ?? 20).toInt(),
      dueDay: (map['dueDay'] ?? 5).toInt(),
      active: map['active'] ?? true,
      createdBy: map['createdBy'] ?? '',
      createdAt: createdAt is Timestamp ? createdAt.toDate() : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'closingDay': closingDay,
      'dueDay': dueDay,
      'active': active,
      'createdBy': createdBy,
      if (createdAt != null) 'createdAt': Timestamp.fromDate(createdAt!),
    };
  }
}
