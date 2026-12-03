import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:jimpitan/utils/api_service.dart';
import 'package:jimpitan/utils/app_theme.dart';
import 'package:jimpitan/utils/custom_toast.dart';
import 'package:jimpitan/widgets/custom_gradient_app_bar.dart';

class EmergencyPage extends StatefulWidget {
  final String villageId;
  final Map<String, bool> permissions;
  final List<String> currentUserRoles;

  const EmergencyPage({
    super.key,
    required this.villageId,
    required this.permissions,
    this.currentUserRoles = const [],
  });

  @override
  State<EmergencyPage> createState() => _EmergencyPageState();
}

class _EmergencyPageState extends State<EmergencyPage> {
  List<Map<String, dynamic>> _contacts = [];
  bool _isLoading = true;

  static const List<Map<String, dynamic>> _nationalHotlines = [
    {'label': 'Darurat', 'number': '112', 'icon': Icons.emergency_rounded, 'color': Color(0xFFDC2626)},
    {'label': 'Polisi', 'number': '110', 'icon': Icons.local_police_rounded, 'color': Color(0xFF1D4ED8)},
    {'label': 'Damkar', 'number': '113', 'icon': Icons.local_fire_department_rounded, 'color': Color(0xFFEA580C)},
    {'label': 'Ambulans', 'number': '119', 'icon': Icons.medical_services_rounded, 'color': Color(0xFF059669)},
    {'label': 'PLN', 'number': '123', 'icon': Icons.bolt_rounded, 'color': Color(0xFFD97706)},
  ];

  static const List<Map<String, dynamic>> _contactCategories = [
    {'id': 'RT', 'label': 'Pengurus RT/RW', 'icon': Icons.account_balance_rounded, 'color': Color(0xFF4F46E5)},
    {'id': 'KEAMANAN', 'label': 'Keamanan / Hansip', 'icon': Icons.security_rounded, 'color': Color(0xFF0F766E)},
    {'id': 'MEDIS', 'label': 'Medis / Puskesmas', 'icon': Icons.local_hospital_rounded, 'color': Color(0xFF059669)},
    {'id': 'DAMKAR', 'label': 'Pemadam Kebakaran', 'icon': Icons.local_fire_department_rounded, 'color': Color(0xFFEA580C)},
    {'id': 'POLISI', 'label': 'Polsek / Bhabinkamtibmas', 'icon': Icons.local_police_rounded, 'color': Color(0xFF1D4ED8)},
    {'id': 'UTILITAS', 'label': 'PLN / PDAM / Bengkel', 'icon': Icons.build_rounded, 'color': Color(0xFFD97706)},
    {'id': 'LAINNYA', 'label': 'Lainnya', 'icon': Icons.phone_in_talk_rounded, 'color': Color(0xFF475569)},
  ];

  bool get _isAdmin =>
      widget.currentUserRoles.contains('SUPER_ADMIN') ||
      widget.currentUserRoles.contains('ADMIN_DESA');

  bool get _canCreate => _isAdmin || widget.permissions['create'] == true;
  bool get _canEdit => _isAdmin || widget.permissions['edit'] == true;
  bool get _canDelete => _isAdmin || widget.permissions['delete'] == true;

  @override
  void initState() {
    super.initState();
    _loadContacts();
  }

  Future<void> _loadContacts() async {
    if (mounted) setState(() => _isLoading = true);
    final raw = await ApiService.getEmergencyContacts(widget.villageId);
    if (!mounted) return;
    setState(() {
      _contacts = raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      _isLoading = false;
    });
  }

  Map<String, dynamic> _catMeta(String cat) {
    final upper = cat.toUpperCase();
    return _contactCategories.firstWhere(
      (c) => c['id'] == upper,
      orElse: () => _contactCategories.last,
    );
  }

