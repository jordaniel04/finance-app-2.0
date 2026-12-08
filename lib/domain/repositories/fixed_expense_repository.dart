import '../entities/fixed_expense_entity.dart';

abstract class FixedExpenseRepository {
  Stream<List<FixedExpenseEntity>> getFixedExpenses();

  /// Crea o reemplaza el gasto fijo (mismo id).
  Future<void> save(FixedExpenseEntity expense);

  /// Elimina solo la referencia. Los pagos ya registrados se conservan como gastos normales.
  Future<void> delete(String id);
}
