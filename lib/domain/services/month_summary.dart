import '../entities/transaction_entity.dart';
import '../entities/transaction_type.dart';

/// Totales de un mes. Los gastos que salen de Ahorros (`exp_retiro_ahorro`) no restan
/// al saldo general ni suman a [expenses]: se reportan aparte en [savingsSpending].
class MonthSummary {
  /// Todas las transacciones del mes, incluidos los gastos desde Ahorros (para el listado).
  final List<TransactionEntity> monthTransactions;

  /// Solo los gastos desde Ahorros del mes.
  final List<TransactionEntity> savingsTransactions;

  final double previousBalance;
  final double incomes;
  final double expenses;
  final double savingsSpending;
  final double todayIncomes;
  final double todayExpenses;

  const MonthSummary({
    required this.monthTransactions,
    required this.savingsTransactions,
    required this.previousBalance,
    required this.incomes,
    required this.expenses,
    required this.savingsSpending,
    required this.todayIncomes,
    required this.todayExpenses,
  });

  double get totalBalance => previousBalance + incomes - expenses;
}

/// Resume [month]/[year] a partir de todas las transacciones cargadas.
/// [now] define qué cuenta como "hoy".
MonthSummary summarizeMonth({
  required Iterable<TransactionEntity> transactions,
  required int month,
  required int year,
  required DateTime now,
}) {
  double previous = 0;
  double incomes = 0;
  double expenses = 0;
  double savingsSpending = 0;
  double todayIncomes = 0;
  double todayExpenses = 0;
  final monthList = <TransactionEntity>[];
  final savingsList = <TransactionEntity>[];

  for (final tx in transactions) {
    final isIncome = tx.type == TransactionType.income;
    final fromSavings = tx.isFundedFromSavings;

    final beforePeriod = tx.date.year < year ||
        (tx.date.year == year && tx.date.month < month);
    final inPeriod = tx.date.year == year && tx.date.month == month;
    final isToday = tx.date.year == now.year &&
        tx.date.month == now.month &&
        tx.date.day == now.day;

    if (beforePeriod && !fromSavings) {
      previous += isIncome ? tx.amount : -tx.amount;
    }

    if (inPeriod) {
      monthList.add(tx);
      if (fromSavings) {
        savingsSpending += tx.amount;
        savingsList.add(tx);
      } else if (isIncome) {
        incomes += tx.amount;
      } else {
        expenses += tx.amount;
      }
    }

    if (isToday && !fromSavings) {
      if (isIncome) {
        todayIncomes += tx.amount;
      } else {
        todayExpenses += tx.amount;
      }
    }
  }

  return MonthSummary(
    monthTransactions: monthList,
    savingsTransactions: savingsList,
    previousBalance: previous,
    incomes: incomes,
    expenses: expenses,
    savingsSpending: savingsSpending,
    todayIncomes: todayIncomes,
    todayExpenses: todayExpenses,
  );
}
