import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../domain/entities/savings_movement_entity.dart';
import '../../domain/entities/transaction_entity.dart';
import '../../domain/repositories/savings_repository.dart';
import 'savings_state.dart';

class SavingsCubit extends Cubit<SavingsState> {
  final SavingsRepository _repository;
  StreamSubscription? _subscription;

  SavingsCubit(this._repository) : super(SavingsInitial());

  void loadMovements() {
    emit(SavingsLoading());
    _subscription?.cancel();
    _subscription = _repository.getMovements().listen(
          (movements) {
            final sorted = [...movements]
              ..sort((a, b) => b.date.compareTo(a.date));
            emit(SavingsLoaded(sorted));
          },
          onError: (_) =>
              emit(const SavingsError('Error al cargar los ahorros.')),
        );
  }

  Future<void> addMovement(SavingsMovementEntity movement) async {
    try {
      await _repository.addMovement(movement);
    } catch (_) {
      emit(const SavingsError('Error al registrar el movimiento.'));
    }
  }

  Future<void> addMovementWithTransaction({
    required SavingsMovementEntity movement,
    required TransactionEntity transaction,
  }) async {
    try {
      await _repository.addMovementWithTransaction(
        movement: movement,
        transaction: transaction,
      );
    } catch (_) {
      emit(const SavingsError('Error al registrar el movimiento.'));
    }
  }

  Future<void> updateMovementWithLinked({
    required SavingsMovementEntity movement,
    LinkedTransactionUpdate? linked,
  }) async {
    try {
      await _repository.updateMovementWithLinked(
        movement: movement,
        linked: linked,
      );
    } catch (_) {
      emit(const SavingsError('Error al actualizar el movimiento.'));
    }
  }

  Future<void> changeMovementType({
    required SavingsMovementEntity movement,
    String? removeTransactionId,
    TransactionEntity? addTransaction,
  }) async {
    try {
      await _repository.changeMovementType(
        movement: movement,
        removeTransactionId: removeTransactionId,
        addTransaction: addTransaction,
      );
    } catch (_) {
      emit(const SavingsError('Error al cambiar el tipo de movimiento.'));
    }
  }

  Future<void> deleteMovementWithLinked({
    required String movementId,
    String? linkedTransactionId,
  }) async {
    try {
      await _repository.deleteMovementWithLinked(
        movementId: movementId,
        linkedTransactionId: linkedTransactionId,
      );
    } catch (_) {
      emit(const SavingsError('Error al eliminar el movimiento.'));
    }
  }

  Future<double> getBalance() => _repository.getBalance();

  Future<bool> hasPin() => _repository.hasPin();

  Future<void> setPin(String pin) => _repository.setPin(pin);

  Future<bool> verifyPin(String pin) => _repository.verifyPin(pin);

  @override
  Future<void> close() {
    _subscription?.cancel();
    return super.close();
  }
}
