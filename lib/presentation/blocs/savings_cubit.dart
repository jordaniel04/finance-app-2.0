import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../domain/entities/savings_movement_entity.dart';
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

  Future<void> updateMovement(SavingsMovementEntity movement) async {
    try {
      await _repository.updateMovement(movement);
    } catch (_) {
      emit(const SavingsError('Error al actualizar el movimiento.'));
    }
  }

  Future<void> deleteMovement(String movementId) async {
    try {
      await _repository.deleteMovement(movementId);
    } catch (_) {
      emit(const SavingsError('Error al eliminar el movimiento.'));
    }
  }

  Future<bool> hasPin() => _repository.hasPin();

  Future<void> setPin(String pin) => _repository.setPin(pin);

  Future<bool> verifyPin(String pin) => _repository.verifyPin(pin);

  @override
  Future<void> close() {
    _subscription?.cancel();
    return super.close();
  }
}
