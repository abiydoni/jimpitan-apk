import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:jimpitan/utils/api_service.dart';

/// Kartu Grafik Ringkas Transparansi Kas RT (Pemasukan vs Pengeluaran 6 Bulan Terakhir).
class MonthlyCashflowChart extends StatefulWidget {
  final String villageId;

  const MonthlyCashflowChart({super.key, required this.villageId});

  @override
  State<MonthlyCashflowChart> createState() => _MonthlyCashflowChartState();
}

class _MonthlyCashflowChartState extends State<MonthlyCashflowChart> {
  bool _loading = true;
  List<_MonthCashItem> _months = [];
  int _selectedIdx = 5; // Default bulan terakhir (bulan ini)

  @override
  void initState() {
    super.initState();
    _loadCashflow();
  }

  Future<void> _loadCashflow() async {
    try {
      final journals = await ApiService.getDuesJournals(widget.villageId);
      final now = DateTime.now();

      // Siapkan 6 bulan terakhir (berurutan dari paling lama ke bulan ini)
      final buckets = <String, _MonthCashItem>{};
      final orderedKeys = <String>[];
      for (int i = 5; i >= 0; i--) {
        final d = DateTime(now.year, now.month - i, 1);
        final key = '${d.year}-${d.month.toString().padLeft(2, '0')}';
        final label = DateFormat('MMM', 'id_ID').format(d);
        final fullLabel = DateFormat('MMMM yyyy', 'id_ID').format(d);
        buckets[key] = _MonthCashItem(key: key, shortLabel: label, fullLabel: fullLabel);
        orderedKeys.add(key);
      }

      for (final raw in journals) {
        if (raw is! Map) continue;
        DateTime? ts;
        if (raw['timestamp'] is String) {
          ts = DateTime.tryParse(raw['timestamp'])?.toLocal();
        } else if (raw['createdAt'] is String) {
          ts = DateTime.tryParse(raw['createdAt'])?.toLocal();
        }
        if (ts == null) continue;

        final key = '${ts.year}-${ts.month.toString().padLeft(2, '0')}';
        final bucket = buckets[key];
        if (bucket == null) continue;

        final rawAmt = (raw['amount'] as num?)?.toInt() ?? 0;
        final cat = (raw['category'] ?? '').toString().toUpperCase();
        final isExpense = cat.contains('EXPENSE') || rawAmt < 0;

        if (isExpense) {
          bucket.expense += rawAmt.abs();
        } else {
          bucket.income += rawAmt.abs();
        }
      }

      if (mounted) {
        setState(() {
          _months = orderedKeys.map((k) => buckets[k]!).toList();
          _selectedIdx = _months.length - 1;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _fmtRp(int val) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(val);
  }

  String _fmtCompact(int val) {
    if (val >= 1000000) {
      return '${(val / 1000000).toStringAsFixed(val % 1000000 == 0 ? 0 : 1)}jt';
    }
    if (val >= 1000) {
      return '${(val / 1000).round()}rb';
    }
    return '$val';
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: const Center(child: CircularProgressIndicator(strokeWidth: 2.2)),
      );
    }

    if (_months.isEmpty) return const SizedBox.shrink();

    final maxVal = _months.fold<int>(
      1,
      (m, item) => [m, item.income, item.expense].reduce((a, b) => a > b ? a : b),
    );
    final selected = _months[_selectedIdx.clamp(0, _months.length - 1)];
    final totalIncome6m = _months.fold<int>(0, (s, e) => s + e.income);
    final totalExpense6m = _months.fold<int>(0, (s, e) => s + e.expense);
    final net6m = totalIncome6m - totalExpense6m;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF2FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.bar_chart_rounded,
                  color: Color(0xFF4F46E5),
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Transparansi Kas RT (6 Bulan)',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      'Ketuk batang bulan untuk melihat rincian nominal',
                      style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Ringkasan bulan terpilih
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        selected.fullLabel,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF334155),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.arrow_downward_rounded, size: 13, color: Color(0xFF16A34A)),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              _fmtRp(selected.income),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF15803D),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Container(width: 1, height: 32, color: const Color(0xFFE2E8F0)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Pengeluaran',
                        style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.arrow_upward_rounded, size: 13, color: Color(0xFFDC2626)),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              _fmtRp(selected.expense),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFB91C1C),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Grafik Batang 6 Bulan
          SizedBox(
            height: 135,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(_months.length, (i) {
                final m = _months[i];
                final isSelected = i == _selectedIdx;
                final incH = (m.income / maxVal) * 86;
                final expH = (m.expense / maxVal) * 86;
                return Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedIdx = i),
                    behavior: HitTestBehavior.opaque,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (isSelected && (m.income > 0 || m.expense > 0))
                          Text(
                            _fmtCompact(m.income >= m.expense ? m.income : m.expense),
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF334155),
                            ),
                          ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 280),
                              width: 11,
                              height: incH < 4 && m.income > 0 ? 4 : incH,
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? const Color(0xFF16A34A)
                                    : const Color(0xFF16A34A).withValues(alpha: 0.45),
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4),
                                ),
                              ),
                            ),
                            const SizedBox(width: 3),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 280),
                              width: 11,
                              height: expH < 4 && m.expense > 0 ? 4 : expH,
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? const Color(0xFFEF4444)
                                    : const Color(0xFFEF4444).withValues(alpha: 0.45),
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? const Color(0xFFEEF2FF)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            m.shortLabel,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                              color: isSelected
                                  ? const Color(0xFF4338CA)
                                  : const Color(0xFF64748B),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),

          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          const SizedBox(height: 10),

          // Legenda + Selisih Bersih 6 Bulan
          Row(
            children: [
              _legendDot(const Color(0xFF16A34A), 'Masuk'),
              const SizedBox(width: 12),
              _legendDot(const Color(0xFFEF4444), 'Keluar'),
              const Spacer(),
              Text(
                'Selisih 6 bln: ${net6m >= 0 ? '+' : '-'}${_fmtRp(net6m.abs())}',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: net6m >= 0 ? const Color(0xFF15803D) : const Color(0xFFB91C1C),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569)),
        ),
      ],
    );
  }
}

class _MonthCashItem {
  final String key;
  final String shortLabel;
  final String fullLabel;
  int income = 0;
  int expense = 0;

  _MonthCashItem({
    required this.key,
    required this.shortLabel,
    required this.fullLabel,
  });
}