  Future<void> _dialNumber(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: cleaned);
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        CustomToast.show(context, 'Tidak dapat membuka aplikasi telepon.', isError: true);
      }
    } catch (_) {
      if (mounted) {
        CustomToast.show(context, 'Gagal membuka telepon untuk $cleaned.', isError: true);
      }
    }
  }

  Future<void> _openWhatsApp(String phone) async {
    var digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return;
    if (digits.startsWith('0')) {
      digits = '62${digits.substring(1)}';
    }
    final uri = Uri.parse('https://wa.me/$digits');
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        CustomToast.show(context, 'Tidak dapat membuka WhatsApp.', isError: true);
      }
    } catch (_) {
      if (mounted) {
        CustomToast.show(context, 'Gagal membuka WhatsApp.', isError: true);
      }
    }
  }

  Future<void> _showPanicAlertSheet() async {
    final alertTypes = [
      {'label': 'Kebakaran', 'icon': Icons.local_fire_department_rounded},
      {'label': 'Keamanan / Pencurian', 'icon': Icons.gpp_maybe_rounded},
      {'label': 'Darurat Medis / Sakit', 'icon': Icons.medical_services_rounded},
      {'label': 'Bencana / Pohon Tumbang', 'icon': Icons.thunderstorm_rounded},
      {'label': 'Butuh Bantuan Warga Segera', 'icon': Icons.sos_rounded},
    ];
    String selectedType = alertTypes.first['label'] as String;
    final notesCtrl = TextEditingController();
    bool isSending = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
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
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.crisis_alert_rounded,
                            color: Colors.red.shade700,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Kirim Laporan Darurat',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF991B1B),
                                ),
                              ),
                              Text(
                                'Akan langsung dikirim ke Grup Warga RT & notifikasi HP seluruh warga.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Pilih Jenis Kejadian:',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF334155),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: alertTypes.map((t) {
                        final label = t['label'] as String;
                        final selected = selectedType == label;
                        return ChoiceChip(
                          avatar: Icon(
                            t['icon'] as IconData,
                            size: 16,
                            color: selected ? Colors.red.shade700 : Colors.grey.shade600,
                          ),
                          label: Text(label),
                          selected: selected,
                          selectedColor: Colors.red.shade50,
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                            color: selected ? Colors.red.shade800 : const Color(0xFF334155),
                          ),
                          onSelected: (_) => setSheetState(() => selectedType = label),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: 'Keterangan Singkat / Patokan Lokasi (Opsional)',
                        hintText: 'Contoh: Dekat mushola / blok B no. 12',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: isSending
                          ? null
                          : () async {
                              setSheetState(() => isSending = true);
                              final ok = await ApiService.sendEmergencyAlert(
                                widget.villageId,
                                {
                                  'alertType': selectedType,
                                  'notes': notesCtrl.text.trim(),
                                },
                              );
                              if (!sheetCtx.mounted) return;
                              if (ok) {
                                Navigator.of(sheetCtx).pop();
                                if (mounted) {
                                  CustomToast.show(
                                    context,
                                    'Laporan darurat terkirim ke Grup Warga & Pengurus RT!',
                                    type: ToastType.success,
                                  );
                                }
                              } else {
                                setSheetState(() => isSending = false);
                                if (mounted) {
                                  CustomToast.show(
                                    context,
                                    'Gagal mengirim laporan darurat. Coba hubungi langsung nomor darurat.',
                                    isError: true,
                                  );
                                }
                              }
                            },
                      icon: isSending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.campaign_rounded),
                      label: Text(
                        isSending ? 'Mengirim Sinyal Darurat...' : 'KIRIM LAPORAN DARURAT SEKARANG',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red.shade600,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showContactFormSheet({Map<String, dynamic>? existing}) async {
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(text: existing?['name']?.toString() ?? '');
    final roleCtrl = TextEditingController(text: existing?['roleLabel']?.toString() ?? '');
    final phoneCtrl = TextEditingController(text: existing?['phone']?.toString() ?? '');
    final notesCtrl = TextEditingController(text: existing?['notes']?.toString() ?? '');
    String category = (existing?['category'] ?? 'RT').toString().toUpperCase();
    bool isSaving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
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
                    const SizedBox(height: 14),
                    Text(
                      isEdit ? 'Edit Kontak Penting' : 'Tambah Kontak Penting RT',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: _contactCategories.any((c) => c['id'] == category)
                          ? category
                          : 'RT',
                      decoration: InputDecoration(
                        labelText: 'Kategori',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      items: _contactCategories
                          .map(
                            (c) => DropdownMenuItem<String>(
                              value: c['id'] as String,
                              child: Text(c['label'] as String),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setSheetState(() => category = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        labelText: 'Nama Kontak / Instansi *',
                        hintText: 'Contoh: Pak Budi (Ketua RT 07)',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: roleCtrl,
                      decoration: InputDecoration(
                        labelText: 'Jabatan / Keterangan Peran',
                        hintText: 'Contoh: Ketua RT / Bidan Desa / Keamanan',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: 'Nomor Telepon / WhatsApp *',
                        hintText: 'Contoh: 081234567890',
                        prefixIcon: const Icon(Icons.phone_outlined, size: 20),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesCtrl,
                      decoration: InputDecoration(
                        labelText: 'Catatan Tambahan (Opsional)',
                        hintText: 'Contoh: Siaga 24 Jam / Khusus Ambulans Desa',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: isSaving
                          ? null
                          : () async {
                              final name = nameCtrl.text.trim();
                              final phone = phoneCtrl.text.trim();
                              if (name.isEmpty || phone.isEmpty) {
                                CustomToast.show(
                                  context,
                                  'Nama dan nomor telepon wajib diisi.',
                                  isError: true,
                                );
                                return;
                              }
                              setSheetState(() => isSaving = true);
                              final payload = {
                                'name': name,
                                'roleLabel': roleCtrl.text.trim(),
                                'phone': phone,
                                'category': category,
                                'notes': notesCtrl.text.trim(),
                              };
                              final ok = isEdit
                                  ? await ApiService.updateEmergencyContact(
                                      existing['id'].toString(),
                                      payload,
                                    )
                                  : await ApiService.createEmergencyContact(
                                      widget.villageId,
                                      payload,
                                    );
                              if (!sheetCtx.mounted) return;
                              if (ok) {
                                Navigator.of(sheetCtx).pop();
                                if (mounted) {
                                  CustomToast.show(
                                    context,
                                    isEdit
                                        ? 'Kontak berhasil diperbarui.'
                                        : 'Kontak berhasil ditambahkan.',
                                    type: ToastType.success,
                                  );
                                }
                                _loadContacts();
                              } else {
                                setSheetState(() => isSaving = false);
                                if (mounted) {
                                  CustomToast.show(
                                    context,
                                    'Gagal menyimpan kontak.',
                                    isError: true,
                                  );
                                }
                              }
                            },
                      icon: const Icon(Icons.save_rounded),
                      label: Text(
                        isSaving ? 'Menyimpan...' : 'Simpan Kontak',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _confirmDeleteContact(Map<String, dynamic> c) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Kontak?'),
        content: Text('Kontak "${c['name']}" akan dihapus dari daftar.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    final ok = await ApiService.deleteEmergencyContact(c['id'].toString());
    if (!mounted) return;
    if (ok) {
      CustomToast.show(context, 'Kontak dihapus.');
      _loadContacts();
    } else {
      CustomToast.show(context, 'Gagal menghapus kontak.', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: const CustomGradientAppBar(title: Text('Kontak & Lapor Darurat')),
      floatingActionButton: _canCreate
          ? FloatingActionButton.extended(
              onPressed: () => _showContactFormSheet(),
              backgroundColor: AppTheme.primaryColor,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_call),
              label: const Text(
                'Tambah Kontak',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _loadContacts,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 88),
          children: [
            // Kartu Tombol Lapor Darurat Lingkungan
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.red.shade600, Colors.red.shade800],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: Colors.red.withValues(alpha: 0.25),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.crisis_alert_rounded, color: Colors.white, size: 28),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Butuh Bantuan Darurat RT?',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Kirim peringatan cepat ke Grup Chat Warga & notifikasi HP seluruh warga/pengurus RT di lingkungan Anda.',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.92),
                      fontSize: 12.5,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _showPanicAlertSheet,
                      icon: Icon(Icons.sos_rounded, color: Colors.red.shade700),
                      label: Text(
                        'LAPOR DARURAT KE GRUP RT',
                        style: TextStyle(
                          color: Colors.red.shade800,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            // Strip Nomor Darurat Nasional (1-Tap Dial)
            const Text(
              'Layanan Darurat Nasional (1-Tap Telepon)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Color(0xFF334155),
              ),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _nationalHotlines.map((h) {
                  final color = h['color'] as Color;
                  return Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: InkWell(
                      onTap: () => _dialNumber(h['number'] as String),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        width: 86,
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: color.withValues(alpha: 0.25)),
                        ),
                        child: Column(
                          children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: color.withValues(alpha: 0.12),
                              child: Icon(
                                h['icon'] as IconData,
                                color: color,
                                size: 19,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              h['number'] as String,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: color,
                              ),
                            ),
                            Text(
                              h['label'] as String,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF475569),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),

            const SizedBox(height: 20),

            // Daftar Kontak Penting Desa / RT
            const Text(
              'Kontak Penting Lingkungan RT',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Color(0xFF334155),
              ),
            ),
            const SizedBox(height: 10),

            if (_isLoading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_contacts.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.contact_phone_outlined,
                      size: 48,
                      color: Colors.grey.shade300,
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Belum ada kontak penting desa',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF475569),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _canCreate
                          ? 'Tambahkan nomor Ketua RT, Keamanan, Bidan/Puskesmas, atau Ambulans desa agar warga mudah menghubungi.'
                          : 'Pengurus RT belum menambahkan daftar nomor penting lingkungan.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              )
            else
              ..._contacts.map((c) {
                final meta = _catMeta(c['category']?.toString() ?? 'RT');
                final color = meta['color'] as Color;
                final phone = (c['phone'] ?? '').toString();
                final roleLabel = (c['roleLabel'] ?? '').toString().trim();
                final notes = (c['notes'] ?? '').toString().trim();

                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  elevation: 1,
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: color.withValues(alpha: 0.12),
                              child: Icon(
                                meta['icon'] as IconData,
                                color: color,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    c['name']?.toString() ?? '-',
                                    style: const TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                  Text(
                                    roleLabel.isNotEmpty
                                        ? '$roleLabel • $phone'
                                        : phone,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: Color(0xFF475569),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_canEdit || _canDelete)
                              PopupMenuButton<String>(
                                padding: EdgeInsets.zero,
                                icon: const Icon(
                                  Icons.more_vert,
                                  size: 20,
                                  color: Color(0xFF64748B),
                                ),
                                onSelected: (val) {
                                  if (val == 'edit') {
                                    _showContactFormSheet(existing: c);
                                  } else if (val == 'delete') {
                                    _confirmDeleteContact(c);
                                  }
                                },
                                itemBuilder: (_) => [
                                  if (_canEdit)
                                    const PopupMenuItem(
                                      value: 'edit',
                                      child: Text('Edit'),
                                    ),
                                  if (_canDelete)
                                    const PopupMenuItem(
                                      value: 'delete',
                                      child: Text(
                                        'Hapus',
                                        style: TextStyle(color: Colors.red),
                                      ),
                                    ),
                                ],
                              ),
                          ],
                        ),
                        if (notes.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            notes,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _dialNumber(phone),
                                icon: const Icon(Icons.call_rounded, size: 16),
                                label: const Text(
                                  'Telepon',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppTheme.primaryColor,
                                  side: BorderSide(
                                    color: AppTheme.primaryColor.withValues(alpha: 0.4),
                                  ),
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () => _openWhatsApp(phone),
                                icon: const Icon(Icons.chat_rounded, size: 16),
                                label: const Text(
                                  'WhatsApp',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF16A34A),
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
