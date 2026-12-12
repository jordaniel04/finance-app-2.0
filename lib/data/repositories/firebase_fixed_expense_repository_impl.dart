import 'package:cloud_firestore/cloud_firestore.dart';
import '../../domain/entities/fixed_expense_entity.dart';
import '../../domain/repositories/fixed_expense_repository.dart';
import '../models/fixed_expense_model.dart';

class FirebaseFixedExpenseRepositoryImpl implements FixedExpenseRepository {
  final FirebaseFirestore _firestore;

  FirebaseFixedExpenseRepositoryImpl({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _collection =>
      _firestore.collection('fixed_expenses');

  @override
  Stream<List<FixedExpenseEntity>> getFixedExpenses() {
    return _collection
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => FixedExpenseModel.fromMap(doc.data(), doc.id))
            .toList())
        .handleError((_) {});
  }

  @override
  Future<void> save(FixedExpenseEntity expense) async {
    final model = FixedExpenseModel(
      id: expense.id,
      name: expense.name,
      categoryId: expense.categoryId,
      expectedAmount: expense.expectedAmount,
      dayOfMonth: expense.dayOfMonth,
      startMonth: expense.startMonth,
      endMonth: expense.endMonth,
      active: expense.active,
      defaultCardId: expense.defaultCardId,
      createdBy: expense.createdBy,
      createdAt: expense.createdAt,
    );
    // set() reemplaza el documento completo, así que un endMonth quitado desaparece.
    await _collection.doc(model.id).set(model.toMap());
  }

  @override
  Future<void> delete(String id) async {
    await _collection.doc(id).delete();
  }
}
