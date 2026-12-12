import 'package:equatable/equatable.dart';

/// Tarjeta de crédito (ej. CMR, BCP).
///
/// [closingDay] es el día de cierre del estado de cuenta (1–31) y [dueDay] el
/// día límite de pago (1–31). Sirven para sugerir el mes de facturación de cada
/// compra y avisar en el Dashboard cuando se acerca el pago.
class CreditCardEntity extends Equatable {
  final String id;
  final String name;
  final int closingDay;
  final int dueDay;
  final bool active;
  final String createdBy;
  final DateTime? createdAt;

  const CreditCardEntity({
    required this.id,
    required this.name,
    required this.closingDay,
    required this.dueDay,
    this.active = true,
    this.createdBy = '',
    this.createdAt,
  });

  /// Calcula el período `yyyy-MM` en el que suele pagarse la primera cuota de
  /// una compra hecha en [purchaseDate]. Siempre es editable por el usuario.
  String suggestFirstBillingMonth(DateTime purchaseDate) {
    final afterClosing = purchaseDate.day > closingDay;
    final dueInNextMonth = dueDay <= closingDay;
    final monthsToAdd = (dueInNextMonth ? 1 : 0) + (afterClosing ? 1 : 0);
    final target = DateTime(purchaseDate.year, purchaseDate.month + monthsToAdd, 1);
    return '${target.year}-${target.month.toString().padLeft(2, '0')}';
  }

  /// Fecha límite de pago de esta tarjeta dentro del período `yyyy-MM`.
  /// En meses cortos ajusta al último día del mes.
  DateTime dueDateForPeriod(String period) {
    final parts = period.split('-');
    final year = int.parse(parts[0]);
    final month = int.parse(parts[1]);
    final lastDay = DateTime(year, month + 1, 0).day;
    final day = dueDay.clamp(1, lastDay);
    return DateTime(year, month, day);
  }

  CreditCardEntity copyWith({
    String? name,
    int? closingDay,
    int? dueDay,
    bool? active,
  }) {
    return CreditCardEntity(
      id: id,
      name: name ?? this.name,
      closingDay: closingDay ?? this.closingDay,
      dueDay: dueDay ?? this.dueDay,
      active: active ?? this.active,
      createdBy: createdBy,
      createdAt: createdAt,
    );
  }

  @override
  List<Object?> get props => [
    id,
    name,
    closingDay,
    dueDay,
    active,
    createdBy,
    createdAt,
  ];
}
