import 'package:flutter_test/flutter_test.dart';
import 'package:finance_app_2_0/domain/entities/fixed_expense_entity.dart';
import 'package:finance_app_2_0/domain/entities/transaction_entity.dart';
import 'package:finance_app_2_0/domain/entities/transaction_type.dart';
import 'package:finance_app_2_0/domain/services/fixed_budget_analysis.dart';
import 'package:finance_app_2_0/domain/services/fixed_expense_status.dart';

TransactionEntity income(DateTime date, double amount, {String category = 'inc_sueldo'}) =>
    TransactionEntity(
      id: '$date-$amount-$category',
      amount: amount,
      description: '',
      date: date,
      categoryId: category,
      type: TransactionType.income,
      userId: 'u1',
    );

FixedExpenseMonthItem item(String categoryId, double reference) => FixedExpenseMonthItem(
      expense: FixedExpenseEntity(
        id: categoryId,
        name: categoryId,
        categoryId: categoryId,
        expectedAmount: reference,
        dayOfMonth: 5,
        startMonth: '2026-01',
      ),
      period: '2026-12',
      status: FixedPaymentStatus.pending,
      dueDate: DateTime(2026, 12, 5),
      reference: reference,
    );

void main() {
  // Ingresos de agosto, septiembre y octubre: 3000, 3000, 3000.
  final steady = [
    income(DateTime(2026, 8, 10), 3000),
    income(DateTime(2026, 9, 10), 3000),
    income(DateTime(2026, 10, 10), 3000),
  ];

  group('ingreso base', () {
    test('promedia los últimos 3 meses con ingreso anteriores al mes analizado', () {
      final a = analyzeFixedBudget(
        items: [item('exp_alquiler', 500)],
        transactions: steady,
        year: 2026,
        month: 11,
      );
      expect(a.incomeBase, 3000);
      expect(a.incomeMonths, ['2026-10', '2026-09', '2026-08']);
    });

    test('sin 3 meses con ingreso no hay ingreso base', () {
      final a = analyzeFixedBudget(
        items: [item('exp_alquiler', 500)],
        transactions: [income(DateTime(2026, 10, 10), 3000)],
        year: 2026,
        month: 11,
      );
      expect(a.incomeBase, isNull);
      expect(a.totalPercent, isNull);
      expect(a.totalStatus, RangeStatus.unknown);
    });

    test('devoluciones de préstamos no cuentan como ingreso de trabajo', () {
      final txs = [
        income(DateTime(2026, 8, 10), 3000),
        income(DateTime(2026, 9, 10), 3000),
        income(DateTime(2026, 10, 10), 3000),
        income(DateTime(2026, 10, 20), 900, category: 'inc_devolucion'),
      ];
      final a = analyzeFixedBudget(
        items: [item('exp_alquiler', 500)],
        transactions: txs,
        year: 2026,
        month: 11,
      );
      expect(a.incomeBase, 3000);
    });

    test('se cruza el año: enero toma noviembre y diciembre del año anterior', () {
      final txs = [
        income(DateTime(2025, 10, 10), 2000),
        income(DateTime(2025, 11, 10), 2000),
        income(DateTime(2025, 12, 10), 2000),
      ];
      final a = analyzeFixedBudget(
        items: [item('exp_alquiler', 500)],
        transactions: txs,
        year: 2026,
        month: 1,
      );
      expect(a.incomeMonths, ['2025-12', '2025-11', '2025-10']);
      expect(a.incomeBase, 2000);
    });

    test('marca ingreso variable si el mayor y el menor difieren más de 30 %', () {
      final txs = [
        income(DateTime(2026, 8, 10), 2000),
        income(DateTime(2026, 9, 10), 4000),
        income(DateTime(2026, 10, 10), 3000),
      ];
      final a = analyzeFixedBudget(
        items: [item('exp_alquiler', 500)],
        transactions: txs,
        year: 2026,
        month: 11,
      );
      expect(a.incomeVariable, isTrue);
    });

    test('ingreso estable no se marca como variable', () {
      final a = analyzeFixedBudget(
        items: [item('exp_alquiler', 500)],
        transactions: steady,
        year: 2026,
        month: 11,
      );
      expect(a.incomeVariable, isFalse);
    });
  });

  group('porcentajes y rangos', () {
    test('vivienda 500 sobre 3000 da 16.7 % (verde)', () {
      final a = analyzeFixedBudget(
        items: [item('exp_alquiler', 500)],
        transactions: steady,
        year: 2026,
        month: 11,
      );
      final vivienda = a.rubros.single;
      expect(vivienda.rubro, Rubro.vivienda);
      expect(vivienda.percent, closeTo(16.67, 0.01));
      expect(vivienda.status, RangeStatus.ok);
    });

    test('vivienda entre 30 y 35 % es amarillo, sobre 35 es rojo', () {
      final amarillo = analyzeFixedBudget(
        items: [item('exp_alquiler', 960)], // 32 %
        transactions: steady,
        year: 2026,
        month: 11,
      );
      expect(amarillo.rubros.single.status, RangeStatus.warning);

      final rojo = analyzeFixedBudget(
        items: [item('exp_alquiler', 1100)], // 36.7 %
        transactions: steady,
        year: 2026,
        month: 11,
      );
      expect(rojo.rubros.single.status, RangeStatus.alert);
    });

    test('servicios, comunicación y suscripciones suman por rubro', () {
      final a = analyzeFixedBudget(
        items: [
          item('exp_luz', 50),
          item('exp_agua', 30),
          item('exp_gas', 30),
          item('exp_celular', 32),
          item('exp_internet', 89),
          item('exp_programas_ia', 80),
        ],
        transactions: steady,
        year: 2026,
        month: 11,
      );
      final byRubro = {for (final r in a.rubros) r.rubro: r.amount};
      expect(byRubro[Rubro.servicios], 110);
      expect(byRubro[Rubro.comunicacion], 121);
      expect(byRubro[Rubro.suscripciones], 80);
      expect(byRubro.containsKey(Rubro.vivienda), isFalse);
    });

    test('total de fijos por debajo de 50 % es verde', () {
      final a = analyzeFixedBudget(
        items: [item('exp_alquiler', 500), item('exp_luz', 50)],
        transactions: steady,
        year: 2026,
        month: 11,
      );
      expect(a.fixedTotal, 550);
      expect(a.totalPercent, closeTo(18.33, 0.01));
      expect(a.totalStatus, RangeStatus.ok);
    });

    test('total por encima de 60 % es rojo', () {
      final a = analyzeFixedBudget(
        items: [item('exp_alquiler', 1000), item('exp_luz', 900)],
        transactions: steady,
        year: 2026,
        month: 11,
      );
      expect(a.totalPercent, closeTo(63.3, 0.1));
      expect(a.totalStatus, RangeStatus.alert);
    });

    test('rubro "otros" se suma al total pero no tiene rango', () {
      final a = analyzeFixedBudget(
        items: [item('exp_otros', 100)],
        transactions: steady,
        year: 2026,
        month: 11,
      );
      expect(a.fixedTotal, 100);
      expect(a.rubros.single.rubro, Rubro.otros);
      expect(a.rubros.single.status, RangeStatus.unknown);
    });
  });
}

