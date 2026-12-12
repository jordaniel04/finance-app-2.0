import 'package:flutter_test/flutter_test.dart';
import 'package:finance_app_2_0/domain/entities/transaction_entity.dart';
import 'package:finance_app_2_0/domain/entities/transaction_type.dart';
import 'package:finance_app_2_0/domain/services/month_summary.dart';

TransactionEntity tx({
  required DateTime date,
  required double amount,
  String category = 'exp_comida',
  TransactionType type = TransactionType.expense,
  String description = '',
}) =>
    TransactionEntity(
      id: '${date.toIso8601String()}-$amount-$category-$description',
      amount: amount,
      description: description,
      date: date,
      categoryId: category,
      type: type,
      userId: 'u1',
    );

void main() {
  final now = DateTime(2026, 12, 1, 10);

  group('gastos desde Ahorros', () {
    test('no restan al saldo general ni suman a Egresos del mes', () {
      final s = summarizeMonth(
        transactions: [
          tx(date: DateTime(2026, 11, 3), amount: 100, type: TransactionType.income, category: 'inc_sueldo'),
          tx(date: DateTime(2026, 11, 10), amount: 2500, category: 'exp_retiro_ahorro'),
        ],
        month: 11,
        year: 2026,
        now: now,
      );
      expect(s.incomes, 100);
      expect(s.expenses, 0);
      expect(s.savingsSpending, 2500);
      expect(s.totalBalance, 100);
    });

    test('aparecen en el listado del mes y en su propio total', () {
      final s = summarizeMonth(
        transactions: [
          tx(date: DateTime(2026, 11, 10), amount: 300, category: 'exp_retiro_ahorro', description: 'Maletas'),
          tx(date: DateTime(2026, 11, 11), amount: 40, description: 'Almuerzo'),
        ],
        month: 11,
        year: 2026,
        now: now,
      );
      expect(s.monthTransactions.length, 2);
      expect(s.savingsTransactions.single.description, 'Maletas');
      expect(s.expenses, 40);
    });

    test('un gasto normal sí resta al saldo y a Egresos', () {
      final s = summarizeMonth(
        transactions: [
          tx(date: DateTime(2026, 11, 3), amount: 500, category: 'exp_alquiler'),
        ],
        month: 11,
        year: 2026,
        now: now,
      );
      expect(s.expenses, 500);
      expect(s.totalBalance, -500);
    });

    test('un retiro de meses anteriores no arrastra saldo al mes siguiente', () {
      final s = summarizeMonth(
        transactions: [
          tx(date: DateTime(2026, 10, 5), amount: 2000, category: 'exp_retiro_ahorro'),
          tx(date: DateTime(2026, 10, 1), amount: 1000, type: TransactionType.income, category: 'inc_sueldo'),
        ],
        month: 11,
        year: 2026,
        now: now,
      );
      expect(s.previousBalance, 1000);
      expect(s.totalBalance, 1000);
    });

    test('no cuenta como gasto de hoy', () {
      final s = summarizeMonth(
        transactions: [
          tx(date: DateTime(2026, 12, 1, 8), amount: 150, category: 'exp_retiro_ahorro'),
          tx(date: DateTime(2026, 12, 1, 9), amount: 20),
        ],
        month: 12,
        year: 2026,
        now: now,
      );
      expect(s.todayExpenses, 20);
      expect(s.savingsSpending, 150);
    });
  });

  group('tarjetas de crédito y Ahorros categorizados', () {
    test('compra con tarjeta no resta del banco en el mes de compra, pero el pago del cierre sí', () {
      final ingreso = tx(
        date: DateTime(2026, 12, 1),
        amount: 4000,
        type: TransactionType.income,
        category: 'inc_sueldo',
      );
      final compraMueble = TransactionEntity(
        id: 'tx_mueble',
        amount: 1200,
        description: 'Mueble consultorio',
        date: DateTime(2026, 12, 10),
        categoryId: 'exp_utiles_terapias',
        type: TransactionType.expense,
        userId: 'u1',
        creditCardId: 'cmr',
        cardPurchaseId: 'p_mueble',
        installmentsCount: 6,
      );
      final pagoCierre = TransactionEntity(
        id: 'tx_pago_cmr',
        amount: 200,
        description: 'Pago CMR (2027-01)',
        date: DateTime(2027, 1, 5),
        categoryId: kCardSettlementCategoryId,
        type: TransactionType.expense,
        userId: 'u1',
        creditCardId: 'cmr',
        cardSettlementPeriod: '2027-01',
      );

      final dec = summarizeMonth(
        transactions: [ingreso, compraMueble, pagoCierre],
        month: 12,
        year: 2026,
        now: DateTime(2026, 12, 15),
      );
      expect(dec.expenses, 0);
      expect(dec.creditCardSpending, 1200);
      expect(dec.totalBalance, 4000);
      expect(compraMueble.countsInCategoryReports, isTrue);

      final jan = summarizeMonth(
        transactions: [ingreso, compraMueble, pagoCierre],
        month: 1,
        year: 2027,
        now: DateTime(2027, 1, 10),
      );
      expect(jan.previousBalance, 4000);
      expect(jan.expenses, 200);
      expect(jan.totalBalance, 3800);
      expect(pagoCierre.countsInCategoryReports, isFalse);
    });

    test('retiro de Ahorros con categoría Terapias no resta del banco del hogar, pero sí genera déficit en Leidy Personal', () {
      final ingresoTerapias = tx(
        date: DateTime(2026, 12, 5),
        amount: 800,
        type: TransactionType.income,
        category: 'inc_terapias',
      );
      final muebleDesdeAhorros = TransactionEntity(
        id: 'tx_carpintero',
        amount: 1000,
        description: 'Carpintero consultorio',
        date: DateTime(2026, 12, 8),
        categoryId: 'exp_utiles_terapias',
        type: TransactionType.expense,
        userId: 'u1',
        savingsMovementId: 'mov_1',
      );

      final hogar = summarizeMonth(
        transactions: [ingresoTerapias, muebleDesdeAhorros],
        month: 12,
        year: 2026,
        now: now,
      );
      expect(hogar.expenses, 0);
      expect(hogar.savingsSpending, 1000);
      expect(hogar.totalBalance, 800);

      final leidyPersonal = summarizeMonth(
        transactions: [ingresoTerapias, muebleDesdeAhorros],
        month: 12,
        year: 2026,
        now: now,
        includeAllFundingSources: true,
      );
      expect(leidyPersonal.expenses, 1000);
      expect(leidyPersonal.totalBalance, -200);
    });
  });
}
