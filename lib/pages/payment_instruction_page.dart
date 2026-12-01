import 'package:flutter/material.dart';
import '../widgets/custom_gradient_app_bar.dart';
import 'package:jimpitan/utils/api_service.dart';
import 'package:jimpitan/utils/app_theme.dart';
import 'package:jimpitan/utils/custom_toast.dart';
import 'package:image_picker/image_picker.dart';
import 'package:jimpitan/utils/image_compressor.dart';
import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:jimpitan/utils/date_helper.dart';
import 'package:jimpitan/pages/payment_success_receipt_page.dart';

class PaymentInstructionPage extends StatefulWidget {
  final String invoiceId;
  final num totalAmount;
  final Map<String, dynamic>? invoiceData;

  const PaymentInstructionPage({
    super.key,
    required this.invoiceId,
    required this.totalAmount,
    this.invoiceData,
  });

  @override
  State<PaymentInstructionPage> createState() => _PaymentInstructionPageState();
}

class _PaymentInstructionPageState extends State<PaymentInstructionPage> {
  bool _isLoading = true;
  String? _bankAccountInfo;
  String? _base64Proof;
  bool _isUploading = false;
  bool _isChangingPlan = false;
  bool _isCanceling = false;

  String? _overrideInvoiceId;
  num? _overrideTotalAmount;
  Map<String, dynamic>? _overrideInvoiceData;

  String get _currentInvoiceId => _overrideInvoiceId ?? widget.invoiceId;
  num get _currentTotalAmount => _overrideTotalAmount ?? widget.totalAmount;
  Map<String, dynamic>? get _currentInvoiceData =>
      _overrideInvoiceData ?? widget.invoiceData;

  @override
  void initState() {
    super.initState();
    _fetchBankAccount();
  }

  Future<void> _fetchBankAccount() async {
    final info = await ApiService.getSaasBankAccount();
    if (mounted) {
      setState(() {
        _bankAccountInfo =
            info ?? 'Silakan hubungi Admin Pusat untuk informasi rekening pembayaran.';
        _isLoading = false;
      });
    }
  }

  String _formatDurationLabel(dynamic monthsVal, dynamic unitVal) {
    final m = _parseNum(monthsVal ?? 1).toInt();
    final u = (unitVal ?? 'MONTHLY').toString().toUpperCase();
    if (u.contains('WEEK') || u.contains('MINGGU')) {
      return '$m Minggu';
    }
    if (u.contains('YEAR') || u.contains('TAHUN')) {
      final years = m >= 12 ? (m ~/ 12) : m;
      return '$years Tahun';
    }
    return '$m Bulan';
  }

