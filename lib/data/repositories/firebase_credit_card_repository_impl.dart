import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';
import '../../domain/entities/credit_card_entity.dart';
import '../../domain/entities/credit_card_purchase_entity.dart';
import '../../domain/entities/savings_movement_entity.dart';
import '../../domain/entities/transaction_entity.dart';
import '../../domain/entities/transaction_type.dart';
import '../../domain/repositories/credit_card_repository.dart';
import '../models/credit_card_model.dart';
import '../models/credit_card_purchase_model.dart';
import '../models/savings_movement_model.dart';
import '../models/transaction_model.dart';

class FirebaseCreditCardRepositoryImpl implements CreditCardRepository {
  final FirebaseFirestore _firestore;

  FirebaseCreditCardRepositoryImpl({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _cards =>
      _firestore.collection('credit_cards');

  CollectionReference<Map<String, dynamic>> get _purchases =>
      _firestore.collection('credit_card_purchases');

  CollectionReference<Map<String, dynamic>> get _transactions =>
      _firestore.collection('transactions');

  CollectionReference<Map<String, dynamic>> get _savings =>
      _firestore.collection('savings_movements');

  String _purchaseTxId(String purchaseId) => '${purchaseId}_tx';

  @override
  Stream<List<CreditCardEntity>> getCards() {
    return _cards
        .snapshots()
        .map((snap) => snap.docs
            .map((doc) => CreditCardModel.fromMap(doc.data(), doc.id))
            .toList())
        .handleError((_) {});
  }

  @override
  Stream<List<CreditCardPurchaseEntity>> getPurchases() {
    return _purchases
        .snapshots()
        .map((snap) => snap.docs
            .map((doc) => CreditCardPurchaseModel.fromMap(doc.data(), doc.id))
            .toList())
        .handleError((_) {});
  }

  @override
  Future<void> saveCard(CreditCardEntity card) async {
    final model = CreditCardModel(
      id: card.id,
      name: card.name,
      closingDay: card.closingDay,
      dueDay: card.dueDay,
      active: card.active,
      createdBy: card.createdBy,
      createdAt: card.createdAt,
    );
    await _cards.doc(model.id).set(model.toMap());
  }

  @override
  Future<void> deleteCard(String cardId) async {
    await _cards.doc(cardId).delete();
  }

  @override
  Future<void> addPurchase(CreditCardPurchaseEntity purchase) async {
    final model = CreditCardPurchaseModel(
      id: purchase.id,
      cardId: purchase.cardId,
      description: purchase.description,
      categoryId: purchase.categoryId,
      totalAmount: purchase.totalAmount,
      installmentAmount: purchase.installmentAmount,
      installmentsCount: purchase.installmentsCount,
      firstBillingMonth: purchase.firstBillingMonth,
      paidPeriods: purchase.paidPeriods,
      purchaseDate: purchase.purchaseDate,
      fixedExpenseId: purchase.fixedExpenseId,
      fixedExpensePeriod: purchase.fixedExpensePeriod,
      userId: purchase.userId,
      createdBy: purchase.createdBy,
      createdAt: purchase.createdAt,
    );

    final linkedTx = TransactionModel(
      id: _purchaseTxId(purchase.id),
      amount: purchase.totalAmount,
      description: purchase.description,
      date: purchase.purchaseDate,
      categoryId: purchase.categoryId,
      type: TransactionType.expense,
      userId: purchase.userId,
      createdAt: purchase.createdAt ?? DateTime.now(),
      createdBy: purchase.createdBy,
      fixedExpenseId: purchase.fixedExpenseId,
      period: purchase.fixedExpensePeriod,
      creditCardId: purchase.cardId,
      cardPurchaseId: purchase.id,
      installmentsCount: purchase.installmentsCount,
    );

    final batch = _firestore.batch();
    batch.set(_purchases.doc(model.id), model.toMap());
    batch.set(_transactions.doc(linkedTx.id), linkedTx.toMap());
    await batch.commit();
  }

  @override
  Future<void> deletePurchase(String purchaseId) async {
    final batch = _firestore.batch();
    batch.delete(_purchases.doc(purchaseId));
    batch.delete(_transactions.doc(_purchaseTxId(purchaseId)));
    await batch.commit();
  }

  @override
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
  }) async {
    final batch = _firestore.batch();
    final batchId = const Uuid().v4().substring(0, 8);
    final now = DateTime.now();

    // 1. Marcar el período como pagado en cada compra seleccionada.
    for (final purchase in selectedPurchases) {
      final updatedPaid = {...purchase.paidPeriods, period}.toList()..sort();
      batch.update(_purchases.doc(purchase.id), {'paidPeriods': updatedPaid});
    }

    // 2. Registrar salida de dinero por las cuotas de capital (sin duplicar categorías).
    if (principalTotal > 0) {
      if (payFromSavings) {
        final movId = 'cc_sav_${card.id}_${period}_$batchId';
        final mov = SavingsMovementModel(
          id: movId,
          type: SavingsMovementType.withdrawal,
          amount: principalTotal,
          description: 'Pago ${card.name} ($period)',
          date: paymentDate,
          createdBy: createdBy ?? userId,
        );
        batch.set(_savings.doc(mov.id), mov.toMap());
      } else {
        final settleTxId = 'cc_pay_${card.id}_${period}_$batchId';
        final settleTx = TransactionModel(
          id: settleTxId,
          amount: principalTotal,
          description: 'Pago ${card.name} ($period)',
          date: paymentDate,
          categoryId: kCardSettlementCategoryId,
          type: TransactionType.expense,
          userId: userId,
          createdAt: now,
          createdBy: createdBy,
          creditCardId: card.id,
          cardSettlementPeriod: period,
        );
        batch.set(_transactions.doc(settleTx.id), settleTx.toMap());
      }
    }

    // 3. Registrar seguro de desgravamen / intereses del estado de cuenta como gasto real.
    if (extraCharges > 0) {
      final chargeTxId = 'cc_fee_${card.id}_${period}_$batchId';
      if (payFromSavings) {
        final feeMovId = 'cc_feesav_${card.id}_${period}_$batchId';
        final mov = SavingsMovementModel(
          id: feeMovId,
          type: SavingsMovementType.withdrawal,
          amount: extraCharges,
          description: 'Desgravamen / cargos ${card.name} ($period)',
          date: paymentDate,
          linkedTransactionId: chargeTxId,
          createdBy: createdBy ?? userId,
        );
        final feeTx = TransactionModel(
          id: chargeTxId,
          amount: extraCharges,
          description: 'Desgravamen / cargos ${card.name} ($period)',
          date: paymentDate,
          categoryId: kDesgravamenCategoryId,
          type: TransactionType.expense,
          userId: userId,
          createdAt: now,
          createdBy: createdBy,
          creditCardId: card.id,
          savingsMovementId: feeMovId,
        );
        batch.set(_savings.doc(mov.id), mov.toMap());
        batch.set(_transactions.doc(feeTx.id), feeTx.toMap());
      } else {
        final feeTx = TransactionModel(
          id: chargeTxId,
          amount: extraCharges,
          description: 'Desgravamen / cargos ${card.name} ($period)',
          date: paymentDate,
          categoryId: kDesgravamenCategoryId,
          type: TransactionType.expense,
          userId: userId,
          createdAt: now,
          createdBy: createdBy,
          creditCardId: card.id,
        );
        batch.set(_transactions.doc(feeTx.id), feeTx.toMap());
      }
    }

    await batch.commit();
  }
}
