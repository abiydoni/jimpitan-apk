import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:jimpitan/utils/api_service.dart';

/// Kartu Grafik Transparansi Keuangan RT (3 Mode):
/// 1. Kas Umum (`journalType == 'UMUM'`, Pemasukan vs Pengeluaran 6 bulan terakhir)
/// 2. Kas Khusus (`journalType == 'KHUSUS'`, bisa difilter Semua / per Tarif, 6 bulan terakhir)
/// 3. Pendapatan Jimpitan per Hari (14 hari terakhir dari `jimpitan_history`)
class MonthlyCashflowChart extends StatefulWidget {
  final String villageId;

  const MonthlyCashflowChart({super.key, required this.villageId});

  @override
  State<MonthlyCashflowChart> createState() => _MonthlyCashflowChartState();
}

class _MonthlyCashflowChartState extends State<MonthlyCashflowChart> {
  bool _loading = true;
  int _activeTab = 0; // 0 = Jimpitan per Hari, 1 = Kas Umum, 2 = Kas Khusus

  List<Map<String, dynamic>> _allJournals = [];
  List<Map<String, dynamic>> _allJimpitan = [];
  List<Map<String, dynamic>> _tariffs = [];

  String _selectedTariffId = 'ALL'; // Filter untuk Kas Khusus
  int _selectedMonthIdx = 5;
  int _selectedDayIdx = 13;

  @override
  void initState() {
    super.initState();
    _loadAllData();
  }

