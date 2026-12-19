import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../theme/app_tokens.dart';
import '../../../widgets/soft_surface.dart';
import '../data/mall_models.dart';

/// Displays a 12-month (Jan–Dec) market price trend chart showing Highest,
/// Mean, and Lowest prices across a selected year and condition tier
/// (Brand New, Refurbished, Second Hand).
class MallPriceTrendChart extends StatefulWidget {
  const MallPriceTrendChart({
    super.key,
    required this.history,
    required this.onYearChanged,
    required this.onConditionChanged,
  });

  final MallProductPriceHistory history;
  final ValueChanged<int> onYearChanged;
  final ValueChanged<String> onConditionChanged;

  @override
  State<MallPriceTrendChart> createState() => _MallPriceTrendChartState();
}

class _MallPriceTrendChartState extends State<MallPriceTrendChart> {
  int? _selectedMonthIndex;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final history = widget.history;
    final selectedPoint = _selectedMonthIndex != null &&
            _selectedMonthIndex! >= 0 &&
            _selectedMonthIndex! < history.months.length
        ? history.months[_selectedMonthIndex!]
        : null;

    return SoftSurface(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('12-Month Market Price Structure', style: textTheme.titleMedium),
              DropdownButton<int>(
                value: history.year,
                underline: const SizedBox.shrink(),
                items: [
                  for (final y in history.availableYears)
                    DropdownMenuItem(value: y, child: Text('$y')),
                ],
                onChanged: (y) {
                  if (y != null) widget.onYearChanged(y);
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final entry in const [
                  ('all', 'All Conditions'),
                  ('brand_new', 'Brand New'),
                  ('refurbished', 'Refurbished'),
                  ('second_hand', 'Second Hand'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.xs),
                    child: ChoiceChip(
                      label: Text(entry.$2),
                      selected: history.conditionTier == entry.$1,
                      onSelected: (_) => widget.onConditionChanged(entry.$1),
                    ),
                  ),
              ],
            ),
          ),
          if (history.byCondition.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                for (final tier in history.byCondition)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.xs),
                      child: Container(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tier.displayLabel, style: textTheme.labelSmall),
                            Text(
                              formatMinorMoney(tier.meanPriceMinor, history.currency),
                              style: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            Text(
                              '${formatMinorMoney(tier.lowestPriceMinor, '')} - ${formatMinorMoney(tier.highestPriceMinor, '')}',
                              style: textTheme.labelSmall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          const Row(
            children: [
              _LegendDot(color: Color(0xFFEF4444), label: 'Highest'),
              SizedBox(width: AppSpacing.md),
              _LegendDot(color: Color(0xFF2563EB), label: 'Mean'),
              SizedBox(width: AppSpacing.md),
              _LegendDot(color: Color(0xFF10B981), label: 'Lowest'),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 180,
            width: double.infinity,
            child: LayoutBuilder(
              builder: (context, constraints) {
                return GestureDetector(
                  onTapDown: (details) {
                    if (history.months.isEmpty) return;
                    final idx = ((details.localPosition.dx / constraints.maxWidth) *
                            history.months.length)
                        .floor()
                        .clamp(0, history.months.length - 1);
                    setState(() => _selectedMonthIndex = idx);
                  },
                  child: CustomPaint(
                    painter: _TwelveMonthLinePainter(
                      months: history.months,
                      gridColor: theme.dividerColor.withValues(alpha: 0.35),
                      selectedIndex: _selectedMonthIndex,
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final m in history.months)
                Text(
                  m.label.isNotEmpty ? m.label.substring(0, 1) : '${m.month}',
                  style: textTheme.labelSmall,
                ),
            ],
          ),
          if (selectedPoint != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              '${selectedPoint.label} ${history.year} (${selectedPoint.sampleCount} samples): '
              'Low ${formatMinorMoney(selectedPoint.lowestPriceMinor, history.currency)} · '
              'Mean ${formatMinorMoney(selectedPoint.meanPriceMinor, history.currency)} · '
              'High ${formatMinorMoney(selectedPoint.highestPriceMinor, history.currency)}',
              style: textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

class _TwelveMonthLinePainter extends CustomPainter {
  _TwelveMonthLinePainter({
    required this.months,
    required this.gridColor,
    required this.selectedIndex,
  });

  final List<MallMonthlyPricePoint> months;
  final Color gridColor;
  final int? selectedIndex;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    for (int i = 0; i <= 4; i++) {
      final y = size.height * (i / 4);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    if (months.isEmpty) return;

    int maxVal = 0;
    for (final m in months) {
      maxVal = math.max(maxVal, m.highestPriceMinor);
    }
    if (maxVal <= 0) return;

    void drawSeries(int Function(MallMonthlyPricePoint) pick, Color color) {
      final paint = Paint()
        ..color = color
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      final path = Path();
      bool started = false;
      final stepX = months.length > 1 ? size.width / (months.length - 1) : size.width;

      for (int i = 0; i < months.length; i++) {
        final v = pick(months[i]);
        if (v <= 0) continue;
        final x = i * stepX;
        final y = size.height - ((v / maxVal) * (size.height - 12)) - 6;
        if (!started) {
          path.moveTo(x, y);
          started = true;
        } else {
          path.lineTo(x, y);
        }
        canvas.drawCircle(Offset(x, y), selectedIndex == i ? 4.5 : 2.5, Paint()..color = color);
      }
      if (started) {
        canvas.drawPath(path, paint);
      }
    }

    drawSeries((m) => m.highestPriceMinor, const Color(0xFFEF4444));
    drawSeries((m) => m.meanPriceMinor, const Color(0xFF2563EB));
    drawSeries((m) => m.lowestPriceMinor, const Color(0xFF10B981));
  }

  @override
  bool shouldRepaint(covariant _TwelveMonthLinePainter oldDelegate) {
    return oldDelegate.months != months || oldDelegate.selectedIndex != selectedIndex;
  }
}
