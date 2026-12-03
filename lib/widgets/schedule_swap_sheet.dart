import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:jimpitan/utils/api_service.dart';
import 'package:jimpitan/utils/app_theme.dart';
import 'package:jimpitan/utils/custom_toast.dart';

/// Menampilkan Bottom Sheet daftar & pengajuan Izin / Tukar Jadwal Ronda.
Future<void> showScheduleSwapSheet({
  required BuildContext context,
  required String villageId,
  required bool canManage,
  required List<dynamic> activeUsers,
}) async {
  final currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
  final daysIndo = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) {
      return _ScheduleSwapSheetBody(
        villageId: villageId,
        canManage: canManage,
        currentUid: currentUid,
        activeUsers: activeUsers,
        daysIndo: daysIndo,
      );
    },
  );
}

class _ScheduleSwapSheetBody extends StatefulWidget {
  final String villageId;
  final bool canManage;
  final String currentUid;
  final List<dynamic> activeUsers;
  final List<String> daysIndo;

  const _ScheduleSwapSheetBody({
    required this.villageId,
    required this.canManage,
    required this.currentUid,
    required this.activeUsers,
    required this.daysIndo,
  });

  @override
  State<_ScheduleSwapSheetBody> createState() => _ScheduleSwapSheetBodyState();
}

class _ScheduleSwapSheetBodyState extends State<_ScheduleSwapSheetBody> {
  List<Map<String, dynamic>> _swaps = [];
  bool _loading = true;
  bool _showForm = false;

  String _type = 'TUKAR';
  DateTime _selectedDate = DateTime.now();
  String? _selectedReplacementUid;
  String? _selectedReplacementName;
  final TextEditingController _reasonCtrl = TextEditingController();
  bool _notifyGroup = true;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadSwaps();
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSwaps() async {
    if (mounted) setState(() => _loading = true);
    final raw = await ApiService.getScheduleSwaps(widget.villageId);
    if (!mounted) return;
    setState(() {
      _swaps = raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      _loading = false;
    });
  }

  String _dayNameFromDate(DateTime d) {
    // DateTime.weekday: 1 = Monday .. 7 = Sunday
    return widget.daysIndo[(d.weekday - 1).clamp(0, 6)];
  }

