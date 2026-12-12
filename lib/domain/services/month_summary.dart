import '../entities/transaction_entity.dart';
import '../entities/transaction_type.dart';

/// Totales de un mes.
///
/// En el modo por defecto (Hogar / liquidez bancaria, [includeAllFundingSources] = false):
/// - Los gastos que salen de Ahorros ([TransactionEntity.isFundedFromSavings]) y las
///   compras con tarjeta ([TransactionEntity.isCreditCardPurchase]) no restan al saldo
///   bancario ni suman a [expenses]: se reportan aparte en [savingsSpending] y
///   [creditCardSpending].
/// - Los pagos de estado de cuenta de tarjeta ([TransactionEntity.isCardSettlement]) SÍ
///   restan del saldo bancario cuando efectivamente sale el dinero.
///
/// Con [includeAllFundingSources] = true (ej. espacio de negocio Leidy Personal):
/// - Todos los gastos reales (efectivo, Ahorros y Tarjeta) suman a [expenses] y afectan
///   [previousBalance] / [totalBalance] para reflejar ganancia o déficit real del negocio.
class MonthSummary {
  /// Todas las transacciones del mes (para el listado).
  final List<TransactionEntity> monthTransactions;

  /// Solo los gastos desde Ahorros del mes.
  final List<TransactionEntity> savingsTransactions;

  /// Solo las compras con tarjeta de crédito del mes.
  final List<TransactionEntity> creditCardTransactions;

  final double previousBalance;
  final double incomes;
  final double expenses;
  final double savingsSpending;
  final double creditCardSpending;
  final double todayIncomes;
  final double todayExpenses;

  const MonthSummary({
    required this.monthTransactions,
    required this.savingsTransactions,
    this.creditCardTransactions = const [],
    required this.previousBalance,
    required this.incomes,
    required this.expenses,
    required this.savingsSpending,
    this.creditCardSpending = 0,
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
  bool includeAllFundingSources = false,
}) {
  double previous = 0;
  double incomes = 0;
  double expenses = 0;
  double savingsSpending = 0;
  double creditCardSpending = 0;
  double todayIncomes = 0;
  double todayExpenses = 0;
  final monthList = <TransactionEntity>[];
  final savingsList = <TransactionEntity>[];
  final creditCardList = <TransactionEntity>[];

  for (final tx in transactions) {
    final isIncome = tx.type == TransactionType.income;
    final fromSavings = tx.isFundedFromSavings;
    final fromCreditCard = tx.isCreditCardPurchase;

    // En modo negocio (includeAllFundingSources), ignorar liquidaciones de tarjeta
    // porque las compras ya se contaron por su categoría real.
    if (includeAllFundingSources && tx.isCardSettlement) continue;

    final countsInBalance = includeAllFundingSources || tx.affectsCashBalance;

    final beforePeriod = tx.date.year < year ||
        (tx.date.year == year && tx.date.month < month);
    final inPeriod = tx.date.year == year && tx.date.month == month;
    final isToday = tx.date.year == now.year &&
        tx.date.month == now.month &&
        tx.date.day == now.day;

    if (beforePeriod && countsInBalance) {
      previous += isIncome ? tx.amount : -tx.amount;
    }

    if (inPeriod) {
      monthList.add(tx);
      if (fromSavings) {
        savingsSpending += tx.amount;
        savingsList.add(tx);
      }
      if (fromCreditCard) {
        creditCardSpending += tx.amount;
        creditCardList.add(tx);
      }

      if (countsInBalance) {
        if (isIncome) {
          incomes += tx.amount;
        } else {
          expenses += tx.amount;
        }
      }
    }

    if (isToday && countsInBalance) {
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
    creditCardTransactions: creditCardList,
    previousBalance: previous,
    incomes: incomes,
    expenses: expenses,
    savingsSpending: savingsSpending,
    creditCardSpending: creditCardSpending,
    todayIncomes: todayIncomes,
    todayExpenses: todayExpenses,
  );
}
