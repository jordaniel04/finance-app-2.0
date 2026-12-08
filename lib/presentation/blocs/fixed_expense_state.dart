import 'package:equatable/equatable.dart';
import '../../domain/entities/fixed_expense_entity.dart';

abstract class FixedExpenseState extends Equatable {
  const FixedExpenseState();
  @override
  List<Object?> get props => [];
}

class FixedExpenseInitial extends FixedExpenseState {}

class FixedExpenseLoaded extends FixedExpenseState {
  final List<FixedExpenseEntity> expenses;
  const FixedExpenseLoaded(this.expenses);
  @override
  List<Object?> get props => [expenses];
}

class FixedExpenseError extends FixedExpenseState {
  final String message;
  const FixedExpenseError(this.message);
  @override
  List<Object?> get props => [message];
}