  Future<void> _loadAllData() async {
    if (mounted) setState(() => _loading = true);
    try {
      final results = await Future.wait([
        ApiService.getDuesJournals(widget.villageId),
        ApiService.getJimpitanHistory(widget.villageId),
        ApiService.getTariffs(widget.villageId),
      ]);

      if (!mounted) return;
      setState(() {
        _allJournals = results[0]
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _allJimpitan = results[1]
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _tariffs = results[2]
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _selectedMonthIdx = 5;
        _selectedDayIdx = 13;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<_MonthCashItem> _buildMonthlyBuckets(String journalType, {String tariffId = 'ALL'}) {
    final now = DateTime.now();
    final buckets = <String, _MonthCashItem>{};
    final orderedKeys = <String>[];

    for (int i = 5; i >= 0; i--) {
      final d = DateTime(now.year, now.month - i, 1);
      final key = '${d.year}-${d.month.toString().padLeft(2, '0')}';
      buckets[key] = _MonthCashItem(
        key: key,
        shortLabel: DateFormat('MMM', 'id_ID').format(d),
        fullLabel: DateFormat('MMMM yyyy', 'id_ID').format(d),
      );
      orderedKeys.add(key);
    }

    for (final raw in _allJournals) {
      final jt = (raw['journalType'] ?? '').toString().toUpperCase();
      if (jt != journalType) continue;

      if (journalType == 'KHUSUS' && tariffId != 'ALL') {
        final tid = (raw['tariffId'] ?? '').toString();
        if (tid != tariffId) continue;
      }

      DateTime? ts;
      if (raw['timestamp'] is String && (raw['timestamp'] as String).isNotEmpty) {
        ts = DateTime.tryParse(raw['timestamp'])?.toLocal();
      } else if (raw['createdAt'] is String && (raw['createdAt'] as String).isNotEmpty) {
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

    return orderedKeys.map((k) => buckets[k]!).toList();
  }

  List<_DayJimpitanItem> _buildDailyJimpitanBuckets({int days = 14}) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final buckets = <String, _DayJimpitanItem>{};
    final orderedKeys = <String>[];

    for (int i = days - 1; i >= 0; i--) {
      final d = today.subtract(Duration(days: i));
      final key = DateFormat('yyyy-MM-dd').format(d);
      buckets[key] = _DayJimpitanItem(
        key: key,
        shortLabel: DateFormat('dd/MM').format(d),
        dayName: DateFormat('EEE', 'id_ID').format(d),
        fullLabel: DateFormat('EEEE, dd MMM yyyy', 'id_ID').format(d),
      );
      orderedKeys.add(key);
    }

    for (final raw in _allJimpitan) {
      // Abaikan entri TAGIHAN pelunasan bulanan agar murni pendapatan jimpitan harian
      final type = (raw['type'] ?? '').toString().toUpperCase();
      if (type == 'TAGIHAN') continue;

      String dateKey = (raw['date'] ?? '').toString().trim();
      if (dateKey.length >= 10) {
        dateKey = dateKey.substring(0, 10);
      } else if (raw['timestamp'] is String) {
        final ts = DateTime.tryParse(raw['timestamp'])?.toLocal();
        if (ts != null) {
          dateKey = DateFormat('yyyy-MM-dd').format(ts);
        }
      }

      final bucket = buckets[dateKey];
      if (bucket == null) continue;

      final amt = (raw['amount'] as num?)?.toInt() ?? 0;
      bucket.amount += amt.abs();
      bucket.houseCount += 1;
    }

    return orderedKeys.map((k) => buckets[k]!).toList();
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
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: const Center(child: CircularProgressIndicator(strokeWidth: 2.2)),
      );
    }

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
          // Header Judul & Refresh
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
                      'Grafik Keuangan & Jimpitan',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      'Ketuk batang grafik untuk rincian nominal',
                      style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _loadAllData,
                tooltip: 'Muat ulang grafik',
                icon: const Icon(Icons.refresh_rounded, size: 20, color: Color(0xFF64748B)),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 3 Pilihan Tab: Jimpitan/Hari | Kas Umum | Kas Khusus
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                _buildTabButton(0, 'Jimpitan/Hari'),
                _buildTabButton(1, 'Kas Umum'),
                _buildTabButton(2, 'Kas Khusus'),
              ],
            ),
          ),

          // Filter per Tarif (hanya muncul di tab Kas Khusus)
          if (_activeTab == 2 && _tariffs.isNotEmpty) ...[
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildTariffChip('ALL', 'Semua Tarif'),
                  ..._tariffs.map((t) {
                    final id = (t['id'] ?? '').toString();
                    final name = (t['name'] ?? 'Tarif').toString();
                    return _buildTariffChip(id, name);
                  }),
                ],
              ),
            ),
          ],

          const SizedBox(height: 12),

          if (_activeTab == 0)
            _buildDailyJimpitanView(_buildDailyJimpitanBuckets(days: 14))
          else if (_activeTab == 1)
            _buildMonthlyCashView(
              _buildMonthlyBuckets('UMUM'),
              subtitle: 'Kas Umum (6 Bulan)',
            )
          else
            _buildMonthlyCashView(
              _buildMonthlyBuckets('KHUSUS', tariffId: _selectedTariffId),
              subtitle: 'Kas Khusus (6 Bulan)',
            ),
        ],
      ),
    );
  }

  Widget _buildTabButton(int index, String label) {
    final active = _activeTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _activeTab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: active ? FontWeight.bold : FontWeight.w500,
              color: active ? const Color(0xFF4338CA) : const Color(0xFF64748B),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTariffChip(String id, String label) {
    final selected = _selectedTariffId == id;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        visualDensity: VisualDensity.compact,
        selectedColor: const Color(0xFFEEF2FF),
        labelStyle: TextStyle(
          fontSize: 11,
          fontWeight: selected ? FontWeight.bold : FontWeight.w500,
          color: selected ? const Color(0xFF4338CA) : const Color(0xFF475569),
        ),
        onSelected: (_) => setState(() => _selectedTariffId = id),
      ),
    );
  }

  Widget _buildMonthlyCashView(List<_MonthCashItem> months, {required String subtitle}) {
    final maxVal = months.fold<int>(
      1,
      (m, item) => [m, item.income, item.expense].reduce((a, b) => a > b ? a : b),
    );
    final selected = months[_selectedMonthIdx.clamp(0, months.length - 1)];
    final totalIncome6m = months.fold<int>(0, (s, e) => s + e.income);
    final totalExpense6m = months.fold<int>(0, (s, e) => s + e.expense);
    final net6m = totalIncome6m - totalExpense6m;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
                      '${selected.fullLabel} • Masuk',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF475569),
                      ),
                      overflow: TextOverflow.ellipsis,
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
                      style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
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
        const SizedBox(height: 14),

        // Grafik Batang 6 Bulan
        SizedBox(
          height: 135,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(months.length, (i) {
              final m = months[i];
              final isSelected = i == _selectedMonthIdx;
              final incH = (m.income / maxVal) * 86;
              final expH = (m.expense / maxVal) * 86;
              return Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _selectedMonthIdx = i),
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
                            duration: const Duration(milliseconds: 260),
                            width: 11,
                            height: incH < 4 && m.income > 0 ? 4 : incH,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(0xFF16A34A)
                                  : const Color(0xFF16A34A).withValues(alpha: 0.45),
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                            ),
                          ),
                          const SizedBox(width: 3),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 260),
                            width: 11,
                            height: expH < 4 && m.expense > 0 ? 4 : expH,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(0xFFEF4444)
                                  : const Color(0xFFEF4444).withValues(alpha: 0.45),
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: isSelected ? const Color(0xFFEEF2FF) : Colors.transparent,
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
        Row(
          children: [
            _legendDot(const Color(0xFF16A34A), 'Masuk'),
            const SizedBox(width: 10),
            _legendDot(const Color(0xFFEF4444), 'Keluar'),
            const Spacer(),
            Flexible(
              child: Text(
                '$subtitle: ${net6m >= 0 ? '+' : '-'}${_fmtRp(net6m.abs())}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: net6m >= 0 ? const Color(0xFF15803D) : const Color(0xFFB91C1C),
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDailyJimpitanView(List<_DayJimpitanItem> days) {
    final maxVal = days.fold<int>(1, (m, d) => d.amount > m ? d.amount : m);
    final selected = days[_selectedDayIdx.clamp(0, days.length - 1)];
    final total14d = days.fold<int>(0, (s, d) => s + d.amount);
    final activeDays = days.where((d) => d.amount > 0).length;
    final avgPerActiveDay = activeDays > 0 ? (total14d / activeDays).round() : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Ringkasan tanggal terpilih
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF0F9FF),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFBAE6FD)),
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
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0C4A6E),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _fmtRp(selected.amount),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0369A1),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    Text(
                      '${selected.houseCount}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0284C7),
                      ),
                    ),
                    const Text(
                      'Rumah',
                      style: TextStyle(fontSize: 10, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Grafik Batang 14 Hari Terakhir (bisa digeser horizontal)
        SizedBox(
          height: 145,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true, // Mulai dari hari terbaru di sisi kanan
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(days.length, (i) {
                final d = days[i];
                final isSelected = i == _selectedDayIdx;
                final ratio = maxVal > 0 ? (d.amount / maxVal).clamp(0.0, 1.0) : 0.0;
                final barH = ratio * 86;
                // Skala warna dinamis: pendapatan tertinggi paling gelap, semakin rendah semakin terang
                final Color barColor = d.amount <= 0
                    ? const Color(0xFFE2E8F0)
                    : (Color.lerp(
                          const Color(0xFFBAE6FD), // Paling rendah: biru muda terang
                          const Color(0xFF0C4A6E), // Paling tinggi: biru tua gelap
                          ratio,
                        ) ??
                        const Color(0xFF0284C7));
                return GestureDetector(
                  onTap: () => setState(() => _selectedDayIdx = i),
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    width: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (d.amount > 0)
                          Text(
                            _fmtCompact(d.amount),
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                              color: isSelected
                                  ? const Color(0xFF0C4A6E)
                                  : const Color(0xFF64748B),
                            ),
                          ),
                        const SizedBox(height: 4),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 240),
                          width: 18,
                          height: barH < 4 && d.amount > 0 ? 4 : barH,
                          decoration: BoxDecoration(
                            color: barColor,
                            border: isSelected
                                ? Border.all(
                                    color: const Color(0xFF1E3A8A),
                                    width: 1.6,
                                  )
                                : null,
                            boxShadow: isSelected && d.amount > 0
                                ? [
                                    BoxShadow(
                                      color: barColor.withValues(alpha: 0.45),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ]
                                : null,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                          decoration: BoxDecoration(
                            color: isSelected ? const Color(0xFFE0F2FE) : Colors.transparent,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Column(
                            children: [
                              Text(
                                d.shortLabel,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                  color: isSelected
                                      ? const Color(0xFF0369A1)
                                      : const Color(0xFF475569),
                                ),
                              ),
                              Text(
                                d.dayName,
                                style: const TextStyle(
                                  fontSize: 8.5,
                                  color: Color(0xFF94A3B8),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Divider(height: 1, color: Color(0xFFE2E8F0)),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                'Total 14 hari: ${_fmtRp(total14d)}',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                ),
              ),
            ),
            Text(
              'Rata-rata: ${_fmtRp(avgPerActiveDay)}/hari',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF0369A1),
              ),
            ),
          ],
        ),
      ],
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

class _DayJimpitanItem {
  final String key;
  final String shortLabel;
  final String dayName;
  final String fullLabel;
  int amount = 0;
  int houseCount = 0;

  _DayJimpitanItem({
    required this.key,
    required this.shortLabel,
    required this.dayName,
    required this.fullLabel,
  });
}
