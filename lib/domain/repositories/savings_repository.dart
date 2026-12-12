import '../entities/savings_movement_entity.dart';
import '../entities/transaction_entity.dart';

/// Cambios a la transacción vinculada a un movimiento de Ahorros.
/// Se aplican como parte del mismo lote que el movimiento.
typedef LinkedTransactionUpdate = ({
  String id,
  double amount,
  String description,
  DateTime date,
  String? categoryId,
});

abstract class SavingsRepository {
  Stream<List<SavingsMovementEntity>> getMovements();

  /// Saldo actual de Ahorros (depósitos − retiros), leído una sola vez.
  Future<double> getBalance();
  Future<void> addMovement(SavingsMovementEntity movement);

  /// Crea un movimiento y su transacción vinculada en un solo lote (todo o nada).
  /// Lo usan los retiros (gasto) y "Dividir ingreso" (ingreso).
  Future<void> addMovementWithTransaction({
    required SavingsMovementEntity movement,
    required TransactionEntity transaction,
  });

  Future<void> updateMovement(SavingsMovementEntity movement);

  /// Actualiza un movimiento y, si tiene transacción vinculada, la sincroniza
  /// en el mismo lote.
  Future<void> updateMovementWithLinked({
    required SavingsMovementEntity movement,
    LinkedTransactionUpdate? linked,
  });

  Future<void> deleteMovement(String movementId);

  /// Cambia el tipo (depósito ↔ retiro) de un movimiento que no es de
  /// "Dividir ingreso". Quita o crea el gasto vinculado en el mismo lote.
  Future<void> changeMovementType({
    required SavingsMovementEntity movement,
    String? removeTransactionId,
    TransactionEntity? addTransaction,
  });

  /// Elimina un movimiento y su transacción vinculada en un solo lote.
  Future<void> deleteMovementWithLinked({
    required String movementId,
    String? linkedTransactionId,
  });

  Future<bool> verifyPin(String pin);
  Future<bool> hasPin();
  Future<void> setPin(String pin);
}
