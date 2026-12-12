import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import '../../domain/entities/savings_movement_entity.dart';
import '../../domain/entities/transaction_entity.dart';
import '../../domain/repositories/savings_repository.dart';
import '../models/savings_movement_model.dart';
import '../models/transaction_model.dart';

class FirebaseSavingsRepositoryImpl implements SavingsRepository {
  final FirebaseFirestore _firestore;

  FirebaseSavingsRepositoryImpl({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> get _pinDoc =>
      _firestore.collection('app_config').doc('savings_pin');

  String _hash(String pin) => sha256.convert(utf8.encode(pin)).toString();

  SavingsMovementModel _toModel(SavingsMovementEntity movement) {
    return SavingsMovementModel(
      id: movement.id,
      type: movement.type,
      amount: movement.amount,
      description: movement.description,
      date: movement.date,
      linkedTransactionId: movement.linkedTransactionId,
      createdBy: movement.createdBy,
      splitTotalAmount: movement.splitTotalAmount,
      loanId: movement.loanId,
    );
  }

  @override
  Future<double> getBalance() async {
    final movements = await getMovements().first;
    double balance = 0;
    for (final m in movements) {
      balance += m.type == SavingsMovementType.deposit ? m.amount : -m.amount;
    }
    return balance;
  }

  @override
  Stream<List<SavingsMovementEntity>> getMovements() {
    return _firestore
        .collection('savings_movements')
        .snapshots()
        .map((snap) => snap.docs
            .map((doc) => SavingsMovementModel.fromMap(doc.data(), doc.id))
            .toList());
  }

  @override
  Future<void> addMovement(SavingsMovementEntity movement) async {
    final model = _toModel(movement);
    await _firestore
        .collection('savings_movements')
        .doc(model.id)
        .set(model.toMap());
  }

  @override
  Future<void> addMovementWithTransaction({
    required SavingsMovementEntity movement,
    required TransactionEntity transaction,
  }) async {
    final movementModel = _toModel(movement);
    final transactionModel = TransactionModel(
      id: transaction.id,
      amount: transaction.amount,
      description: transaction.description,
      date: transaction.date,
      categoryId: transaction.categoryId,
      type: transaction.type,
      userId: transaction.userId,
      createdAt: transaction.createdAt,
      createdBy: transaction.createdBy,
      savingsMovementId: transaction.savingsMovementId,
    );

    final batch = _firestore.batch();
    batch.set(
      _firestore.collection('savings_movements').doc(movementModel.id),
      movementModel.toMap(),
    );
    batch.set(
      _firestore.collection('transactions').doc(transactionModel.id),
      transactionModel.toMap(),
    );
    await batch.commit();
  }

  @override
  Future<void> updateMovement(SavingsMovementEntity movement) async {
    await _firestore
        .collection('savings_movements')
        .doc(movement.id)
        .update(_toModel(movement).toMap());
  }

  @override
  Future<void> updateMovementWithLinked({
    required SavingsMovementEntity movement,
    LinkedTransactionUpdate? linked,
  }) async {
    final batch = _firestore.batch();
    batch.update(
      _firestore.collection('savings_movements').doc(movement.id),
      _toModel(movement).toMap(),
    );
    if (linked != null) {
      // Solo se tocan los campos que cambian: no hace falta tener la
      // transacción completa en memoria (puede ser de un año no cargado).
      batch.update(
        _firestore.collection('transactions').doc(linked.id),
        {
          'amount': linked.amount,
          'description': linked.description,
          'date': Timestamp.fromDate(linked.date),
          if (linked.categoryId != null) 'categoryId': linked.categoryId,
          'updatedAt': Timestamp.now(),
        },
      );
    }
    await batch.commit();
  }

  @override
  Future<void> deleteMovement(String movementId) async {
    await _firestore.collection('savings_movements').doc(movementId).delete();
  }

  @override
  Future<void> deleteMovementWithLinked({
    required String movementId,
    String? linkedTransactionId,
  }) async {
    final batch = _firestore.batch();
    batch.delete(_firestore.collection('savings_movements').doc(movementId));
    if (linkedTransactionId != null) {
      batch.delete(_firestore.collection('transactions').doc(linkedTransactionId));
    }
    await batch.commit();
  }

  @override
  Future<void> changeMovementType({
    required SavingsMovementEntity movement,
    String? removeTransactionId,
    TransactionEntity? addTransaction,
  }) async {
    final data = _toModel(movement).toMap();
    if (movement.linkedTransactionId == null) {
      // toMap() omite el campo si es nulo, y update() no lo borraría:
      // hay que quitarlo explícitamente para no dejar un vínculo roto.
      data['linkedTransactionId'] = FieldValue.delete();
    }

    final batch = _firestore.batch();
    batch.update(
      _firestore.collection('savings_movements').doc(movement.id),
      data,
    );
    if (removeTransactionId != null) {
      batch.delete(_firestore.collection('transactions').doc(removeTransactionId));
    }
    if (addTransaction != null) {
      final t = addTransaction;
      final model = TransactionModel(
        id: t.id,
        amount: t.amount,
        description: t.description,
        date: t.date,
        categoryId: t.categoryId,
        type: t.type,
        userId: t.userId,
        createdAt: t.createdAt,
        createdBy: t.createdBy,
        savingsMovementId: t.savingsMovementId,
      );
      batch.set(_firestore.collection('transactions').doc(t.id), model.toMap());
    }
    await batch.commit();
  }

  @override
  Future<bool> hasPin() async {
    final snap = await _pinDoc.get();
    return snap.exists && snap.data()?['hash'] != null;
  }

  @override
  Future<void> setPin(String pin) async {
    await _pinDoc.set({'hash': _hash(pin)});
  }

  @override
  Future<bool> verifyPin(String pin) async {
    final snap = await _pinDoc.get();
    if (!snap.exists) return false;
    return snap.data()?['hash'] == _hash(pin);
  }
}
