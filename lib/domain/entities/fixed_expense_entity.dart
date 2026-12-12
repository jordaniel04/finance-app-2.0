import 'package:equatable/equatable.dart';

/// Gasto que se repite cada mes (luz, agua, celular, alquiler...).
///
/// El monto es una referencia ([expectedAmount]): cada pago real puede ser
/// distinto. Los pagos son transacciones normales de gasto con
/// `fixedExpenseId` y `period`; esta entidad solo guarda la lista de referencia.
class FixedExpenseEntity extends Equatable {
  final String id;
  final String name;
  final String categoryId;

  /// Monto aproximado mensual que declara el usuario.
  final double expectedAmount;

  /// Día de vencimiento (1–31). En meses cortos se usa el último día.
  final int dayOfMonth;

  /// Primer mes en que aplica, formato `yyyy-MM`.
  final String startMonth;

  /// Último mes en que aplica (`yyyy-MM`). Null = sigue vigente.
  final String? endMonth;

  /// Inactivo = no aparece en "Compromisos del mes", pero conserva su historial.
  final bool active;

  /// Tarjeta de crédito habitual con la que se paga (ej. débito automático CMR).
  /// Null = se paga desde el saldo del mes (banco/efectivo).
  final String? defaultCardId;

  final String createdBy;
  final DateTime? createdAt;

  const FixedExpenseEntity({
    required this.id,
    required this.name,
    required this.categoryId,
    required this.expectedAmount,
    required this.dayOfMonth,
    required this.startMonth,
    this.endMonth,
    this.active = true,
    this.defaultCardId,
    this.createdBy = '',
    this.createdAt,
  });

  @override
  List<Object?> get props => [
    id,
    name,
    categoryId,
    expectedAmount,
    dayOfMonth,
    startMonth,
    endMonth,
    active,
    defaultCardId,
    createdBy,
    createdAt,
  ];
}
