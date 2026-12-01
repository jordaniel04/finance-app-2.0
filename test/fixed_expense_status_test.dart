import 'package:flutter_test/flutter_test.dart';
import 'package:finance_app_2_0/domain/entities/fixed_expense_entity.dart';
import 'package:finance_app_2_0/domain/entities/transaction_entity.dart';
import 'package:finance_app_2_0/domain/entities/transaction_type.dart';
import 'package:finance_app_2_0/domain/services/fixed_expense_status.dart';

FixedExpenseEntity fixed({
  String id = 'f1',
  double expected = 60,
  int day = 10,
  String start = '2026-01',
  String? end,
  bool active = true,
}) =>
    FixedExpenseEntity(
      id: id,
      name: 'Luz',
      categoryId: 'exp_luz',
      expectedAmount: expected,
      dayOfMonth: day,
      startMonth: start,
      endMonth: end,
      active: active,
    );

TransactionEntity pay(String period, double amount, {String fixedId = 'f1', int day = 5}) =>
    TransactionEntity(
      id: 'tx-$period-$amount',
      amount: amount,
      description: 'Luz',
      date: DateTime(int.parse(period.substring(0, 4)), int.parse(period.substring(5, 7)), day),
      categoryId: 'exp_luz',
      type: TransactionType.expense,
      userId: 'u1',
      fixedExpenseId: fixedId,
      period: period,
    );

void main() {
  group('dueDateOf', () {
    test('día 31 en febrero usa el último día del mes', () {
      final due = dueDateOf(fixed(day: 31), 2026, 2);
      expect(due, DateTime(2026, 2, 28));
    });

    test('día normal se respeta', () {
      expect(dueDateOf(fixed(day: 15), 2026, 12), DateTime(2026, 12, 15));
    });
  });

  group('isActiveIn', () {
    test('inactivo no aplica', () {
      expect(isActiveIn(fixed(active: false), '2026-06'), isFalse);
    });

    test('antes de startMonth no aplica, desde startMonth sí', () {
      expect(isActiveIn(fixed(start: '2026-03'), '2026-02'), isFalse);
      expect(isActiveIn(fixed(start: '2026-03'), '2026-03'), isTrue);
    });

    test('después de endMonth no aplica', () {
      expect(isActiveIn(fixed(end: '2026-05'), '2026-05'), isTrue);
      expect(isActiveIn(fixed(end: '2026-05'), '2026-06'), isFalse);
    });
  });

  group('referenceAmount', () {
    test('sin pagos previos usa el monto aproximado', () {
      expect(referenceAmount(fixed(expected: 60), []), 60);
    });

    test('un solo pago previo sigue usando el monto aproximado', () {
      final prior = [pay('2026-05', 90)];
      expect(referenceAmount(fixed(expected: 60), prior), 60);
    });

    test('dos pagos previos: promedio', () {
      final prior = [pay('2026-06', 80), pay('2026-05', 60)];
      expect(referenceAmount(fixed(expected: 60), prior), 70);
    });

    test('más de tres pagos: promedio solo de los tres más recientes', () {
      final prior = [
        pay('2026-08', 100),
        pay('2026-07', 100),
        pay('2026-06', 100),
        pay('2026-05', 1000),
      ];
      expect(referenceAmount(fixed(expected: 60), prior), 100);
    });
  });

  group('buildMonth', () {
    test('pendiente antes del vencimiento, vencido después', () {
      final expenses = [fixed(day: 10)];
      final beforeDue = buildMonth(
        expenses: expenses,
        transactions: const [],
        year: 2026,
        month: 6,
        now: DateTime(2026, 6, 9),
      );
      expect(beforeDue.single.status, FixedPaymentStatus.pending);

      final afterDue = buildMonth(
        expenses: expenses,
        transactions: const [],
        year: 2026,
        month: 6,
        now: DateTime(2026, 6, 11),
      );
      expect(afterDue.single.status, FixedPaymentStatus.overdue);
    });

    test('pagado si existe transacción con el mismo fixedExpenseId y period', () {
      final items = buildMonth(
        expenses: [fixed()],
        transactions: [pay('2026-06', 75)],
        year: 2026,
        month: 6,
        now: DateTime(2026, 6, 30),
      );
      expect(items.single.isPaid, isTrue);
      expect(items.single.payment!.amount, 75);
    });

    test('un pago de otro mes no cuenta como pagado', () {
      final items = buildMonth(
        expenses: [fixed()],
        transactions: [pay('2026-05', 75)],
        year: 2026,
        month: 6,
        now: DateTime(2026, 6, 1),
      );
      expect(items.single.isPaid, isFalse);
    });

    test('pago de otro gasto fijo no cuenta', () {
      final items = buildMonth(
        expenses: [fixed(id: 'f1')],
        transactions: [pay('2026-06', 75, fixedId: 'f2')],
        year: 2026,
        month: 6,
        now: DateTime(2026, 6, 1),
      );
      expect(items.single.isPaid, isFalse);
    });

    test('marca "más alto de lo usual" con 2+ pagos previos y 20 % de más', () {
      final txs = [pay('2026-04', 60), pay('2026-05', 60), pay('2026-06', 90)];
      final items = buildMonth(
        expenses: [fixed()],
        transactions: txs,
        year: 2026,
        month: 6,
        now: DateTime(2026, 6, 30),
      );
      expect(items.single.higherThanUsual, isTrue);
      expect(items.single.usualMin, 60);
      expect(items.single.usualMax, 60);
    });

    test('pago normal no se marca como alto', () {
      final txs = [pay('2026-04', 60), pay('2026-05', 60), pay('2026-06', 65)];
      final items = buildMonth(
        expenses: [fixed()],
        transactions: txs,
        year: 2026,
        month: 6,
        now: DateTime(2026, 6, 30),
      );
      expect(items.single.higherThanUsual, isFalse);
    });

    test('el mes ordena por fecha de vencimiento', () {
      final items = buildMonth(
        expenses: [fixed(id: 'a', day: 20), fixed(id: 'b', day: 3)],
        transactions: const [],
        year: 2026,
        month: 6,
        now: DateTime(2026, 6, 1),
      );
      expect(items.map((i) => i.expense.id).toList(), ['b', 'a']);
    });
  });

  group('totalPending y upcomingUnpaid', () {
    final now = DateTime(2026, 6, 10, 8);
    final expenses = [
      fixed(id: 'pagado', day: 12, expected: 50),
      fixed(id: 'cerca', day: 15, expected: 80),
      fixed(id: 'lejos', day: 28, expected: 200),
      fixed(id: 'vencido', day: 2, expected: 30),
    ];
    final txs = [pay('2026-06', 55, fixedId: 'pagado')];
    final items = buildMonth(
      expenses: expenses,
      transactions: txs,
      year: 2026,
      month: 6,
      now: now,
    );

    test('total pendiente suma solo lo impago', () {
      expect(totalPending(items), 80 + 200 + 30);
    });

    test('próximos 7 días incluye impagos vencidos y próximos, no pagados ni lejanos', () {
      final upcoming = upcomingUnpaid(items, now).map((i) => i.expense.id).toSet();
      expect(upcoming, {'cerca', 'vencido'});
    });
  });
}
