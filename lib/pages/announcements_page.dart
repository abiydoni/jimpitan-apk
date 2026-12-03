import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:jimpitan/utils/api_service.dart';
import 'package:jimpitan/utils/app_theme.dart';
import 'package:jimpitan/utils/custom_toast.dart';
import 'package:jimpitan/widgets/custom_gradient_app_bar.dart';

class AnnouncementsPage extends StatefulWidget {
  final String villageId;
  final Map<String, bool> permissions;
  final List<String> currentUserRoles;

  const AnnouncementsPage({
    super.key,
    required this.villageId,
    required this.permissions,
    this.currentUserRoles = const [],
  });

  @override
  State<AnnouncementsPage> createState() => _AnnouncementsPageState();
}

class _AnnouncementsPageState extends State<AnnouncementsPage> {
  List<Map<String, dynamic>> _items = [];
  bool _isLoading = true;
  String _selectedCategory = 'SEMUA';

  static const List<Map<String, dynamic>> _categories = [
    {'id': 'SEMUA', 'label': 'Semua', 'icon': Icons.all_inclusive_rounded, 'color': Color(0xFF4F46E5)},
    {'id': 'PENTING', 'label': 'Penting', 'icon': Icons.priority_high_rounded, 'color': Color(0xFFDC2626)},
    {'id': 'AGENDA', 'label': 'Agenda', 'icon': Icons.event_rounded, 'color': Color(0xFF0284C7)},
    {'id': 'KERJA_BAKTI', 'label': 'Kerja Bakti', 'icon': Icons.cleaning_services_rounded, 'color': Color(0xFF059669)},
    {'id': 'UMUM', 'label': 'Umum', 'icon': Icons.campaign_rounded, 'color': Color(0xFF6366F1)},
    {'id': 'DUKA', 'label': 'Berita Duka', 'icon': Icons.volunteer_activism_rounded, 'color': Color(0xFF475569)},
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
    _loadAnnouncements();
  }

  Future<void> _loadAnnouncements() async {
    if (mounted) setState(() => _isLoading = true);
    final raw = await ApiService.getAnnouncements(widget.villageId);
    if (!mounted) return;
    setState(() {
      _items = raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      _isLoading = false;
    });
  }

  Map<String, dynamic> _categoryMeta(String cat) {
    final upper = cat.toUpperCase();
    return _categories.firstWhere(
      (c) => c['id'] == upper,
      orElse: () => _categories[4],
    );
  }

  String _formatDate(dynamic raw) {
    if (raw == null) return '-';
    final dt = DateTime.tryParse(raw.toString())?.toLocal();
    if (dt == null) return raw.toString();
    return DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(dt);
  }

