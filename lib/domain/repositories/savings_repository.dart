import '../entities/savings_movement_entity.dart';

abstract class SavingsRepository {
  Stream<List<SavingsMovementEntity>> getMovements();
  Future<void> addMovement(SavingsMovementEntity movement);
  Future<void> updateMovement(SavingsMovementEntity movement);
  Future<void> deleteMovement(String movementId);
  Future<bool> verifyPin(String pin);
  Future<bool> hasPin();
  Future<void> setPin(String pin);
}
