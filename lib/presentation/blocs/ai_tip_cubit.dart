import 'package:flutter_bloc/flutter_bloc.dart';
import '../../data/repositories/ai_tip_repository.dart';
import '../../domain/entities/category_entity.dart';
import '../../domain/entities/transaction_entity.dart';

part 'ai_tip_state.dart';

class AiTipCubit extends Cubit<AiTipState> {
  final AiTipRepository _repository;
  String? _currentUserId;

  AiTipCubit(this._repository) : super(AiTipInitial());

  Future<void> loadTip(
    String userId,
    List<TransactionEntity> transactions,
    List<CategoryEntity> categories,
  ) async {
    if (state is AiTipLoaded) return;
    _currentUserId = userId;
    emit(AiTipLoading());
    try {
      final result = await _repository.getTodayTip(userId, transactions, categories);
      emit(AiTipLoaded(tip: result.tip, dismissed: result.seenByMe));
    } catch (e) {
      emit(AiTipError(e.toString()));
    }
  }

  void dismiss() {
    if (_currentUserId != null) {
      _repository.markAsSeen(_currentUserId!);
    }
    if (state is AiTipLoaded) {
      emit((state as AiTipLoaded).copyWith(dismissed: true));
    }
  }
}
