import 'package:finance_app_2_0/core/utils/auth_constants.dart';
import 'package:finance_app_2_0/core/utils/personal_space_constants.dart';
import 'package:finance_app_2_0/domain/entities/transaction_entity.dart';
import 'package:finance_app_2_0/domain/entities/transaction_type.dart';
import 'package:finance_app_2_0/domain/services/month_summary.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AuthConstants.isPersonalSpaceUser', () {
    test('retorna true solo para el correo de Leidy (case-insensitive)', () {
      expect(
        AuthConstants.isPersonalSpaceUser('becerrasotoleydivanesa@gmail.com'),
        isTrue,
      );
      expect(
        AuthConstants.isPersonalSpaceUser('  BecerraSotoLeydiVanesa@Gmail.com '),
        isTrue,
      );
      expect(
        AuthConstants.isPersonalSpaceUser('jordaniel04@gmail.com'),
        isFalse,
      );
      expect(AuthConstants.isPersonalSpaceUser(''), isFalse);
      expect(AuthConstants.isPersonalSpaceUser(null), isFalse);
    });
  });

  group('PersonalSpaceConstants y summarizeMonth filtrado', () {
    final txs = [
      // Mes anterior (agendas): +300 - 100 = +200
      TransactionEntity(
        id: '1',
        amount: 300,
        description: 'Venta agendas oct',
        date: DateTime(2026, 10, 10),
        categoryId: PersonalSpaceConstants.agendasIncomeId,
        type: TransactionType.income,
        userId: 'u2',
      ),
      TransactionEntity(
        id: '2',
        amount: 100,
        description: 'Hojas',
        date: DateTime(2026, 10, 12),
        categoryId: PersonalSpaceConstants.agendasExpenseId,
        type: TransactionType.expense,
        userId: 'u2',
      ),
      // Mes actual (noviembre): Terapias +500, Útiles terapias -80, Alquiler consultorio -250
      TransactionEntity(
        id: '3',
        amount: 500,
        description: 'Sesiones',
        date: DateTime(2026, 11, 5),
        categoryId: PersonalSpaceConstants.terapiasIncomeId,
        type: TransactionType.income,
        userId: 'u2',
      ),
      TransactionEntity(
        id: '4',
        amount: 80,
        description: 'Materiales',
        date: DateTime(2026, 11, 6),
        categoryId: PersonalSpaceConstants.terapiasExpenseId,
        type: TransactionType.expense,
        userId: 'u2',
      ),
      TransactionEntity(
        id: '5',
        amount: 250,
        description: 'Alquiler consultorio nov',
        date: DateTime(2026, 11, 7),
        categoryId: PersonalSpaceConstants.consultorioRentExpenseId,
        type: TransactionType.expense,
        userId: 'u2',
      ),
      // Transacciones del hogar que NO deben contarse en Leidy Personal
      TransactionEntity(
        id: '6',
        amount: 4000,
        description: 'Sueldo',
        date: DateTime(2026, 11, 1),
        categoryId: 'inc_sueldo',
        type: TransactionType.income,
        userId: 'u1',
      ),
      TransactionEntity(
        id: '7',
        amount: 1200,
        description: 'Alquiler Depa',
        date: DateTime(2026, 11, 2),
        categoryId: 'exp_alquiler',
        type: TransactionType.expense,
        userId: 'u1',
      ),
    ];

    test('calcula saldo anterior, ingresos, egresos y saldo total solo con las 5 categorías', () {
      final filtered = txs.where(
        (tx) => PersonalSpaceConstants.allCategoryIds.contains(tx.categoryId),
      );
      final summary = summarizeMonth(
        transactions: filtered,
        month: 11,
        year: 2026,
        now: DateTime(2026, 11, 15),
      );

      expect(summary.previousBalance, 200);
      expect(summary.incomes, 500);
      expect(summary.expenses, 330); // 80 + 250 (sin Alquiler Depa)
      expect(summary.totalBalance, 370); // 200 + 500 - 330
    });

    test('filtro por Terapias incluye Alquiler Consultorio pero excluye Agendas', () {
      final filtered = txs.where(
        (tx) => PersonalSpaceFilter.terapias.categoryIds.contains(tx.categoryId),
      );
      final summary = summarizeMonth(
        transactions: filtered,
        month: 11,
        year: 2026,
        now: DateTime(2026, 11, 15),
      );

      expect(summary.previousBalance, 0);
      expect(summary.incomes, 500);
      expect(summary.expenses, 330);
      expect(summary.totalBalance, 170);
    });
  });
}
