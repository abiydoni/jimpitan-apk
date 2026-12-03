import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:jimpitan/utils/api_service.dart';
import 'package:jimpitan/utils/app_theme.dart';
import 'package:jimpitan/utils/custom_toast.dart';
import 'package:jimpitan/utils/image_compressor.dart';
import 'package:jimpitan/utils/letter_pdf_helper.dart';
import 'package:jimpitan/widgets/custom_gradient_app_bar.dart';

class CitizenServicesPage extends StatefulWidget {
  final String villageId;
  final Map<String, bool> permissions;
  final List<String> currentUserRoles;

  const CitizenServicesPage({
    super.key,
    required this.villageId,
    required this.permissions,
    this.currentUserRoles = const [],
  });

  @override
  State<CitizenServicesPage> createState() => _CitizenServicesPageState();
}

class _CitizenServicesPageState extends State<CitizenServicesPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  List<Map<String, dynamic>> _reports = [];
  List<Map<String, dynamic>> _letters = [];
  bool _loadingReports = true;
  bool _loadingLetters = true;
  String _reportStatusFilter = 'SEMUA';
  String _villageName = 'Lingkungan RT';
  String _villageAddress = '';

  static const List<Map<String, dynamic>> _reportCategories = [
    {'id': 'FASILITAS', 'label': 'Fasilitas / Lampu', 'icon': Icons.lightbulb_outline_rounded},
    {'id': 'KEBERSIHAN', 'label': 'Kebersihan / Saluran', 'icon': Icons.cleaning_services_rounded},
    {'id': 'KEAMANAN', 'label': 'Keamanan', 'icon': Icons.security_rounded},
    {'id': 'USULAN', 'label': 'Usulan / Aspirasi', 'icon': Icons.forum_outlined},
    {'id': 'LAINNYA', 'label': 'Lainnya', 'icon': Icons.more_horiz_rounded},
  ];

  static const List<String> _letterTypes = [
    'Surat Pengantar KTP / e-KTP',
    'Surat Pengantar Kartu Keluarga (KK)',
    'Surat Keterangan Domisili',
    'Surat Keterangan Tidak Mampu (SKTM)',
    'Surat Pengantar Nikah',
    'Surat Keterangan Usaha (SKU)',
    'Surat Pengantar SKCK',
    'Surat Keterangan Kematian',
    'Surat Pengantar Lainnya',
  ];

  String get _currentUid => FirebaseAuth.instance.currentUser?.uid ?? '';

  bool get _isAdmin =>
      widget.currentUserRoles.contains('SUPER_ADMIN') ||
      widget.currentUserRoles.contains('ADMIN_DESA') ||
      widget.currentUserRoles.contains('KETUA_RT') ||
      widget.currentUserRoles.contains('PENGURUS') ||
      widget.currentUserRoles.contains('SEKRETARIS') ||
      widget.permissions['edit'] == true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    _loadVillageInfo();
    _loadReports();
    _loadLetters();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadVillageInfo() async {
    try {
      final v = await ApiService.getVillage(widget.villageId);
      if (v != null && mounted) {
        setState(() {
          _villageName = (v['name'] ?? 'Lingkungan RT').toString();
          _villageAddress = (v['address'] ?? '').toString();
        });
      }
    } catch (_) {}
  }

  Future<void> _loadReports() async {
    if (mounted) setState(() => _loadingReports = true);
    final raw = await ApiService.getCitizenReports(widget.villageId);
    if (!mounted) return;
    setState(() {
      _reports = raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      _loadingReports = false;
    });
  }

  Future<void> _loadLetters() async {
    if (mounted) setState(() => _loadingLetters = true);
    final raw = await ApiService.getLetterRequests(widget.villageId);
    if (!mounted) return;
    setState(() {
      _letters = raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      _loadingLetters = false;
    });
  }

  String _formatDate(dynamic raw) {
    if (raw == null) return '-';
    final dt = DateTime.tryParse(raw.toString())?.toLocal();
    if (dt == null) return raw.toString();
    return DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(dt);
  }

  Color _statusColor(String status) {
    switch (status.toUpperCase()) {
      case 'SELESAI':
      case 'DISETUJUI':
        return const Color(0xFF16A34A);
      case 'DIPROSES':
        return const Color(0xFF0284C7);
      case 'DITOLAK':
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFFD97706);
    }
  }

  Widget _buildStatusBadge(String status) {
    final color = _statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        status.toUpperCase(),
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }

  // ===================================================================
  // TAB 1: LAPOR WARGA (Create, Detail, Admin Status Update, Delete)
  // ===================================================================

  Future<void> _showCreateReportSheet() async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final locCtrl = TextEditingController();
    String category = 'FASILITAS';
    String? photoBase64;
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
            Future<void> pickPhoto(ImageSource source) async {
              try {
                final picker = ImagePicker();
                final picked = await picker.pickImage(
                  source: source,
                  maxWidth: 1024,
                  maxHeight: 1024,
                );
                if (picked == null) return;
                EasyLoading.show(status: 'Memproses foto...');
                final bytes = await picked.readAsBytes();
                final compressed = await ImageCompressor.compressImage(
                  bytes,
                  width: 600,
                  quality: 55,
                );
                EasyLoading.dismiss();
                if (compressed != null) {
                  setSheetState(() => photoBase64 = compressed);
                }
              } catch (e) {
                EasyLoading.dismiss();
                if (mounted) {
                  CustomToast.show(context, 'Gagal mengambil foto: $e', isError: true);
                }
              }
            }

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
                    const Text(
                      'Buat Laporan / Aspirasi Warga',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _reportCategories.map((c) {
                        final id = c['id'] as String;
                        final selected = category == id;
                        return ChoiceChip(
                          label: Text(c['label'] as String),
                          selected: selected,
                          selectedColor: AppTheme.primaryColor.withValues(alpha: 0.16),
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                            color: selected ? AppTheme.primaryColor : const Color(0xFF475569),
                          ),
                          onSelected: (_) => setSheetState(() => category = id),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      decoration: InputDecoration(
                        labelText: 'Judul Laporan *',
                        hintText: 'Contoh: Lampu jalan gang 2 mati',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: descCtrl,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: 'Uraian Keluhan / Usulan *',
                        hintText: 'Jelaskan kondisi atau usulan secara singkat...',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: locCtrl,
                      decoration: InputDecoration(
                        labelText: 'Lokasi Kejadian (Opsional)',
                        hintText: 'Contoh: Depan rumah Pak Slamet / Blok C',
                        prefixIcon: const Icon(Icons.place_outlined, size: 20),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => pickPhoto(ImageSource.camera),
                            icon: const Icon(Icons.camera_alt_outlined, size: 18),
                            label: const Text('Kamera'),
                            style: OutlinedButton.styleFrom(
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => pickPhoto(ImageSource.gallery),
                            icon: const Icon(Icons.photo_library_outlined, size: 18),
                            label: const Text('Galeri'),
                            style: OutlinedButton.styleFrom(
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (photoBase64 != null) ...[
                      const SizedBox(height: 10),
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.memory(
                              base64Decode(photoBase64!.split(',').last),
                              height: 130,
                              width: double.infinity,
                              fit: BoxFit.cover,
                            ),
                          ),
                          Positioned(
                            top: 6,
                            right: 6,
                            child: CircleAvatar(
                              radius: 15,
                              backgroundColor: Colors.black54,
                              child: IconButton(
                                padding: EdgeInsets.zero,
                                icon: const Icon(Icons.close, size: 16, color: Colors.white),
                                onPressed: () => setSheetState(() => photoBase64 = null),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: isSaving
                          ? null
                          : () async {
                              final title = titleCtrl.text.trim();
                              final desc = descCtrl.text.trim();
                              if (title.isEmpty || desc.isEmpty) {
                                CustomToast.show(
                                  context,
                                  'Judul dan uraian laporan wajib diisi.',
                                  isError: true,
                                );
                                return;
                              }
                              setSheetState(() => isSaving = true);
                              final ok = await ApiService.createCitizenReport(
                                widget.villageId,
                                {
                                  'category': category,
                                  'title': title,
                                  'description': desc,
                                  'location': locCtrl.text.trim(),
                                  'photoBase64': photoBase64,
                                },
                              );
                              if (!sheetCtx.mounted) return;
                              if (ok) {
                                Navigator.of(sheetCtx).pop();
                                if (mounted) {
                                  CustomToast.show(
                                    context,
                                    'Laporan berhasil dikirim ke Pengurus RT!',
                                    type: ToastType.success,
                                  );
                                }
                                _loadReports();
                              } else {
                                setSheetState(() => isSaving = false);
                                if (mounted) {
                                  CustomToast.show(
                                    context,
                                    'Gagal mengirim laporan.',
                                    isError: true,
                                  );
                                }
                              }
                            },
                      icon: isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.send_rounded),
                      label: Text(
                        isSaving ? 'Mengirim...' : 'Kirim Laporan',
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
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showHandleReportSheet(Map<String, dynamic> report) async {
    String nextStatus = (report['status'] ?? 'DIPROSES').toString().toUpperCase();
    if (nextStatus == 'MENUNGGU') nextStatus = 'DIPROSES';
    final respCtrl = TextEditingController(
      text: report['adminResponse']?.toString() ?? '',
    );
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
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Tindak Lanjuti Laporan Warga',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    report['title']?.toString() ?? '',
                    style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    children: ['MENUNGGU', 'DIPROSES', 'SELESAI', 'DITOLAK'].map((s) {
                      final selected = nextStatus == s;
                      final col = _statusColor(s);
                      return ChoiceChip(
                        label: Text(s),
                        selected: selected,
                        selectedColor: col.withValues(alpha: 0.16),
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: selected ? col : const Color(0xFF475569),
                        ),
                        onSelected: (_) => setSheetState(() => nextStatus = s),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: respCtrl,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: 'Tanggapan / Catatan Pengurus RT',
                      hintText: 'Contoh: Sudah dijadwalkan perbaikan besok sore.',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton(
                    onPressed: isSaving
                        ? null
                        : () async {
                            setSheetState(() => isSaving = true);
                            final handler = await ApiService.getCurrentCitizenName(
                              widget.villageId,
                            );
                            final ok = await ApiService.updateCitizenReportStatus(
                              report['id'].toString(),
                              {
                                'status': nextStatus,
                                'adminResponse': respCtrl.text.trim(),
                                'handledByName': handler.isNotEmpty ? handler : 'Pengurus RT',
                              },
                            );
                            if (!sheetCtx.mounted) return;
                            if (ok) {
                              Navigator.of(sheetCtx).pop();
                              if (mounted) {
                                CustomToast.show(
                                  context,
                                  'Status laporan diperbarui menjadi $nextStatus.',
                                  type: ToastType.success,
                                );
                              }
                              _loadReports();
                            } else {
                              setSheetState(() => isSaving = false);
                              if (mounted) {
                                CustomToast.show(
                                  context,
                                  'Gagal memperbarui status laporan.',
                                  isError: true,
                                );
                              }
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: Text(
                      isSaving ? 'Menyimpan...' : 'Simpan Tanggapan',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ===================================================================
  // TAB 2: SURAT PENGANTAR RT (Create, Approve/Reject, Print PDF)
  // ===================================================================

  Future<void> _showCreateLetterSheet() async {
    String selectedType = _letterTypes.first;
    final purposeCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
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
                    const Text(
                      'Ajukan Surat Pengantar RT',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Biodata Anda (Nama, NIK, No KK, Alamat) akan otomatis diambil dari profil warga.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: selectedType,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Jenis Surat *',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      items: _letterTypes
                          .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setSheetState(() => selectedType = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: purposeCtrl,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: 'Keperluan Surat *',
                        hintText: 'Contoh: Untuk mengurus perpanjangan e-KTP di Kelurahan',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: notesCtrl,
                      decoration: InputDecoration(
                        labelText: 'Catatan Tambahan untuk Ketua RT (Opsional)',
                        hintText: 'Contoh: Dibutuhkan hari Jumat pagi',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: isSaving
                          ? null
                          : () async {
                              final purpose = purposeCtrl.text.trim();
                              if (purpose.isEmpty) {
                                CustomToast.show(
                                  context,
                                  'Keperluan surat wajib diisi.',
                                  isError: true,
                                );
                                return;
                              }
                              setSheetState(() => isSaving = true);
                              final ok = await ApiService.createLetterRequest(
                                widget.villageId,
                                {
                                  'letterType': selectedType,
                                  'purpose': purpose,
                                  'notes': notesCtrl.text.trim(),
                                },
                              );
                              if (!sheetCtx.mounted) return;
                              if (ok) {
                                Navigator.of(sheetCtx).pop();
                                if (mounted) {
                                  CustomToast.show(
                                    context,
                                    'Pengajuan surat berhasil dikirim ke Pengurus RT!',
                                    type: ToastType.success,
                                  );
                                }
                                _loadLetters();
                              } else {
                                setSheetState(() => isSaving = false);
                                if (mounted) {
                                  CustomToast.show(
                                    context,
                                    'Gagal mengajukan surat.',
                                    isError: true,
                                  );
                                }
                              }
                            },
                      icon: isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.description_outlined),
                      label: Text(
                        isSaving ? 'Mengirim Pengajuan...' : 'Ajukan Surat Sekarang',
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
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showProcessLetterSheet(Map<String, dynamic> letter) async {
    final numberCtrl = TextEditingController(
      text: letter['letterNumber']?.toString() ?? '',
    );
    final notesCtrl = TextEditingController(
      text: letter['adminNotes']?.toString() ?? '',
    );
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
            Future<void> submitDecision(String decision) async {
              setSheetState(() => isSaving = true);
              final approver = await ApiService.getCurrentCitizenName(widget.villageId);
              final ok = await ApiService.updateLetterRequestStatus(
                letter['id'].toString(),
                {
                  'status': decision,
                  'letterNumber': numberCtrl.text.trim(),
                  'adminNotes': notesCtrl.text.trim(),
                  'approvedByName': approver.isNotEmpty ? approver : 'Ketua RT',
                },
              );
              if (!sheetCtx.mounted) return;
              if (ok) {
                Navigator.of(sheetCtx).pop();
                if (mounted) {
                  CustomToast.show(
                    context,
                    decision == 'DISETUJUI'
                        ? 'Surat Pengantar disetujui & siap dicetak PDF!'
                        : 'Pengajuan surat ditolak.',
                    type: decision == 'DISETUJUI' ? ToastType.success : ToastType.warning,
                  );
                }
                _loadLetters();
              } else {
                setSheetState(() => isSaving = false);
                if (mounted) {
                  CustomToast.show(context, 'Gagal memproses surat.', isError: true);
                }
              }
            }

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Proses Pengajuan Surat RT',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${letter['requesterName']} — ${letter['letterType']}',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Keperluan: ${letter['purpose'] ?? '-'}',
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: numberCtrl,
                    decoration: InputDecoration(
                      labelText: 'Nomor Surat (Kosongkan agar otomatis)',
                      hintText: 'Contoh: 001/SP-RT/XII/2026',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'Catatan Pengurus / Alasan Penolakan (Opsional)',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: isSaving ? null : () => submitDecision('DITOLAK'),
                          icon: const Icon(Icons.close_rounded, color: Colors.red),
                          label: const Text('Tolak', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Colors.red),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: isSaving ? null : () => submitDecision('DISETUJUI'),
                          icon: const Icon(Icons.check_rounded),
                          label: Text(
                            isSaving ? 'Memproses...' : 'Setujui',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF16A34A),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _printLetterPdf(Map<String, dynamic> letter) async {
    try {
      EasyLoading.show(status: 'Menyiapkan PDF Surat...');
      await shareOfficialLetterPdf(
        letter: letter,
        villageName: _villageName,
        villageAddress: _villageAddress,
      );
      EasyLoading.dismiss();
    } catch (e) {
      EasyLoading.dismiss();
      if (mounted) {
        CustomToast.show(context, 'Gagal membuat PDF surat: $e', isError: true);
      }
    }
  }

  Widget _buildReportsTab() {
    final filtered = _reportStatusFilter == 'SEMUA'
        ? _reports
        : _reports
              .where((r) => (r['status'] ?? 'MENUNGGU').toString().toUpperCase() == _reportStatusFilter)
              .toList();

    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: ['SEMUA', 'MENUNGGU', 'DIPROSES', 'SELESAI'].map((s) {
                final selected = _reportStatusFilter == s;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(s == 'SEMUA' ? 'Semua' : s),
                    selected: selected,
                    selectedColor: AppTheme.primaryColor.withValues(alpha: 0.16),
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                      color: selected ? AppTheme.primaryColor : const Color(0xFF475569),
                    ),
                    onSelected: (_) => setState(() => _reportStatusFilter = s),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        Expanded(
          child: _loadingReports
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _loadReports,
                  child: filtered.isEmpty
                      ? ListView(
                          children: [
                            SizedBox(
                              height: MediaQuery.of(context).size.height * 0.5,
                              child: Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.report_gmailerrorred_rounded, size: 60, color: Colors.grey.shade300),
                                      const SizedBox(height: 10),
                                      const Text(
                                        'Belum ada laporan warga',
                                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                      ),
                                      const SizedBox(height: 4),
                                      const Text(
                                        'Laporkan kerusakan fasilitas, lampu jalan mati, atau usulan kegiatan lewat tombol di bawah.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 88),
                          itemCount: filtered.length,
                          itemBuilder: (ctx, idx) {
                            final r = filtered[idx];
                            final status = (r['status'] ?? 'MENUNGGU').toString().toUpperCase();
                            final photo = r['photoBase64']?.toString();
                            final loc = (r['location'] ?? '').toString().trim();
                            final adminResp = (r['adminResponse'] ?? '').toString().trim();
                            final canDelete = _isAdmin || r['reporterUid']?.toString() == _currentUid;

                            return Card(
                              margin: const EdgeInsets.only(bottom: 12),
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
                                        _buildStatusBadge(status),
                                        const SizedBox(width: 8),
                                        Text(
                                          (r['category'] ?? 'UMUM').toString(),
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFF64748B),
                                          ),
                                        ),
                                        const Spacer(),
                                        if (canDelete)
                                          IconButton(
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(),
                                            icon: const Icon(Icons.delete_outline, size: 19, color: Colors.redAccent),
                                            onPressed: () async {
                                              final ok = await ApiService.deleteCitizenReport(r['id'].toString());
                                              if (!mounted) return;
                                              if (ok) {
                                                CustomToast.show(context, 'Laporan dihapus.');
                                                _loadReports();
                                              }
                                            },
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      r['title']?.toString() ?? '-',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      r['description']?.toString() ?? '',
                                      style: const TextStyle(fontSize: 13, color: Color(0xFF475569), height: 1.4),
                                    ),
                                    if (loc.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          const Icon(Icons.place_outlined, size: 14, color: Color(0xFF059669)),
                                          const SizedBox(width: 4),
                                          Expanded(
                                            child: Text(
                                              loc,
                                              style: const TextStyle(fontSize: 12, color: Color(0xFF047857)),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                    if (photo != null && photo.isNotEmpty) ...[
                                      const SizedBox(height: 10),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: Image.memory(
                                          base64Decode(photo.split(',').last),
                                          height: 150,
                                          width: double.infinity,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                                        ),
                                      ),
                                    ],
                                    if (adminResp.isNotEmpty) ...[
                                      const SizedBox(height: 10),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF0FDF4),
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: const Color(0xFFBBF7D0)),
                                        ),
                                        child: Text(
                                          'Tanggapan ${r['handledByName'] ?? 'Pengurus RT'}: $adminResp',
                                          style: const TextStyle(fontSize: 12, color: Color(0xFF166534)),
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${r['reporterName'] ?? 'Warga'} • ${_formatDate(r['createdAt'])}',
                                            style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                                          ),
                                        ),
                                        if (_isAdmin)
                                          TextButton.icon(
                                            onPressed: () => _showHandleReportSheet(r),
                                            icon: const Icon(Icons.edit_note_rounded, size: 18),
                                            label: const Text(
                                              'Tindak Lanjuti',
                                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
        ),
      ],
    );
  }

  Widget _buildLettersTab() {
    return _loadingLetters
        ? const Center(child: CircularProgressIndicator())
        : RefreshIndicator(
            onRefresh: _loadLetters,
            child: _letters.isEmpty
                ? ListView(
                    children: [
                      SizedBox(
                        height: MediaQuery.of(context).size.height * 0.55,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.description_outlined, size: 60, color: Colors.grey.shade300),
                                const SizedBox(height: 10),
                                const Text(
                                  'Belum ada pengajuan surat',
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Ajukan Surat Pengantar RT (KTP, KK, Domisili, SKTM, dll.) secara online dan cetak PDF langsung setelah disetujui.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 88),
                    itemCount: _letters.length,
                    itemBuilder: (ctx, idx) {
                      final l = _letters[idx];
                      final status = (l['status'] ?? 'MENUNGGU').toString().toUpperCase();
                      final isApproved = status == 'DISETUJUI';
                      final letterNo = (l['letterNumber'] ?? '').toString().trim();
                      final adminNotes = (l['adminNotes'] ?? '').toString().trim();
                      final canDelete = _isAdmin || (l['requesterUid']?.toString() == _currentUid && status == 'MENUNGGU');

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        elevation: 1,
                        color: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(
                            color: isApproved
                                ? const Color(0xFF86EFAC)
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  _buildStatusBadge(status),
                                  if (letterNo.isNotEmpty) ...[
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'No: $letterNo',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF1E293B),
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ] else
                                    const Spacer(),
                                  if (canDelete)
                                    IconButton(
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      icon: const Icon(Icons.delete_outline, size: 19, color: Colors.redAccent),
                                      onPressed: () async {
                                        final ok = await ApiService.deleteLetterRequest(l['id'].toString());
                                        if (!mounted) return;
                                        if (ok) {
                                          CustomToast.show(context, 'Pengajuan surat dihapus.');
                                          _loadLetters();
                                        }
                                      },
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                l['letterType']?.toString() ?? 'Surat Pengantar',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Pemohon: ${l['requesterName'] ?? '-'}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF334155),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Keperluan: ${l['purpose'] ?? '-'}',
                                style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
                              ),
                              if (adminNotes.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(9),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: Text(
                                    'Catatan RT: $adminNotes',
                                    style: const TextStyle(fontSize: 12, color: Color(0xFF334155)),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 10),
                              Text(
                                'Diajukan ${_formatDate(l['createdAt'])}',
                                style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  if (isApproved)
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        onPressed: () => _printLetterPdf(l),
                                        icon: const Icon(Icons.picture_as_pdf_rounded, size: 17),
                                        label: const Text(
                                          'Unduh / Cetak PDF',
                                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                                        ),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(0xFF16A34A),
                                          foregroundColor: Colors.white,
                                          elevation: 0,
                                          padding: const EdgeInsets.symmetric(vertical: 10),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                        ),
                                      ),
                                    ),
                                  if (isApproved && _isAdmin) const SizedBox(width: 8),
                                  if (_isAdmin)
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: () => _showProcessLetterSheet(l),
                                        icon: const Icon(Icons.verified_outlined, size: 17),
                                        label: Text(
                                          isApproved ? 'Ubah Status' : 'Proses / Setujui',
                                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: AppTheme.primaryColor,
                                          side: BorderSide(color: AppTheme.primaryColor),
                                          padding: const EdgeInsets.symmetric(vertical: 10),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          );
  }

  @override
  Widget build(BuildContext context) {
    final isReportsTab = _tabController.index == 0;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: CustomGradientAppBar(
        title: const Text('Layanan Warga'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
          tabs: const [
            Tab(icon: Icon(Icons.report_problem_outlined, size: 19), text: 'Lapor Warga'),
            Tab(icon: Icon(Icons.description_outlined, size: 19), text: 'Surat Pengantar'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: isReportsTab ? _showCreateReportSheet : _showCreateLetterSheet,
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        icon: Icon(isReportsTab ? Icons.add_a_photo_outlined : Icons.post_add_rounded),
        label: Text(
          isReportsTab ? 'Buat Laporan' : 'Ajukan Surat',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildReportsTab(),
          _buildLettersTab(),
        ],
      ),
    );
  }
}