  Future<void> _showFormSheet({Map<String, dynamic>? existing}) async {
    final isEdit = existing != null;
    final titleCtrl = TextEditingController(
      text: existing?['title']?.toString() ?? '',
    );
    final contentCtrl = TextEditingController(
      text: existing?['content']?.toString() ?? '',
    );
    final eventDateCtrl = TextEditingController(
      text: existing?['eventDate']?.toString() ?? '',
    );
    final locationCtrl = TextEditingController(
      text: existing?['eventLocation']?.toString() ?? '',
    );
    String category = (existing?['category'] ?? 'UMUM').toString().toUpperCase();
    bool isPinned = existing?['isPinned'] == true;
    bool notifyCitizens = !isEdit;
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
                      isEdit ? 'Edit Pengumuman RT' : 'Buat Pengumuman / Agenda RT',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _categories.where((c) => c['id'] != 'SEMUA').map((c) {
                        final id = c['id'] as String;
                        final selected = category == id;
                        final color = c['color'] as Color;
                        return ChoiceChip(
                          label: Text(c['label'] as String),
                          selected: selected,
                          selectedColor: color.withValues(alpha: 0.18),
                          labelStyle: TextStyle(
                            color: selected ? color : const Color(0xFF475569),
                            fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                            fontSize: 12,
                          ),
                          onSelected: (_) => setSheetState(() => category = id),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: titleCtrl,
                      decoration: InputDecoration(
                        labelText: 'Judul Pengumuman *',
                        hintText: 'Contoh: Kerja Bakti Minggu Pagi',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: contentCtrl,
                      maxLines: 4,
                      decoration: InputDecoration(
                        labelText: 'Isi Pengumuman *',
                        hintText: 'Tulis informasi lengkap untuk warga...',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: eventDateCtrl,
                      decoration: InputDecoration(
                        labelText: 'Waktu / Tanggal Kegiatan (Opsional)',
                        hintText: 'Contoh: Minggu, 14 Des 2026 • 07.00 WIB',
                        prefixIcon: const Icon(Icons.event_outlined, size: 20),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: locationCtrl,
                      decoration: InputDecoration(
                        labelText: 'Lokasi (Opsional)',
                        hintText: 'Contoh: Balai RT / Masjid / Pos Ronda',
                        prefixIcon: const Icon(Icons.place_outlined, size: 20),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Sematkan (Pin) di paling atas',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                      ),
                      value: isPinned,
                      activeThumbColor: AppTheme.primaryColor,
                      onChanged: (v) => setSheetState(() => isPinned = v),
                    ),
                    if (!isEdit)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Kirim notifikasi & salin ke Grup Chat RT',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                        ),
                        subtitle: const Text(
                          'Warga akan langsung menerima push notifikasi di HP.',
                          style: TextStyle(fontSize: 11.5),
                        ),
                        value: notifyCitizens,
                        activeThumbColor: AppTheme.primaryColor,
                        onChanged: (v) => setSheetState(() => notifyCitizens = v),
                      ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: isSaving
                          ? null
                          : () async {
                              final title = titleCtrl.text.trim();
                              final content = contentCtrl.text.trim();
                              if (title.isEmpty || content.isEmpty) {
                                CustomToast.show(
                                  context,
                                  'Judul dan isi pengumuman wajib diisi.',
                                  isError: true,
                                );
                                return;
                              }
                              setSheetState(() => isSaving = true);
                              bool ok;
                              if (isEdit) {
                                ok = await ApiService.updateAnnouncement(
                                  existing['id'].toString(),
                                  {
                                    'title': title,
                                    'content': content,
                                    'category': category,
                                    'eventDate': eventDateCtrl.text.trim(),
                                    'eventLocation': locationCtrl.text.trim(),
                                    'isPinned': isPinned,
                                  },
                                );
                              } else {
                                final author = await ApiService.getCurrentCitizenName(
                                  widget.villageId,
                                );
                                ok = await ApiService.createAnnouncement(
                                  widget.villageId,
                                  {
                                    'title': title,
                                    'content': content,
                                    'category': category,
                                    'eventDate': eventDateCtrl.text.trim(),
                                    'eventLocation': locationCtrl.text.trim(),
                                    'isPinned': isPinned,
                                    'createdByName': author.isNotEmpty
                                        ? author
                                        : 'Pengurus RT',
                                    'notifyCitizens': notifyCitizens,
                                  },
                                );
                              }
                              if (!sheetCtx.mounted) return;
                              if (ok) {
                                Navigator.of(sheetCtx).pop();
                                if (mounted) {
                                  CustomToast.show(
                                    context,
                                    isEdit
                                        ? 'Pengumuman berhasil diperbarui.'
                                        : 'Pengumuman berhasil diterbitkan!',
                                    type: ToastType.success,
                                  );
                                }
                                _loadAnnouncements();
                              } else {
                                setSheetState(() => isSaving = false);
                                if (mounted) {
                                  CustomToast.show(
                                    context,
                                    'Gagal menyimpan pengumuman.',
                                    isError: true,
                                  );
                                }
                              }
                            },
                      icon: isSaving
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
                        isSaving
                            ? 'Menyimpan...'
                            : (isEdit ? 'Simpan Perubahan' : 'Terbitkan Pengumuman'),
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

  Future<void> _confirmDelete(Map<String, dynamic> item) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Pengumuman?'),
        content: Text('Pengumuman "${item['title']}" akan dihapus permanen.'),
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
    final ok = await ApiService.deleteAnnouncement(item['id'].toString());
    if (!mounted) return;
    if (ok) {
      CustomToast.show(context, 'Pengumuman dihapus.');
      _loadAnnouncements();
    } else {
      CustomToast.show(context, 'Gagal menghapus pengumuman.', isError: true);
    }
  }

  void _showDetailModal(Map<String, dynamic> item) {
    final meta = _categoryMeta(item['category']?.toString() ?? 'UMUM');
    final color = meta['color'] as Color;
    final eventDate = (item['eventDate'] ?? '').toString().trim();
    final eventLocation = (item['eventLocation'] ?? '').toString().trim();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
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
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        meta['label'] as String,
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    if (item['isPinned'] == true) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade100,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.push_pin_rounded,
                              size: 13,
                              color: Colors.amber.shade900,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Disematkan',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.amber.shade900,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  item['title']?.toString() ?? '-',
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Oleh ${item['createdByName'] ?? 'Pengurus RT'} • ${_formatDate(item['createdAt'])}',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
                if (eventDate.isNotEmpty || eventLocation.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (eventDate.isNotEmpty)
                          Row(
                            children: [
                              const Icon(Icons.event_rounded, size: 16, color: Color(0xFF0284C7)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  eventDate,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF1E293B),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        if (eventDate.isNotEmpty && eventLocation.isNotEmpty)
                          const SizedBox(height: 6),
                        if (eventLocation.isNotEmpty)
                          Row(
                            children: [
                              const Icon(Icons.place_rounded, size: 16, color: Color(0xFF059669)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  eventLocation,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: Color(0xFF334155),
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  item['content']?.toString() ?? '',
                  style: const TextStyle(
                    fontSize: 14.5,
                    color: Color(0xFF1E293B),
                    height: 1.55,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _selectedCategory == 'SEMUA'
        ? _items
        : _items
              .where(
                (i) =>
                    (i['category'] ?? 'UMUM').toString().toUpperCase() ==
                    _selectedCategory,
              )
              .toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: const CustomGradientAppBar(title: Text('Pengumuman & Agenda RT')),
      floatingActionButton: _canCreate
          ? FloatingActionButton.extended(
              onPressed: () => _showFormSheet(),
              backgroundColor: AppTheme.primaryColor,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'Pengumuman',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            )
          : null,
      body: Column(
        children: [
          // Filter kategori horizontal
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: _categories.map((c) {
                  final id = c['id'] as String;
                  final selected = _selectedCategory == id;
                  final color = c['color'] as Color;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(c['label'] as String),
                      selected: selected,
                      selectedColor: color.withValues(alpha: 0.16),
                      checkmarkColor: color,
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                        color: selected ? color : const Color(0xFF475569),
                      ),
                      onSelected: (_) => setState(() => _selectedCategory = id),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _loadAnnouncements,
                    child: filtered.isEmpty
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
                                        Icon(
                                          Icons.campaign_outlined,
                                          size: 64,
                                          color: Colors.grey.shade300,
                                        ),
                                        const SizedBox(height: 12),
                                        const Text(
                                          'Belum ada pengumuman',
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF475569),
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          _canCreate
                                              ? 'Tap tombol "+ Pengumuman" di bawah untuk mengumumkan informasi atau agenda RT.'
                                              : 'Pengumuman resmi dan agenda kegiatan RT akan muncul di sini.',
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            color: Color(0xFF64748B),
                                          ),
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
                              final item = filtered[idx];
                              final meta = _categoryMeta(
                                item['category']?.toString() ?? 'UMUM',
                              );
                              final color = meta['color'] as Color;
                              final isPinned = item['isPinned'] == true;
                              final eventDate = (item['eventDate'] ?? '').toString().trim();
                              final eventLocation = (item['eventLocation'] ?? '').toString().trim();

                              return Card(
                                margin: const EdgeInsets.only(bottom: 12),
                                elevation: isPinned ? 3 : 1,
                                shadowColor: Colors.black12,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  side: BorderSide(
                                    color: isPinned
                                        ? color.withValues(alpha: 0.45)
                                        : const Color(0xFFE2E8F0),
                                    width: isPinned ? 1.5 : 1,
                                  ),
                                ),
                                color: Colors.white,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () => _showDetailModal(item),
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: color.withValues(alpha: 0.12),
                                                borderRadius: BorderRadius.circular(8),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    meta['icon'] as IconData,
                                                    size: 13,
                                                    color: color,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    meta['label'] as String,
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.bold,
                                                      color: color,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            if (isPinned) ...[
                                              const SizedBox(width: 6),
                                              Icon(
                                                Icons.push_pin_rounded,
                                                size: 15,
                                                color: Colors.amber.shade800,
                                              ),
                                            ],
                                            const Spacer(),
                                            if (_canEdit || _canDelete)
                                              PopupMenuButton<String>(
                                                padding: EdgeInsets.zero,
                                                icon: const Icon(
                                                  Icons.more_vert,
                                                  size: 20,
                                                  color: Color(0xFF64748B),
                                                ),
                                                onSelected: (val) async {
                                                  if (val == 'pin') {
                                                    await ApiService.updateAnnouncement(
                                                      item['id'].toString(),
                                                      {'isPinned': !isPinned},
                                                    );
                                                    _loadAnnouncements();
                                                  } else if (val == 'edit') {
                                                    _showFormSheet(existing: item);
                                                  } else if (val == 'delete') {
                                                    _confirmDelete(item);
                                                  }
                                                },
                                                itemBuilder: (_) => [
                                                  if (_canEdit)
                                                    PopupMenuItem(
                                                      value: 'pin',
                                                      child: Text(
                                                        isPinned ? 'Lepas Sematan' : 'Sematkan di Atas',
                                                      ),
                                                    ),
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
                                        const SizedBox(height: 8),
                                        Text(
                                          item['title']?.toString() ?? '-',
                                          style: const TextStyle(
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF0F172A),
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          item['content']?.toString() ?? '',
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            color: Color(0xFF475569),
                                            height: 1.4,
                                          ),
                                        ),
                                        if (eventDate.isNotEmpty || eventLocation.isNotEmpty) ...[
                                          const SizedBox(height: 10),
                                          Wrap(
                                            spacing: 10,
                                            runSpacing: 6,
                                            children: [
                                              if (eventDate.isNotEmpty)
                                                Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    const Icon(
                                                      Icons.event_rounded,
                                                      size: 14,
                                                      color: Color(0xFF0284C7),
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Text(
                                                      eventDate,
                                                      style: const TextStyle(
                                                        fontSize: 11.5,
                                                        fontWeight: FontWeight.w600,
                                                        color: Color(0xFF0369A1),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              if (eventLocation.isNotEmpty)
                                                Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    const Icon(
                                                      Icons.place_rounded,
                                                      size: 14,
                                                      color: Color(0xFF059669),
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Text(
                                                      eventLocation,
                                                      style: const TextStyle(
                                                        fontSize: 11.5,
                                                        color: Color(0xFF047857),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                            ],
                                          ),
                                        ],
                                        const SizedBox(height: 10),
                                        Text(
                                          '${item['createdByName'] ?? 'Pengurus RT'} • ${_formatDate(item['createdAt'])}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Color(0xFF94A3B8),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}