  Color _statusColor(String status) {
    switch (status.toUpperCase()) {
      case 'DISETUJUI':
        return const Color(0xFF16A34A);
      case 'DITOLAK':
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFFD97706);
    }
  }

  Future<void> _submitForm() async {
    final reason = _reasonCtrl.text.trim();
    if (reason.isEmpty) {
      CustomToast.show(context, 'Alasan izin/tukar wajib diisi.', isError: true);
      return;
    }
    if (_type == 'TUKAR' && (_selectedReplacementName == null || _selectedReplacementName!.isEmpty)) {
      CustomToast.show(context, 'Pilih warga pengganti untuk tukar jadwal.', isError: true);
      return;
    }

    setState(() => _isSubmitting = true);
    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
    final dayStr = _dayNameFromDate(_selectedDate);
    final ok = await ApiService.createScheduleSwap(widget.villageId, {
      'type': _type,
      'dutyDate': dateStr,
      'shiftDay': dayStr,
      'replacementUid': _type == 'TUKAR' ? _selectedReplacementUid : null,
      'replacementName': _type == 'TUKAR' ? _selectedReplacementName : null,
      'reason': reason,
      'notifyGroup': _notifyGroup,
    });
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (ok) {
      _reasonCtrl.clear();
      _selectedReplacementUid = null;
      _selectedReplacementName = null;
      setState(() => _showForm = false);
      CustomToast.show(
        context,
        'Pengajuan ${_type == 'TUKAR' ? 'tukar jadwal' : 'izin jaga'} terkirim!',
        type: ToastType.success,
      );
      _loadSwaps();
    } else {
      CustomToast.show(context, 'Gagal mengirim pengajuan.', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final candidateUsers = widget.activeUsers
        .whereType<Map>()
        .where((u) => (u['uid']?.toString() ?? '') != widget.currentUid)
        .toList()
      ..sort((a, b) => (a['name'] ?? '').toString().compareTo((b['name'] ?? '').toString()));

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      expand: false,
      builder: (ctx, scrollCtrl) {
        return Padding(
          padding: EdgeInsets.only(
            left: 18,
            right: 18,
            top: 12,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.swap_horiz_rounded, color: AppTheme.primaryColor),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Izin & Tukar Jadwal Ronda',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'Koordinasi pengganti ronda lebih rapi & tercatat',
                          style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => setState(() => _showForm = !_showForm),
                    icon: Icon(_showForm ? Icons.list_alt_rounded : Icons.add_rounded, size: 18),
                    label: Text(
                      _showForm ? 'Lihat Daftar' : 'Ajukan',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _showForm
                    ? ListView(
                        controller: scrollCtrl,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: ChoiceChip(
                                  label: const Center(child: Text('Tukar Pengganti')),
                                  selected: _type == 'TUKAR',
                                  selectedColor: AppTheme.primaryColor.withValues(alpha: 0.16),
                                  onSelected: (_) => setState(() => _type = 'TUKAR'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: ChoiceChip(
                                  label: const Center(child: Text('Izin Berhalangan')),
                                  selected: _type == 'IZIN',
                                  selectedColor: Colors.orange.withValues(alpha: 0.18),
                                  onSelected: (_) => setState(() => _type = 'IZIN'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          InkWell(
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _selectedDate,
                                firstDate: DateTime.now().subtract(const Duration(days: 1)),
                                lastDate: DateTime.now().add(const Duration(days: 60)),
                              );
                              if (picked != null) {
                                setState(() => _selectedDate = picked);
                              }
                            },
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: const Color(0xFFCBD5E1)),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.calendar_today_rounded, size: 18, color: AppTheme.primaryColor),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Tanggal Jaga: ${_dayNameFromDate(_selectedDate)}, ${DateFormat('dd MMM yyyy', 'id_ID').format(_selectedDate)}',
                                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                                    ),
                                  ),
                                  const Icon(Icons.edit_calendar_outlined, size: 18, color: Colors.grey),
                                ],
                              ),
                            ),
                          ),
                          if (_type == 'TUKAR') ...[
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              initialValue: _selectedReplacementUid,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Pilih Warga Pengganti *',
                                filled: true,
                                fillColor: const Color(0xFFF8FAFC),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              items: candidateUsers.map((u) {
                                final uid = (u['uid'] ?? '').toString();
                                final name = (u['name'] ?? 'Warga').toString();
                                return DropdownMenuItem(value: uid, child: Text(name));
                              }).toList(),
                              onChanged: (val) {
                                final found = candidateUsers.firstWhere(
                                  (u) => (u['uid'] ?? '').toString() == val,
                                  orElse: () => {},
                                );
                                setState(() {
                                  _selectedReplacementUid = val;
                                  _selectedReplacementName = found['name']?.toString();
                                });
                              },
                            ),
                          ],
                          const SizedBox(height: 12),
                          TextField(
                            controller: _reasonCtrl,
                            maxLines: 3,
                            decoration: InputDecoration(
                              labelText: 'Alasan Izin / Tukar *',
                              hintText: 'Contoh: Sedang lembur / keluar kota / kurang sehat',
                              filled: true,
                              fillColor: const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Kirim info ke Grup Chat Warga RT',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                            value: _notifyGroup,
                            activeThumbColor: AppTheme.primaryColor,
                            onChanged: (v) => setState(() => _notifyGroup = v),
                          ),
                          const SizedBox(height: 10),
                          ElevatedButton.icon(
                            onPressed: _isSubmitting ? null : _submitForm,
                            icon: _isSubmitting
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.send_rounded),
                            label: Text(
                              _isSubmitting ? 'Mengirim...' : 'Kirim Pengajuan',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primaryColor,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                          ),
                        ],
                      )
                    : _loading
                        ? const Center(child: CircularProgressIndicator())
                        : _swaps.isEmpty
                            ? Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.event_available_rounded, size: 54, color: Colors.grey.shade300),
                                    const SizedBox(height: 10),
                                    const Text(
                                      'Belum ada pengajuan izin / tukar jadwal',
                                      style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                    ),
                                    const SizedBox(height: 4),
                                    const Text(
                                      'Tap tombol "+ Ajukan" di kanan atas jika berhalangan jaga ronda.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                              )
                            : ListView.builder(
                                controller: scrollCtrl,
                                itemCount: _swaps.length,
                                itemBuilder: (ctx, idx) {
                                  final s = _swaps[idx];
                                  final status = (s['status'] ?? 'MENUNGGU').toString().toUpperCase();
                                  final col = _statusColor(status);
                                  final isSwap = (s['type'] ?? 'IZIN').toString().toUpperCase() == 'TUKAR';
                                  final repName = (s['replacementName'] ?? '').toString().trim();
                                  final canDel = widget.canManage || s['requesterUid']?.toString() == widget.currentUid;

                                  return Card(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    elevation: 1,
                                    color: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      side: const BorderSide(color: Color(0xFFE2E8F0)),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: col.withValues(alpha: 0.12),
                                                  borderRadius: BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  status,
                                                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: col),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                isSwap ? 'TUKAR JAGA' : 'IZIN JAGA',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  color: isSwap ? AppTheme.primaryColor : Colors.orange.shade800,
                                                ),
                                              ),
                                              const Spacer(),
                                              if (canDel)
                                                IconButton(
                                                  padding: EdgeInsets.zero,
                                                  constraints: const BoxConstraints(),
                                                  icon: const Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
                                                  onPressed: () async {
                                                    final ok = await ApiService.deleteScheduleSwap(s['id'].toString());
                                                    if (!context.mounted) return;
                                                    if (ok) {
                                                      CustomToast.show(context, 'Pengajuan dihapus.');
                                                      _loadSwaps();
                                                    }
                                                  },
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            '${s['requesterName'] ?? 'Warga'} • ${s['shiftDay'] ?? ''}, ${s['dutyDate'] ?? ''}',
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                                          ),
                                          if (repName.isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            Text(
                                              'Pengganti: $repName',
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w600,
                                                color: Colors.teal.shade700,
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 3),
                                          Text(
                                            'Alasan: ${s['reason'] ?? '-'}',
                                            style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
                                          ),
                                          if (widget.canManage && status == 'MENUNGGU') ...[
                                            const SizedBox(height: 10),
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: OutlinedButton(
                                                    onPressed: () async {
                                                      final ok = await ApiService.updateScheduleSwapStatus(
                                                        s['id'].toString(),
                                                        {'status': 'DITOLAK'},
                                                      );
                                                      if (!context.mounted) return;
                                                      if (ok) {
                                                        CustomToast.show(context, 'Pengajuan ditolak.');
                                                        _loadSwaps();
                                                      }
                                                    },
                                                    style: OutlinedButton.styleFrom(
                                                      foregroundColor: Colors.red,
                                                      side: const BorderSide(color: Colors.red),
                                                      padding: const EdgeInsets.symmetric(vertical: 6),
                                                    ),
                                                    child: const Text('Tolak', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: ElevatedButton(
                                                    onPressed: () async {
                                                      final ok = await ApiService.updateScheduleSwapStatus(
                                                        s['id'].toString(),
                                                        {'status': 'DISETUJUI'},
                                                      );
                                                      if (!context.mounted) return;
                                                      if (ok) {
                                                        CustomToast.show(
                                                          context,
                                                          'Izin/tukar ronda disetujui.',
                                                          type: ToastType.success,
                                                        );
                                                        _loadSwaps();
                                                      }
                                                    },
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor: const Color(0xFF16A34A),
                                                      foregroundColor: Colors.white,
                                                      elevation: 0,
                                                      padding: const EdgeInsets.symmetric(vertical: 6),
                                                    ),
                                                    child: const Text('Setujui', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
              ),
            ],
          ),
        );
      },
    );
  }
}
