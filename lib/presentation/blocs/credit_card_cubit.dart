import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../domain/entities/credit_card_entity.dart';
import '../../domain/entities/credit_card_purchase_entity.dart';
import '../../domain/repositories/credit_card_repository.dart';
import 'credit_card_state.dart';

class CreditCardCubit extends Cubit<CreditCardState> {
  final CreditCardRepository _repository;
  StreamSubscription? _cardsSub;
  StreamSubscription? _purchasesSub;

  List<CreditCardEntity> _cards = const [];
  List<CreditCardPurchaseEntity> _purchases = const [];
  bool _loaded = false;

  CreditCardCubit(this._repository) : super(CreditCardInitial());

  List<CreditCardEntity> get activeCards =>
      _cards.where((c) => c.active).toList();

  CreditCardEntity? cardById(String? id) {
    if (id == null) return null;
    for (final c in _cards) {
      if (c.id == id) return c;
    }
    return null;
  }

  void load() {
    if (_loaded) return;
    _loaded = true;
    emit(CreditCardLoading());

    _cardsSub?.cancel();
    _purchasesSub?.cancel();

    _cardsSub = _repository.getCards().listen(
      (cards) {
        _cards = [...cards]..sort((a, b) => a.name.compareTo(b.name));
        emit(CreditCardLoaded(cards: _cards, purchases: _purchases));
      },
      onError: (_) => emit(const CreditCardError('No se pudieron cargar las tarjetas.')),
    );

    _purchasesSub = _repository.getPurchases().listen(
      (purchases) {
        _purchases = [...purchases]
          ..sort((a, b) => b.purchaseDate.compareTo(a.purchaseDate));
        emit(CreditCardLoaded(cards: _cards, purchases: _purchases));
      },
      onError: (_) => emit(const CreditCardError('No se pudieron cargar las compras con tarjeta.')),
    );
  }

  Future<void> saveCard(CreditCardEntity card) => _repository.saveCard(card);

  Future<void> deleteCard(String cardId) => _repository.deleteCard(cardId);

  Future<void> addPurchase(CreditCardPurchaseEntity purchase) =>
      _repository.addPurchase(purchase);

  Future<void> deletePurchase(String purchaseId) =>
      _repository.deletePurchase(purchaseId);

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
  }) =>
      _repository.settleStatement(
        card: card,
        period: period,
        selectedPurchases: selectedPurchases,
        principalTotal: principalTotal,
        extraCharges: extraCharges,
        paymentDate: paymentDate,
        payFromSavings: payFromSavings,
        userId: userId,
        createdBy: createdBy,
      );

  @override
  Future<void> close() {
    _cardsSub?.cancel();
    _purchasesSub?.cancel();
    return super.close();
  }
}
