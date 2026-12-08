import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/utils/app_theme.dart';
import '../../domain/services/fixed_budget_analysis.dart';

final _money = NumberFormat.currency(locale: 'en_US', symbol: 'S/.', decimalDigits: 2);

const _rubroNames = {
  Rubro.vivienda: 'Vivienda',
  Rubro.servicios: 'Servicios básicos',
  Rubro.comunicacion: 'Comunicación',
  Rubro.suscripciones: 'Suscripciones',
  Rubro.otros: 'Otros',
};

/// Gastos fijos del mes frente al ingreso base (promedio de los últimos 3 meses con ingreso).
class FixedBudgetCard extends StatelessWidget {
  final FixedBudgetAnalysis analysis;
  const FixedBudgetCard({super.key, required this.analysis});

  Color _colorOf(RangeStatus s, AppColors c) => switch (s) {
        RangeStatus.ok => AppColors.income,
        RangeStatus.warning => Colors.orange,
        RangeStatus.alert => AppColors.danger,
        RangeStatus.unknown => c.textMuted,
      };

  static String _monthName(String key) {
    final parts = key.split('-');
    final date = DateTime(int.parse(parts[0]), int.parse(parts[1]));
    return DateFormat('MMM', 'es_PE').format(date);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final a = analysis;
    final base = a.incomeBase;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.surfaceBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Fijos frente a tu ingreso',
              style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600, fontSize: 14)),
          const SizedBox(height: 8),
          if (base == null)
            Text(
              'Necesito 3 meses anteriores con ingresos registrados para comparar. Hoy no hay datos suficientes.',
              style: TextStyle(color: c.textMuted, fontSize: 12),
            )
          else ...[
            Text(
              'Ingreso base ${_money.format(base)} · promedio de '
              '${a.incomeMonths.map(_monthName).join(', ')}',
              style: TextStyle(color: c.textSecondary, fontSize: 12),
            ),
            if (a.incomeVariable)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'Tu ingreso varía mucho: la comparación usa el promedio.',
                  style: TextStyle(color: Colors.orange, fontSize: 12),
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text('Total fijos ${_money.format(a.fixedTotal)}',
                      style: TextStyle(color: c.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
                ),
                Text(
                  '${a.totalPercent!.toStringAsFixed(1)} % · hasta ${totalFixedRange.max.toStringAsFixed(0)} %',
                  style: TextStyle(color: _colorOf(a.totalStatus, c), fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final r in a.rubros)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: _colorOf(r.status, c), shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(_rubroNames[r.rubro]!,
                          style: TextStyle(color: c.textSecondary, fontSize: 12)),
                    ),
                    Text(
                      r.percent == null
                          ? _money.format(r.amount)
                          : '${_money.format(r.amount)} · ${r.percent!.toStringAsFixed(1)} %'
                              '${r.range == null ? '' : ' (hasta ${r.range!.max.toStringAsFixed(0)} %)'}',
                      style: TextStyle(color: c.textPrimary, fontSize: 12),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
