import 'package:equatable/equatable.dart';
import '../../domain/entities/savings_movement_entity.dart';

abstract class SavingsState extends Equatable {
  const SavingsState();
  @override
  List<Object?> get props => [];
}

class SavingsInitial extends SavingsState {}

class SavingsLoading extends SavingsState {}

class SavingsLoaded extends SavingsState {
  final List<SavingsMovementEntity> movements;

  const SavingsLoaded(this.movements);

  double get balance => movements.fold(
        0,
        (sum, m) => sum +
            (m.type == SavingsMovementType.deposit ? m.amount : -m.amount),
      );

  @override
  List<Object?> get props => [movements];
}

class SavingsError extends SavingsState {
  final String message;
  const SavingsError(this.message);
  @override
  List<Object?> get props => [message];
}
