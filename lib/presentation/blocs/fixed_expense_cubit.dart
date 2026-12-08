import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../domain/entities/fixed_expense_entity.dart';
import '../../domain/repositories/fixed_expense_repository.dart';
import 'fixed_expense_state.dart';

class FixedExpenseCubit extends Cubit<FixedExpenseState> {
  final FixedExpenseRepository _repository;
  StreamSubscription? _subscription;

  FixedExpenseCubit(this._repository) : super(FixedExpenseInitial());

  void loadFixedExpenses() {
    _subscription?.cancel();
    _subscription = _repository.getFixedExpenses().listen(
          (expenses) {
            final sorted = [...expenses]..sort((a, b) => a.name.compareTo(b.name));
            emit(FixedExpenseLoaded(sorted));
          },
          onError: (_) => emit(const FixedExpenseError('Error al cargar gastos fijos.')),
        );
  }

  Future<void> save(FixedExpenseEntity expense) async {
    try {
      await _repository.save(expense);
    } catch (_) {
      emit(const FixedExpenseError('Error al guardar el gasto fijo.'));
    }
  }

  Future<void> delete(String id) async {
    try {
      await _repository.delete(id);
    } catch (_) {
      emit(const FixedExpenseError('Error al eliminar el gasto fijo.'));
    }
  }

  @override
  Future<void> close() {
    _subscription?.cancel();
    return super.close();
  }
}
