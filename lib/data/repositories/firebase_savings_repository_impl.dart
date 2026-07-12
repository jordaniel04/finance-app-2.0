import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import '../../domain/entities/savings_movement_entity.dart';
import '../../domain/repositories/savings_repository.dart';
import '../models/savings_movement_model.dart';

class FirebaseSavingsRepositoryImpl implements SavingsRepository {
  final FirebaseFirestore _firestore;

  FirebaseSavingsRepositoryImpl({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> get _pinDoc =>
      _firestore.collection('app_config').doc('savings_pin');

  String _hash(String pin) => sha256.convert(utf8.encode(pin)).toString();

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
    final model = SavingsMovementModel(
      id: movement.id,
      type: movement.type,
      amount: movement.amount,
      description: movement.description,
      date: movement.date,
      linkedTransactionId: movement.linkedTransactionId,
      createdBy: movement.createdBy,
      splitTotalAmount: movement.splitTotalAmount,
    );
    await _firestore
        .collection('savings_movements')
        .doc(model.id)
        .set(model.toMap());
  }

  @override
  Future<void> updateMovement(SavingsMovementEntity movement) async {
    final model = SavingsMovementModel(
      id: movement.id,
      type: movement.type,
      amount: movement.amount,
      description: movement.description,
      date: movement.date,
      linkedTransactionId: movement.linkedTransactionId,
      createdBy: movement.createdBy,
      splitTotalAmount: movement.splitTotalAmount,
    );
    await _firestore
        .collection('savings_movements')
        .doc(model.id)
        .update(model.toMap());
  }

  @override
  Future<void> deleteMovement(String movementId) async {
    await _firestore.collection('savings_movements').doc(movementId).delete();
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
