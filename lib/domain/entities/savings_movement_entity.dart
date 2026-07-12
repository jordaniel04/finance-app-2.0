import 'package:equatable/equatable.dart';

enum SavingsMovementType { deposit, withdrawal }

class SavingsMovementEntity extends Equatable {
  final String id;
  final SavingsMovementType type;
  final double amount;
  final String description;
  final DateTime date;
  final String? linkedTransactionId;
  final String? createdBy;
  // Monto total del ingreso original antes de dividir entre mes y ahorros.
  // Presente solo si este depósito nació de un "Dividir ingreso": permite
  // recalcular la transacción vinculada (total - amount) al editar este monto.
  final double? splitTotalAmount;

  const SavingsMovementEntity({
    required this.id,
    required this.type,
    required this.amount,
    required this.description,
    required this.date,
    this.linkedTransactionId,
    this.createdBy,
    this.splitTotalAmount,
  });

  @override
  List<Object?> get props => [
    id,
    type,
    amount,
    description,
    date,
    linkedTransactionId,
    createdBy,
    splitTotalAmount,
  ];
}
