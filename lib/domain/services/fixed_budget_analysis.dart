import '../entities/transaction_entity.dart';
import '../entities/transaction_type.dart';
import 'fixed_expense_status.dart';

/// Grupo de gasto fijo para comparar contra los rangos orientativos.
enum Rubro { vivienda, servicios, comunicacion, suscripciones, otros }

enum RangeStatus { ok, warning, alert, unknown }

/// Rango orientativo de un rubro, en % del ingreso base.
/// [max] = hasta dónde es normal (verde). [alert] = desde dónde es alerta (rojo).
/// Entre ambos, amarillo. Valores de la sección 2.4 de docs/mejoras_propuestas.md.
class RubroRange {
  final double max;
  final double alert;
  const RubroRange({required this.max, required this.alert});
}

const rubroRanges = <Rubro, RubroRange>{
  Rubro.vivienda: RubroRange(max: 30, alert: 35),
  Rubro.servicios: RubroRange(max: 10, alert: 12),
  Rubro.comunicacion: RubroRange(max: 6, alert: 8),
  Rubro.suscripciones: RubroRange(max: 3, alert: 4),
};

const totalFixedRange = RubroRange(max: 50, alert: 60);

/// Categorías que no son ingreso de trabajo: devoluciones de préstamos y préstamos recibidos.
const _nonSalaryIncomeCategories = {'inc_devolucion', 'inc_prestamo'};

/// Rubro de cada categoría de gasto fijo.
Rubro rubroOf(String categoryId) {
  switch (categoryId) {
    case 'exp_alquiler':
      return Rubro.vivienda;
    case 'exp_luz':
    case 'exp_agua':
    case 'exp_gas':
      return Rubro.servicios;
    case 'exp_celular':
    case 'exp_internet':
      return Rubro.comunicacion;
    case 'exp_programas_ia':
      return Rubro.suscripciones;
    default:
      return Rubro.otros;
  }
}

RangeStatus statusFor(double? percent, RubroRange? range) {
  if (percent == null || range == null) return RangeStatus.unknown;
  if (percent <= range.max) return RangeStatus.ok;
  if (percent <= range.alert) return RangeStatus.warning;
  return RangeStatus.alert;
}

class RubroUsage {
  final Rubro rubro;
  final double amount;
  final double? percent;
  final RubroRange? range;
  final RangeStatus status;

  const RubroUsage({
    required this.rubro,
    required this.amount,
    required this.percent,
    required this.range,
    required this.status,
  });
}

class FixedBudgetAnalysis {
  /// Suma de referencias de todos los fijos activos del mes (pagados o no).
  final double fixedTotal;

  /// Promedio de ingreso de los últimos 3 meses completos. Null si hay menos de 3 con ingreso.
  final double? incomeBase;

  /// Meses (`yyyy-MM`) que se promediaron. Vacío si no hay ingreso base.
  final List<String> incomeMonths;

  /// Ingreso varía más de 30 % entre el mayor y el menor de esos meses.
  final bool incomeVariable;

  final double? totalPercent;
  final RangeStatus totalStatus;
  final List<RubroUsage> rubros;

  const FixedBudgetAnalysis({
    required this.fixedTotal,
    required this.incomeBase,
    required this.incomeMonths,
    required this.incomeVariable,
    required this.totalPercent,
    required this.totalStatus,
    required this.rubros,
  });
}

/// Ingreso de trabajo de un mes (sin devoluciones de préstamos).
double monthSalaryIncome(Iterable<TransactionEntity> txs, int year, int month) {
  double sum = 0;
  for (final t in txs) {
    if (t.type != TransactionType.income) continue;
    if (t.date.year != year || t.date.month != month) continue;
    if (_nonSalaryIncomeCategories.contains(t.categoryId)) continue;
    sum += t.amount;
  }
  return sum;
}

/// Analiza el mes [year]/[month]: fijos del mes contra el ingreso de los 3 meses anteriores con datos.
FixedBudgetAnalysis analyzeFixedBudget({
  required List<FixedExpenseMonthItem> items,
  required List<TransactionEntity> transactions,
  required int year,
  required int month,
}) {
  final fixedTotal = items.fold(0.0, (s, i) => s + i.reference);

  // Últimos 3 meses anteriores al mes analizado que tengan ingreso > 0.
  final months = <(int, int)>[];
  var y = year;
  var m = month;
  for (var guard = 0; guard < 24 && months.length < 3; guard++) {
    m -= 1;
    if (m == 0) {
      m = 12;
      y -= 1;
    }
    if (monthSalaryIncome(transactions, y, m) > 0) months.add((y, m));
  }

  final hasBase = months.length == 3;
  final incomes = [for (final (yy, mm) in months) monthSalaryIncome(transactions, yy, mm)];
  final incomeBase = hasBase ? incomes.reduce((a, b) => a + b) / 3 : null;
  final variable = hasBase &&
      incomeBase! > 0 &&
      (incomes.reduce((a, b) => a > b ? a : b) - incomes.reduce((a, b) => a < b ? a : b)) /
              incomeBase >
          0.3;

  double pct(double amount) => incomeBase == null ? 0 : amount / incomeBase * 100;
  final totalPercent = incomeBase == null ? null : pct(fixedTotal);

  final byRubro = <Rubro, double>{};
  for (final i in items) {
    final r = rubroOf(i.expense.categoryId);
    byRubro[r] = (byRubro[r] ?? 0) + i.reference;
  }

  final rubros = <RubroUsage>[];
  for (final r in Rubro.values) {
    final amount = byRubro[r];
    if (amount == null) continue;
    final percent = incomeBase == null ? null : pct(amount);
    final range = rubroRanges[r];
    rubros.add(
      RubroUsage(
        rubro: r,
        amount: amount,
        percent: percent,
        range: range,
        status: statusFor(percent, range),
      ),
    );
  }

  return FixedBudgetAnalysis(
    fixedTotal: fixedTotal,
    incomeBase: incomeBase,
    incomeMonths: [for (final (yy, mm) in months) '$yy-${mm.toString().padLeft(2, '0')}'],
    incomeVariable: variable,
    totalPercent: totalPercent,
    totalStatus: statusFor(totalPercent, totalFixedRange),
    rubros: rubros,
  );
}
