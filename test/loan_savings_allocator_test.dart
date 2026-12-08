import 'package:flutter_test/flutter_test.dart';
import 'package:finance_app_2_0/domain/services/loan_savings_allocator.dart';

void main() {
  group('allocatePayments', () {
    test('pagos parciales son todo capital mientras haya capital pendiente', () {
      final splits = allocatePayments(
        originalAmount: 900,
        paymentAmounts: [100, 100, 100],
      );
      expect(splits.map((s) => s.principal), [100, 100, 100]);
      expect(splits.every((s) => s.interest == 0), isTrue);
    });

    test('el pago que cierra el capital separa el interés del excedente', () {
      final splits = allocatePayments(
        originalAmount: 1000,
        paymentAmounts: [600, 500],
      );
      expect(splits[0].principal, 600);
      expect(splits[0].interest, 0);
      expect(splits[1].principal, 400);
      expect(splits[1].interest, 100);
    });

    test('pago de interés extra después de liquidar el capital es todo interés', () {
      final splits = allocatePayments(
        originalAmount: 500,
        paymentAmounts: [500, 80],
      );
      expect(splits[0].principal, 500);
      expect(splits[1].principal, 0);
      expect(splits[1].interest, 80);
    });

    test('pago único que cubre capital e interés acordado', () {
      final splits = allocatePayments(
        originalAmount: 1000,
        paymentAmounts: [1200],
      );
      expect(splits.single.principal, 1000);
      expect(splits.single.interest, 200);
    });

    test('lista vacía no genera nada', () {
      expect(
        allocatePayments(originalAmount: 900, paymentAmounts: const []),
        isEmpty,
      );
    });

    test('redondea a céntimos sin perder el total del pago', () {
      final splits = allocatePayments(
        originalAmount: 10,
        paymentAmounts: [3.333, 6.667, 1],
      );
      for (var i = 0; i < 3; i++) {
        final amount = [3.333, 6.667, 1][i];
        expect(splits[i].principal + splits[i].interest,
            closeTo(amount, 0.011));
      }
      expect(splits.last.interest, 1);
    });

    test('capital original cero: todo el pago es interés', () {
      final splits = allocatePayments(
        originalAmount: 0,
        paymentAmounts: [50],
      );
      expect(splits.single.principal, 0);
      expect(splits.single.interest, 50);
    });
  });
}
