import '../entities/credit_card_entity.dart';
import '../entities/credit_card_purchase_entity.dart';

abstract class CreditCardRepository {
  Stream<List<CreditCardEntity>> getCards();
  Stream<List<CreditCardPurchaseEntity>> getPurchases();

  Future<void> saveCard(CreditCardEntity card);
  Future<void> deleteCard(String cardId);

  /// Registra una compra con tarjeta y su transacción de categoría en un solo lote.
  Future<void> addPurchase(CreditCardPurchaseEntity purchase);

  /// Elimina una compra con tarjeta (sin cuotas pagadas) y su transacción vinculada.
  Future<void> deletePurchase(String purchaseId);

  /// Paga las cuotas seleccionadas de un período `yyyy-MM` de una tarjeta.
  ///
  /// - [principalTotal]: suma de capital de las cuotas seleccionadas (va como pago de deuda
  ///   en `exp_tarjeta` con `cardSettlementPeriod` para no duplicar categorías).
  /// - [extraCharges]: suma de seguro de desgravamen + intereses/comisiones del cierre
  ///   (va como gasto real en `exp_desgravamen`).
  /// - [payFromSavings]: si es `true`, el dinero sale de `savings_movements` en vez del
  ///   saldo bancario del mes.
  Future<void> settleStatement({
    required CreditCardEntity card,
    required String period,
    required List<CreditCardPurchaseEntity> selectedPurchases,
    required double principalTotal,
    required double extraCharges,
    required DateTime paymentDate,
    required bool payFromSavings,
    required String userId,
    required String? createdBy,
  });
}
