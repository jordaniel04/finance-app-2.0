import 'package:cloud_firestore/cloud_firestore.dart';
import '../../domain/entities/loan_entity.dart';
import '../../domain/entities/savings_movement_entity.dart';
import '../../domain/entities/transaction_type.dart';
import '../../domain/repositories/loan_repository.dart';
import '../../domain/services/loan_savings_allocator.dart';
import '../models/loan_model.dart';
import '../models/savings_movement_model.dart';
import '../models/transaction_model.dart';

/// Préstamos. Los préstamos "financiados desde Ahorros" (fundedFromSavings)
/// no generan gasto ni ingreso del saldo general por el capital: su retiro y
/// sus devoluciones viven en savings_movements, y solo el interés se registra
/// como ingreso del mes. Todo lo derivado tiene IDs determinísticos a partir
/// del préstamo, así cada escritura es reproducible y reversible.
class FirebaseLoanRepositoryImpl implements LoanRepository {
  final FirebaseFirestore _firestore;

  FirebaseLoanRepositoryImpl({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _loans =>
      _firestore.collection('loans');
  CollectionReference<Map<String, dynamic>> get _savings =>
      _firestore.collection('savings_movements');
  CollectionReference<Map<String, dynamic>> get _transactions =>
      _firestore.collection('transactions');

  String _outId(String loanId) => '${loanId}_out';
  String _payId(String loanId, String paymentId) => '${loanId}_pay_$paymentId';
  String _intId(String loanId, String paymentId) => '${loanId}_int_$paymentId';

  /// Escribe el retiro inicial, un depósito por cada pago con capital y un
  /// ingreso por cada pago con interés. Si un pago ya no tiene capital o
  /// interés, borra su documento correspondiente.
  void _writeFundedDerived(WriteBatch batch, LoanModel loan) {
    final splits = allocatePayments(
      originalAmount: loan.originalAmount,
      paymentAmounts: loan.payments.map((p) => p.amount).toList(),
    );

    final out = SavingsMovementModel(
      id: _outId(loan.id),
      type: SavingsMovementType.withdrawal,
      amount: loan.originalAmount,
      description: 'Préstamo — ${loan.counterparty}',
      date: loan.date,
      createdBy: loan.createdBy,
      loanId: loan.id,
    );
    batch.set(_savings.doc(out.id), out.toMap());

    for (var i = 0; i < loan.payments.length; i++) {
      final payment = loan.payments[i];
      final split = splits[i];

      final payRef = _savings.doc(_payId(loan.id, payment.id));
      if (split.principal > 0) {
        final back = SavingsMovementModel(
          id: payRef.id,
          type: SavingsMovementType.deposit,
          amount: split.principal,
          description: 'Devolución — ${loan.counterparty}',
          date: payment.date,
          createdBy: loan.createdBy,
          loanId: loan.id,
        );
        batch.set(payRef, back.toMap());
      } else {
        batch.delete(payRef);
      }

      final intRef = _transactions.doc(_intId(loan.id, payment.id));
      if (split.interest > 0) {
        final interest = TransactionModel(
          id: intRef.id,
          amount: split.interest,
          description: 'Interés — ${loan.counterparty}',
          date: payment.date,
          categoryId: 'inc_devolucion',
          type: TransactionType.income,
          userId: loan.userId,
          createdAt: DateTime.now(),
          createdBy: loan.createdBy,
          loanId: loan.id,
        );
        batch.set(intRef, interest.toMap());
      } else {
        batch.delete(intRef);
      }
    }
  }

  void _deleteFundedDerived(WriteBatch batch, LoanModel loan) {
    batch.delete(_savings.doc(_outId(loan.id)));
    for (final payment in loan.payments) {
      batch.delete(_savings.doc(_payId(loan.id, payment.id)));
      batch.delete(_transactions.doc(_intId(loan.id, payment.id)));
    }
  }

  @override
  Stream<List<LoanEntity>> getLoans(String userId) {
    return _loans
        .snapshots()
        .map((snap) => snap.docs
            .map((doc) => LoanModel.fromMap(doc.data(), doc.id))
            .toList())
        .handleError((_) {});
  }

  @override
  Future<void> addLoan(LoanEntity loan) async {
    final model = loan as LoanModel;
    final doc = _loans.doc(model.id);

    if (!model.fundedFromSavings) {
      await doc.set(model.toMap());
      return;
    }

    final batch = _firestore.batch();
    batch.set(doc, model.toMap());
    _writeFundedDerived(batch, model);
    await batch.commit();
  }

  @override
  Future<void> updateLoan(LoanEntity loan) async {
    final model = loan as LoanModel;
    final doc = _loans.doc(model.id);

    if (!model.fundedFromSavings) {
      await doc.update(model.toMap());
      return;
    }

    final batch = _firestore.batch();
    batch.update(doc, model.toMap());
    _writeFundedDerived(batch, model);
    await batch.commit();
  }

  @override
  Future<void> deleteLoan(String loanId) async {
    final doc = _loans.doc(loanId);
    final snap = await doc.get();

    if (!snap.exists || !(snap.data()?['fundedFromSavings'] as bool? ?? false)) {
      await doc.delete();
      return;
    }

    final loan = LoanModel.fromMap(snap.data()!, loanId);
    final batch = _firestore.batch();
    batch.delete(doc);
    _deleteFundedDerived(batch, loan);
    await batch.commit();
  }

  @override
  Future<void> addPayment(String loanId, LoanPaymentEntity payment) async {
    final doc = _loans.doc(loanId);
    final snap = await doc.get();
    if (!snap.exists) return;

    final loan = LoanModel.fromMap(snap.data()!, loanId);
    final newPayment = LoanPaymentModel(
      id: payment.id,
      amount: payment.amount,
      date: payment.date,
      note: payment.note,
    );
    final updatedPayments = [...loan.payments, newPayment];

    final newPaid = loan.paidAmount + payment.amount;
    final newStatus =
        newPaid >= loan.totalAmount ? LoanStatus.settled : LoanStatus.active;

    if (!loan.fundedFromSavings) {
      await doc.update({
        'payments': updatedPayments
            .map((p) => (p as LoanPaymentModel).toMap())
            .toList(),
        'paidAmount': newPaid,
        'status': newStatus.name,
      });
      return;
    }

    final updated = LoanModel(
      id: loan.id,
      userId: loan.userId,
      counterparty: loan.counterparty,
      direction: loan.direction,
      originalAmount: loan.originalAmount,
      totalAmount: loan.totalAmount,
      paidAmount: newPaid,
      description: loan.description,
      date: loan.date,
      dueDate: loan.dueDate,
      status: newStatus,
      payments: updatedPayments,
      createdAt: loan.createdAt,
      createdBy: loan.createdBy,
      fundedFromSavings: true,
    );

    final batch = _firestore.batch();
    batch.update(doc, updated.toMap());
    _writeFundedDerived(batch, updated);
    await batch.commit();
  }
}
