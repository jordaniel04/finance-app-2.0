import 'package:flutter_test/flutter_test.dart';
import 'package:finance_app_2_0/domain/entities/credit_card_entity.dart';
import 'package:finance_app_2_0/domain/entities/credit_card_purchase_entity.dart';
import 'package:finance_app_2_0/domain/services/credit_card_statement.dart';

void main() {
  const cmr = CreditCardEntity(
    id: 'cmr',
    name: 'CMR',
    closingDay: 20,
    dueDay: 5,
  );

  group('suggestFirstBillingMonth', () {
    test('compra antes del cierre cae en el pago del mes siguiente (cruce de año)', () {
      expect(cmr.suggestFirstBillingMonth(DateTime(2026, 12, 15)), '2027-01');
    });

    test('compra después del cierre pasa al mes subsiguiente', () {
      expect(cmr.suggestFirstBillingMonth(DateTime(2026, 12, 22)), '2027-02');
    });

    test('tarjeta con cierre y pago en el mismo mes (cierre 5, pago 25)', () {
      const card = CreditCardEntity(
        id: 'bcp',
        name: 'BCP',
        closingDay: 5,
        dueDay: 25,
      );
      expect(card.suggestFirstBillingMonth(DateTime(2026, 12, 3)), '2026-12');
      expect(card.suggestFirstBillingMonth(DateTime(2026, 12, 8)), '2027-01');
    });
  });

  group('cuotas y estado de cuenta', () {
    final mueble = CreditCardPurchaseEntity(
      id: 'p_mueble',
      cardId: 'cmr',
      description: 'Mueble consultorio',
      categoryId: 'exp_utiles_terapias',
      totalAmount: 1200,
      installmentAmount: 200,
      installmentsCount: 6,
      firstBillingMonth: '2027-01',
      purchaseDate: DateTime(2026, 12, 18),
      userId: 'u1',
    );

    final internet = CreditCardPurchaseEntity(
      id: 'p_internet',
      cardId: 'cmr',
      description: 'Internet',
      categoryId: 'exp_internet',
      totalAmount: 100,
      installmentAmount: 100,
      installmentsCount: 1,
      firstBillingMonth: '2027-01',
      purchaseDate: DateTime(2026, 12, 15),
      fixedExpenseId: 'fx_internet',
      fixedExpensePeriod: '2026-12',
      userId: 'u1',
    );

    final celular = CreditCardPurchaseEntity(
      id: 'p_celular',
      cardId: 'cmr',
      description: 'Celulares',
      categoryId: 'exp_celular',
      totalAmount: 80,
      installmentAmount: 80,
      installmentsCount: 1,
      firstBillingMonth: '2027-01',
      purchaseDate: DateTime(2026, 12, 15),
      fixedExpenseId: 'fx_celular',
      fixedExpensePeriod: '2026-12',
      userId: 'u1',
    );

    test('estado de cuenta de enero agrupa fijos 1/1 + cuota 1/6 y separa deuda futura', () {
      final stmt = buildCardStatement(
        card: cmr,
        purchases: [mueble, internet, celular],
        period: '2027-01',
      );

      expect(stmt.lines.length, 3);
      expect(stmt.pendingAmount, 380); // 100 + 80 + 200
      expect(stmt.futureDebt, 1000); // 5 cuotas restantes de 200
      expect(stmt.overduePriorDebt, 0);
      expect(stmt.totalCardDebt, 1380);
    });

    test('al pagar enero, pendiente baja a 0 y febrero solo muestra cuota 2/6', () {
      final paidMueble = mueble.copyWith(paidPeriods: ['2027-01']);
      final paidInternet = internet.copyWith(paidPeriods: ['2027-01']);
      final paidCelular = celular.copyWith(paidPeriods: ['2027-01']);

      final jan = buildCardStatement(
        card: cmr,
        purchases: [paidMueble, paidInternet, paidCelular],
        period: '2027-01',
      );
      expect(jan.pendingAmount, 0);
      expect(jan.paidAmount, 380);
      expect(jan.isFullyPaid, isTrue);

      final feb = buildCardStatement(
        card: cmr,
        purchases: [paidMueble, paidInternet, paidCelular],
        period: '2027-02',
      );
      expect(feb.lines.length, 1);
      expect(feb.lines.single.slice.index, 2);
      expect(feb.lines.single.slice.total, 6);
      expect(feb.pendingAmount, 200);
      expect(feb.futureDebt, 800);
    });

    test('compra en cuotas con interés separa capital e interés exacto', () {
      final withInterest = CreditCardPurchaseEntity(
        id: 'p_int',
        cardId: 'cmr',
        description: 'Laptop',
        categoryId: 'exp_otros',
        totalAmount: 1200,
        installmentAmount: 215,
        installmentsCount: 6,
        firstBillingMonth: '2027-01',
        purchaseDate: DateTime(2026, 12, 10),
        userId: 'u1',
      );

      final first = withInterest.sliceForPeriod('2027-01')!;
      expect(first.principal, 200);
      expect(first.interest, 15);
      expect(first.amount, 215);
    });

    test('upcomingCardDues avisa dentro de los 7 días previos al vencimiento', () {
      final duesBefore = upcomingCardDues(
        cards: [cmr],
        purchases: [mueble, internet],
        now: DateTime(2026, 12, 20),
      );
      expect(duesBefore, isEmpty);

      final duesSoon = upcomingCardDues(
        cards: [cmr],
        purchases: [mueble, internet],
        now: DateTime(2027, 1, 1),
      );
      expect(duesSoon.length, 1);
      expect(duesSoon.single.pendingAmount, 300);
      expect(duesSoon.single.isOverdue, isFalse);

      final duesOverdue = upcomingCardDues(
        cards: [cmr],
        purchases: [mueble, internet],
        now: DateTime(2027, 1, 7),
      );
      expect(duesOverdue.length, 1);
      expect(duesOverdue.single.isOverdue, isTrue);
    });
  });
}
