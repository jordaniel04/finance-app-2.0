import 'package:equatable/equatable.dart';
import '../../domain/entities/credit_card_entity.dart';
import '../../domain/entities/credit_card_purchase_entity.dart';

abstract class CreditCardState extends Equatable {
  const CreditCardState();

  @override
  List<Object?> get props => [];
}

class CreditCardInitial extends CreditCardState {}

class CreditCardLoading extends CreditCardState {}

class CreditCardLoaded extends CreditCardState {
  final List<CreditCardEntity> cards;
  final List<CreditCardPurchaseEntity> purchases;

  const CreditCardLoaded({
    required this.cards,
    required this.purchases,
  });

  List<CreditCardEntity> get activeCards =>
      cards.where((c) => c.active).toList();

  CreditCardEntity? cardById(String? id) {
    if (id == null) return null;
    for (final c in cards) {
      if (c.id == id) return c;
    }
    return null;
  }

  @override
  List<Object?> get props => [cards, purchases];
}

class CreditCardError extends CreditCardState {
  final String message;
  const CreditCardError(this.message);

  @override
  List<Object?> get props => [message];
}
