/// Constantes de categorías pertenecientes al espacio "Leidy Personal".
class PersonalSpaceConstants {
  static const String agendasIncomeId = 'inc_agendas';
  static const String agendasExpenseId = 'exp_utiles_agenda';
  static const String terapiasIncomeId = 'inc_terapias';
  static const String terapiasExpenseId = 'exp_utiles_terapias';
  static const String consultorioRentExpenseId = 'exp_alquiler_consultorio';

  static const Set<String> agendasCategoryIds = {
    agendasIncomeId,
    agendasExpenseId,
  };

  static const Set<String> terapiasCategoryIds = {
    terapiasIncomeId,
    terapiasExpenseId,
    consultorioRentExpenseId,
  };

  static const Set<String> allCategoryIds = {
    agendasIncomeId,
    agendasExpenseId,
    terapiasIncomeId,
    terapiasExpenseId,
    consultorioRentExpenseId,
  };
}

enum PersonalSpaceFilter { all, agendas, terapias }

extension PersonalSpaceFilterX on PersonalSpaceFilter {
  String get label {
    switch (this) {
      case PersonalSpaceFilter.all:
        return 'Todos';
      case PersonalSpaceFilter.agendas:
        return 'Agendas';
      case PersonalSpaceFilter.terapias:
        return 'Terapias';
    }
  }

  Set<String> get categoryIds {
    switch (this) {
      case PersonalSpaceFilter.all:
        return PersonalSpaceConstants.allCategoryIds;
      case PersonalSpaceFilter.agendas:
        return PersonalSpaceConstants.agendasCategoryIds;
      case PersonalSpaceFilter.terapias:
        return PersonalSpaceConstants.terapiasCategoryIds;
    }
  }
}