  Future<void> _openChangePlanSheet() async {
    final villageId = _currentInvoiceData?['villageId']?.toString() ?? '';
    if (villageId.isEmpty) {
      CustomToast.show(context, 'Data desa tidak ditemukan pada tagihan.', isError: true);
      return;
    }

    setState(() => _isChangingPlan = true);
    List<dynamic> plans = [];
    try {
      final rawPlans = await ApiService.getPlans();
      plans = rawPlans.where((p) {
        final isActive = p['isActive'] != false;
        final name = (p['name'] ?? '').toString().toLowerCase();
        final basePrice = _parseNum(p['basePrice']);
        final pricePerKk = _parseNum(p['pricePerKk']);
        final isTrialOrFree =
            name.contains('trial') || name.contains('free') || (basePrice == 0 && pricePerKk == 0);
        return isActive && !isTrialOrFree;
      }).toList();

      plans.sort((a, b) {
        int getMonths(dynamic p) {
          final m = int.tryParse(p['durationMonths']?.toString() ?? '1') ?? 1;
          final u = (p['durationUnit'] ?? '').toString().toUpperCase();
          if (u.contains('YEAR') || u.contains('TAHUN')) return m < 12 ? m * 12 : m;
          if (u.contains('WEEK') || u.contains('MINGGU')) return (m * 0.25).round();
          return m;
        }
        return getMonths(a).compareTo(getMonths(b));
      });
    } catch (e) {
      if (mounted) {
        CustomToast.show(context, 'Gagal memuat daftar paket: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isChangingPlan = false);
    }

    if (!mounted) return;
    if (plans.isEmpty) {
      CustomToast.show(context, 'Tidak ada paket berbayar yang tersedia.', isError: true);
      return;
    }

    final currentPlanId = int.tryParse(_currentInvoiceData?['planId']?.toString() ?? '');
    final currentPlanName = (_currentInvoiceData?['planName'] ?? '').toString().trim().toLowerCase();

    final selectedPlan = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetCtx).size.height * 0.72,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 8),
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 12, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Ubah Paket Langganan',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Pilih paket yang tersedia untuk memperbarui nota',
                            style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                          ),
                        ],
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetCtx),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(16),
                    itemCount: plans.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, idx) {
                      final plan = Map<String, dynamic>.from(plans[idx] as Map);
                      final pId = int.tryParse(plan['id']?.toString() ?? '');
                      final pName = (plan['name'] ?? 'Paket').toString();
                      final basePrice = _parseNum(plan['basePrice']);
                      final pricePerKk = _parseNum(plan['pricePerKk']);
                      final durLabel = _formatDurationLabel(
                        plan['durationMonths'],
                        plan['durationUnit'],
                      );

                      final bool isCurrent = (currentPlanId != null && pId == currentPlanId) ||
                          (currentPlanId == null && pName.trim().toLowerCase() == currentPlanName);

                      return InkWell(
                        onTap: () => Navigator.pop(sheetCtx, plan),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isCurrent
                                ? AppTheme.primaryColor.withValues(alpha: 0.06)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isCurrent
                                  ? AppTheme.primaryColor
                                  : Colors.grey.shade200,
                              width: isCurrent ? 1.8 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: isCurrent
                                      ? AppTheme.primaryColor.withValues(alpha: 0.14)
                                      : Colors.blue.shade50,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  isCurrent
                                      ? Icons.check_circle_rounded
                                      : Icons.workspace_premium_rounded,
                                  color: isCurrent
                                      ? AppTheme.primaryColor
                                      : Colors.blue.shade700,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            pName,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14,
                                              color: Color(0xFF1E293B),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.blue.shade50,
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            durLabel,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.blue.shade800,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      pricePerKk > 0
                                          ? '${_formatCurrency(basePrice)} + ${_formatCurrency(pricePerKk)}/KK'
                                          : '${_formatCurrency(basePrice)} (Flat)',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: isCurrent
                                            ? AppTheme.primaryColor
                                            : Colors.grey.shade700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (isCurrent)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.primaryColor,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Text(
                                    'Dipilih',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                )
                              else
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: Colors.grey.shade400,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (selectedPlan == null || !mounted) return;
    final newPlanId = int.tryParse(selectedPlan['id']?.toString() ?? '');
    if (newPlanId == null) return;

    setState(() => _isChangingPlan = true);
    try {
      final updatedInvoice = await ApiService.orderPlan(
        villageId,
        newPlanId,
        invoiceId: _currentInvoiceId,
      );
      if (updatedInvoice != null && mounted) {
        setState(() {
          _overrideInvoiceId =
              updatedInvoice['id']?.toString() ?? _currentInvoiceId;
          _overrideTotalAmount = _parseNum(updatedInvoice['totalAmount']);
          _overrideInvoiceData = Map<String, dynamic>.from(updatedInvoice);
        });
        CustomToast.show(
          context,
          'Paket berhasil diubah ke ${updatedInvoice['planName'] ?? selectedPlan['name']}!',
        );
      } else if (mounted) {
        CustomToast.show(context, 'Gagal mengubah paket.', isError: true);
      }
    } catch (e) {
      if (mounted) {
        final errMsg = e.toString().replaceAll('Exception: ', '');
        CustomToast.show(context, 'Gagal mengubah paket: $errMsg', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isChangingPlan = false);
    }
  }

  Future<void> _confirmCancelInvoice() async {
    final villageId = _currentInvoiceData?['villageId']?.toString();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Batalkan Pesanan?',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'Tagihan ini akan dibatalkan dan status desa kembali seperti semula. Anda tetap bisa memilih paket lagi kapan saja.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Kembali', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              foregroundColor: Colors.white,
            ),
            child: const Text('Ya, Batalkan'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;
    setState(() => _isCanceling = true);
    final ok = await ApiService.cancelInvoice(
      _currentInvoiceId,
      villageId: villageId,
    );
    if (!mounted) return;
    setState(() => _isCanceling = false);

    if (ok) {
      CustomToast.show(context, 'Pesanan tagihan berhasil dibatalkan.');
      Navigator.pop(context, true);
    } else {
      CustomToast.show(
        context,
        'Gagal membatalkan tagihan. Silakan coba lagi.',
        isError: true,
      );
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final ImagePicker picker = ImagePicker();
      final XFile? image = await picker.pickImage(
        source: source,
        maxWidth: 800,
        imageQuality: 70,
      );
      if (image != null) {
        final bytes = await image.readAsBytes();
        final base64String = await ImageCompressor.compressImage(bytes);
        if (base64String != null) {
          setState(() {
            _base64Proof = base64String;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        CustomToast.show(context, 'Gagal memilih gambar: $e');
      }
    }
  }

  Future<void> _submitProof() async {
    if (_base64Proof == null) {
      CustomToast.show(context, 'Silakan unggah bukti pembayaran terlebih dahulu.');
      return;
    }

    setState(() => _isUploading = true);
    final success =
        await ApiService.uploadPaymentProof(_currentInvoiceId, _base64Proof!);
    setState(() => _isUploading = false);

    if (success && mounted) {
      CustomToast.show(context, 'Bukti pembayaran berhasil diunggah!');
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => PaymentSuccessReceiptPage(
            invoiceId: _currentInvoiceId,
            totalAmount: _currentTotalAmount,
            invoiceData: _currentInvoiceData,
            status: 'PENDING_VERIFICATION',
          ),
        ),
      );
    } else if (mounted) {
      CustomToast.show(context, 'Gagal mengunggah bukti pembayaran.');
    }
  }

  num _parseNum(dynamic val) {
    if (val == null) return 0;
    if (val is num) return val;
    return num.tryParse(val.toString()) ?? 0;
  }

  String _formatCurrency(dynamic amount) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(_parseNum(amount));
  }

  Widget _buildNotaCard() {
    final data = _currentInvoiceData;
    final planName = data?['planName']?.toString() ?? 'Paket Berlangganan';
    final durationMonths = _parseNum(data?['durationMonths'] ?? 1);
    final durationUnit = data?['durationUnit']?.toString() ?? 'MONTHLY';
    final baseAmount = _parseNum(data?['baseAmount'] ?? _currentTotalAmount);
    final kkAmount = _parseNum(data?['kkAmount']);
    final kkCount = _parseNum(data?['kkCount']);
    final taxAmount = _parseNum(data?['taxAmount']);
    final taxPercentage = _parseNum(data?['taxPercentage'] ?? 10);
    final isFlat = kkAmount == 0 ||
        (data?['planName']?.toString().toLowerCase().contains('flat') ?? false) ||
        (data?['planType'] == 'FLAT');
    final hasVillageId =
        (data?['villageId']?.toString().trim().isNotEmpty ?? false);
    final statusStr = (data?['status']?.toString().toUpperCase() ?? 'UNPAID');
    final canChangePlan =
        hasVillageId && (statusStr == 'UNPAID' || statusStr == 'EXPIRED');

    final label = _formatDurationLabel(durationMonths, durationUnit);

    return Card(
      elevation: 4,
      shadowColor: Colors.black12,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.blue.shade100, width: 1.5),
      ),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.blue.shade50.withValues(alpha: 0.4), Colors.white],
            stops: const [0.0, 0.3],
          ),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.receipt_long,
                        color: AppTheme.primaryColor,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'NOTA TAGIHAN',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade100,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'BELUM DIBAYAR',
                    style: TextStyle(
                      color: Colors.deepOrange,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'No. Invoice:',
                    style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                  ),
                  Text(
                    DateHelper.formatInvoiceCode(
                      _currentInvoiceId,
                      data?['createdAt'],
                    ),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Item Pesanan:',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: Colors.grey,
                  ),
                ),
                if (canChangePlan)
                  InkWell(
                    onTap: _isChangingPlan ? null : _openChangePlanSheet,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppTheme.primaryColor.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_isChangingPlan)
                            SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppTheme.primaryColor,
                              ),
                            )
                          else
                            Icon(
                              Icons.swap_horiz_rounded,
                              size: 14,
                              color: AppTheme.primaryColor,
                            ),
                          const SizedBox(width: 4),
                          Text(
                            _isChangingPlan ? 'Memuat...' : 'Ubah Paket',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.primaryColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    planName,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.blue.shade200),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      color: Colors.blue.shade800,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(thickness: 1, color: Colors.black12),
            const SizedBox(height: 12),
            const Text(
              'Rincian Perhitungan:',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 8),
            if (isFlat) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Biaya Paket Langganan ($label)',
                    style: const TextStyle(fontSize: 14),
                  ),
                  Text(
                    _formatCurrency(baseAmount),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ] else ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Biaya Dasar ($label)',
                    style: const TextStyle(fontSize: 14),
                  ),
                  Text(
                    _formatCurrency(baseAmount),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Biaya Warga ($kkCount KK)',
                    style: const TextStyle(fontSize: 14),
                  ),
                  Text(
                    _formatCurrency(kkAmount),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ],
            if (taxAmount > 0) ...[
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Pajak PPN (${taxPercentage == taxPercentage.toInt() ? taxPercentage.toInt() : taxPercentage}%)',
                    style: TextStyle(fontSize: 14, color: Colors.grey.shade700),
                  ),
                  Text(
                    _formatCurrency(taxAmount),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                const dashWidth = 6.0;
                final dashCount =
                    (constraints.constrainWidth() / (2 * dashWidth)).floor();
                return Flex(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  direction: Axis.horizontal,
                  children: List.generate(dashCount, (_) {
                    return SizedBox(
                      width: dashWidth,
                      height: 1.5,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: Colors.grey.shade400),
                      ),
                    );
                  }),
                );
              },
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'TOTAL TAGIHAN',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                Text(
                  _formatCurrency(_currentTotalAmount),
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryColor,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const CustomGradientAppBar(
        titleText: 'Pembayaran Tagihan',
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildNotaCard(),
                  const SizedBox(height: 24),
                  const Text(
                    '1. Transfer ke Rekening Berikut:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.blue.shade200),
                    ),
                    child: Text(
                      _bankAccountInfo ?? '',
                      style: const TextStyle(fontSize: 16, height: 1.5),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    '2. Unggah Bukti Pembayaran:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 12),
                  if (_base64Proof != null)
                    Container(
                      height: 200,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade300),
                        image: DecorationImage(
                          image: MemoryImage(base64Decode(_base64Proof!)),
                          fit: BoxFit.contain,
                        ),
                      ),
                      child: Align(
                        alignment: Alignment.topRight,
                        child: IconButton(
                          icon: const Icon(Icons.close, color: Colors.red),
                          onPressed: () => setState(() => _base64Proof = null),
                        ),
                      ),
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => _pickImage(ImageSource.camera),
                            icon: const Icon(Icons.camera_alt),
                            label: const Text('Kamera'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.grey.shade200,
                              foregroundColor: Colors.black87,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => _pickImage(ImageSource.gallery),
                            icon: const Icon(Icons.photo_library),
                            label: const Text('Galeri'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.grey.shade200,
                              foregroundColor: Colors.black87,
                            ),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 32),
                  ElevatedButton(
                    onPressed: (_isUploading || _isCanceling || _base64Proof == null)
                        ? null
                        : _submitProof,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: AppTheme.primaryColor,
                      foregroundColor: Colors.white,
                    ),
                    child: _isUploading
                        ? const CircularProgressIndicator(color: Colors.white)
                        : const Text(
                            'Kirim Bukti Pembayaran',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: TextButton.icon(
                      onPressed: (_isUploading || _isCanceling)
                          ? null
                          : _confirmCancelInvoice,
                      icon: _isCanceling
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              Icons.cancel_outlined,
                              size: 18,
                              color: Colors.red.shade600,
                            ),
                      label: Text(
                        _isCanceling
                            ? 'Membatalkan...'
                            : 'Batalkan Pesanan',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.red.shade600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
