import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../utils/app_theme.dart';
import '../utils/resident_pdf_export.dart';
import '../utils/api_service.dart';
import 'package:intl/intl.dart';
import 'package:jimpitan/main.dart'; // import routeObserver
import 'package:jimpitan/utils/custom_toast.dart';

class BillDetailPage extends StatefulWidget {
  final String familyId;
  final String villageId;
  final DateTime startDate;
  final Map<String, dynamic>? userData;

  const BillDetailPage({
    super.key,
    required this.familyId,
    required this.villageId,
    required this.startDate,
    this.userData,
  });

  @override
  State<BillDetailPage> createState() => _BillDetailPageState();
}

class _BillDetailPageState extends State<BillDetailPage> with RouteAware {
  bool _isLoading = true;
  List<Map<String, dynamic>> _tariffs = [];
  final Map<String, int> _payments = {};
  final Map<String, List<Map<String, dynamic>>> _paymentHistory = {};
  Set<String> _exemptedTariffIds = {};
  List<Map<String, dynamic>> _myExemptions = [];
  Map<String, dynamic>? _freshUserData;
  DateTime? _freshVillageStartDate;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    routeObserver.subscribe(this, ModalRoute.of(context)!);
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    super.dispose();
  }

  @override
  void didPopNext() {
    _loadData(showLoading: false);
  }

  Future<void> _loadData({bool showLoading = true}) async {
    if (showLoading) {
      setState(() => _isLoading = true);
    }
    try {
      final newPayments = <String, int>{};
      final newPaymentHistory = <String, List<Map<String, dynamic>>>{};
      final Set<String> newExemptedTariffIds = {};
      final List<Map<String, dynamic>> newMyExemptions = [];

      // 1. Fetch active tariffs
      final allTariffs = await ApiService.getTariffs(widget.villageId);
      final newTariffs = List<Map<String, dynamic>>.from(allTariffs.where((t) => t['isActive'] == true));

      DateTime? newVillageStartDate = _freshVillageStartDate;
      final allVillages = await ApiService.getVillages();
      final myVillage = allVillages.firstWhere((v) => v['id'] == widget.villageId, orElse: () => {});
      final config = myVillage['config'] as Map<String, dynamic>? ?? {};
      if (config['startDate'] != null) {
        final sDate = config['startDate'];
        if (sDate is String) {
          newVillageStartDate = DateTime.tryParse(sDate)?.toLocal();
        } else if (sDate is int) {
          newVillageStartDate = DateTime.fromMillisecondsSinceEpoch(sDate);
        }
      }

      final allUsers = await ApiService.getUsers(widget.villageId);
      final newUserData = allUsers.firstWhere(
        (u) => (u['uid']?.toString() == widget.userData?['uid']?.toString()) || 
               (u['familyId']?.toString() == widget.familyId),
        orElse: () => widget.userData ?? {},
      );

      // 2. Fetch active exemptions for this family
      final now = DateTime.now();

      String code = widget.familyId;
      String noKk = widget.familyId;
      final currentUserData = newUserData ?? widget.userData;
      if (currentUserData != null) {
        code = currentUserData['uniqueCode']?.toString() ?? currentUserData['code']?.toString() ?? widget.familyId;
        noKk = currentUserData['noKK']?.toString() ?? widget.familyId;
      }

      final uid = currentUserData?['uid']?.toString() ?? '';

      final allExemptions = await ApiService.getExemptions(widget.villageId);

      for (var exData in allExemptions) {
        final exKkId = exData['kkId']?.toString() ?? '';

        if (exKkId == widget.familyId || exKkId == code || exKkId == noKk || (uid.isNotEmpty && exKkId == uid)) {
          newMyExemptions.add(exData);
          DateTime? startTs = _parseDate(exData['startDate']);
          DateTime? endTs = _parseDate(exData['endDate']);
          
          if (startTs == null) {
            continue;
          }
          if (startTs.compareTo(now) > 0) {
            continue;
          } // belum mulai
          if (endTs != null && endTs.compareTo(now) < 0) {
            continue;
          } // sudah berakhir
          newExemptedTariffIds.add(exData['tariffId']?.toString() ?? '');
        }
      }

      // 3. Fetch payment history dari dues_journals (iuran bulanan/tahunan/dll)
      final allJournals = await ApiService.getDuesJournals(widget.villageId);
      final myJournals = allJournals.where((d) {
        final k = d['kkId']?.toString() ?? '';
        return k == widget.familyId || k == code || k == noKk || (uid.isNotEmpty && k == uid);
      }).toList();

      // Aggregate payments by tariffId
      for (var data in myJournals) {
        final tariffId = data['tariffId']?.toString() ?? '';
        final amount = (data['amount'] as num?)?.toInt() ?? 0;
        if (tariffId.isEmpty) continue;

        if (newPaymentHistory[tariffId] == null) newPaymentHistory[tariffId] = [];
        newPaymentHistory[tariffId]!.add(data);

        // Jangan masukkan pembayaran periode sebelum tanggal efektif ke sisa tagihan aktif
        final matchedTariff = newTariffs.firstWhere(
          (t) => t['id']?.toString() == tariffId,
          orElse: () => {},
        );
        if (matchedTariff.isNotEmpty) {
          final start = _resolveEffectiveStartDate(matchedTariff, newVillageStartDate ?? widget.startDate, newUserData ?? widget.userData);
          final startDay = DateTime(start.year, start.month, start.day);

          final periodStr = data['period']?.toString() ?? '';
          if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(periodStr)) {
            final pDate = DateTime.tryParse(periodStr);
            if (pDate != null && DateTime(pDate.year, pDate.month, pDate.day).isBefore(startDay)) {
              continue;
            }
          } else if (RegExp(r'^\d{4}-\d{2}$').hasMatch(periodStr)) {
            final parts = periodStr.split('-');
            final pYear = int.tryParse(parts[0]) ?? 0;
            final pMonth = int.tryParse(parts[1]) ?? 0;
            final monthEnd = DateTime(pYear, pMonth + 1, 0, 23, 59, 59);
            if (monthEnd.isBefore(startDay)) {
              continue;
            }
          }
        }

        newPayments[tariffId] = (newPayments[tariffId] ?? 0) + amount;
      }

      // 4. Juga baca jimpitan_history untuk tarif harian scan QR
      final allHistory = await ApiService.getJimpitanHistory(widget.villageId);
      final myHistory = allHistory.where((d) {
        final k = d['kkId']?.toString() ?? '';
        return k == widget.familyId || k == code || k == noKk || (uid.isNotEmpty && k == uid);
      }).toList();

      for (var data in myHistory) {
        if (data['villageId'] != widget.villageId) {
          continue;
        }
        
        // Pembayaran tipe TAGIHAN sudah dicatat di dues_journals, jadi jangan dihitung ganda
        final type = data['type']?.toString();
        if (type == 'TAGIHAN') {
          continue;
        }

        // Cari tariff yang bertipe Harian untuk desa ini
        for (var tariff in newTariffs) {
          final tType = tariff['type']?.toString() ?? '';
          if (tType == 'Harian') {
            final tariffId = tariff['id']?.toString() ?? '';
            final amount = (data['amount'] as num?)?.toInt() ?? 0;

            if (newPaymentHistory[tariffId] == null) {
              newPaymentHistory[tariffId] = [];
            }
            newPaymentHistory[tariffId]!.add(data);

            final start = _resolveEffectiveStartDate(tariff, newVillageStartDate ?? widget.startDate, newUserData ?? widget.userData);
            final startDay = DateTime(start.year, start.month, start.day);

            DateTime? scanDate;
            if (data['date'] != null && data['date'].toString().isNotEmpty) {
              scanDate = DateTime.tryParse(data['date'].toString())?.toLocal();
            } else if (data['timestamp'] != null) {
              scanDate = DateTime.tryParse(data['timestamp'].toString())?.toLocal();
            } else if (data['createdAt'] != null) {
              scanDate = _parseDate(data['createdAt']);
            }

            if (scanDate != null) {
              final scanDay = DateTime(scanDate.year, scanDate.month, scanDate.day);
              if (scanDay.isBefore(startDay)) {
                continue; // Scan sebelum tanggal efektif tidak dihitung ke pembayaran aktif
              }
            }

            newPayments[tariffId] = (newPayments[tariffId] ?? 0) + amount;
          }
        }
      }

      if (mounted) {
        setState(() {
          _tariffs = newTariffs;
          _freshVillageStartDate = newVillageStartDate;
          _freshUserData = newUserData;
          _exemptedTariffIds = newExemptedTariffIds;
          _myExemptions = newMyExemptions;
          _payments
            ..clear()
            ..addAll(newPayments);
          _paymentHistory
            ..clear()
            ..addAll(newPaymentHistory);
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading bill details: $e");
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  DateTime _resolveEffectiveStartDate(
    Map<String, dynamic> tariff,
    DateTime villageStart,
    Map<String, dynamic>? userData,
  ) {
    DateTime effective = villageStart;

    if (userData != null && userData['createdAt'] != null) {
      final uCreated = userData['createdAt'];
      DateTime? uDate;
      if (uCreated is String) {
        uDate = DateTime.tryParse(uCreated)?.toLocal();
      } else if (uCreated is int) {
        uDate = DateTime.fromMillisecondsSinceEpoch(uCreated);
      }

      if (uDate != null && uDate.isAfter(effective)) {
        effective = uDate;
      }
    }

    if (tariff['createdAt'] != null) {
      final tCreated = tariff['createdAt'];
      DateTime? tDate;
      if (tCreated is String) {
        tDate = DateTime.tryParse(tCreated)?.toLocal();
      } else if (tCreated is int) {
        tDate = DateTime.fromMillisecondsSinceEpoch(tCreated);
      }
      if (tDate != null && tDate.isAfter(effective)) {
        effective = tDate;
      }
    }
    return effective;
  }

  DateTime _getEffectiveStartDate(Map<String, dynamic> tariff) {
    return _resolveEffectiveStartDate(
      tariff,
      _freshVillageStartDate ?? widget.startDate,
      _freshUserData ?? widget.userData,
    );
  }

  /// Returns effective start date AND its source label
  (DateTime, String) _getEffectiveDateWithSource(Map<String, dynamic> tariff) {
    DateTime effective = _freshVillageStartDate ?? widget.startDate;
    String source = 'Registrasi Desa';

    final currentUserData = _freshUserData ?? widget.userData;
    if (currentUserData != null && currentUserData['createdAt'] != null) {
      final uCreated = currentUserData['createdAt'];
      DateTime? uDate;
      if (uCreated is String) {
        uDate = DateTime.tryParse(uCreated)?.toLocal();
      } else if (uCreated is int) {
        uDate = DateTime.fromMillisecondsSinceEpoch(uCreated);
      }
      if (uDate != null && uDate.isAfter(effective)) {
        effective = uDate;
        source = 'Registrasi Warga';
      }
    }

    if (tariff['createdAt'] != null) {
      final tCreated = tariff['createdAt'];
      DateTime? tDate;
      if (tCreated is String) {
        tDate = DateTime.tryParse(tCreated)?.toLocal();
      } else if (tCreated is int) {
        tDate = DateTime.fromMillisecondsSinceEpoch(tCreated);
      }
      if (tDate != null && tDate.isAfter(effective)) {
        effective = tDate;
        source = 'Registrasi Tarif';
      }
    }
    return (effective, source);
  }

  DateTime? _parseDate(dynamic val) {
    if (val == null) return null;
    if (val is int) return DateTime.fromMillisecondsSinceEpoch(val);
    if (val is String && val.isNotEmpty) return DateTime.tryParse(val)?.toLocal();
    return null;
  }

  int _calculateExpectedTotal(
    String type,
    int nominal,
    Map<String, dynamic> tariff,
  ) {
    final start = _getEffectiveStartDate(tariff);
    final now = DateTime.now();

    if (type == 'Harian') {
      final startMidnight = DateTime(start.year, start.month, start.day);
      // Hanya menghitung tanggal yang sudah lewat (kemarin dan sebelumnya), hari ini dan tanggal mendatang tidak dihitung
      final yesterdayMidnight = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 1));
      
      if (startMidnight.isAfter(yesterdayMidnight)) {
        return 0;
      }

      Set<String> exemptedDates = {};
      for (var ex in _myExemptions) {
        if (ex['tariffId'] == tariff['id']) {
          DateTime? s = _parseDate(ex['startDate']);
          DateTime? e = _parseDate(ex['endDate']);
          if (s != null) {
            DateTime c = DateTime(s.year, s.month, s.day);
            DateTime end = e != null ? DateTime(e.year, e.month, e.day) : yesterdayMidnight;
            while (!c.isAfter(end)) {
              exemptedDates.add(DateFormat('yyyy-MM-dd').format(c));
              c = c.add(const Duration(days: 1));
            }
          }
        }
      }

      int validDays = 0;
      DateTime current = startMidnight;
      while (!current.isAfter(yesterdayMidnight)) {
        if (!exemptedDates.contains(DateFormat('yyyy-MM-dd').format(current))) {
          validDays++;
        }
        current = current.add(const Duration(days: 1));
      }

      return validDays * nominal;
    } else if (type == 'Bulanan') {
      int validMonths = 0;
      DateTime current = DateTime(start.year, start.month, 1);
      final endOfYearMonth = DateTime(now.year, 12, 1);

      while (!current.isAfter(endOfYearMonth)) {
        final monthStart = DateTime(current.year, current.month, 1);
        final monthEnd = DateTime(current.year, current.month + 1, 0, 23, 59, 59);

        bool isMonthExempted = false;
        for (var ex in _myExemptions) {
          if (ex['tariffId'] == tariff['id']) {
            DateTime? s = _parseDate(ex['startDate']);
            DateTime? e = _parseDate(ex['endDate']);
            if (s != null) {
              final sStart = DateTime(s.year, s.month, s.day);
              final eEnd = e != null ? DateTime(e.year, e.month, e.day, 23, 59, 59) : null;

              if (!sStart.isAfter(monthEnd) && (eEnd == null || !eEnd.isBefore(monthStart))) {
                isMonthExempted = true;
                break;
              }
            }
          }
        }

        if (!isMonthExempted) {
          validMonths++;
        }
        current = DateTime(current.year, current.month + 1, 1);
      }

      return validMonths * nominal;
    } else if (type == 'Tahunan') {
      int validYears = 0;
      for (int y = start.year; y <= now.year; y++) {
        final yearStart = DateTime(y, 1, 1);
        final yearEnd = DateTime(y, 12, 31, 23, 59, 59);

        bool isYearExempted = false;
        for (var ex in _myExemptions) {
          if (ex['tariffId'] == tariff['id']) {
            DateTime? s = _parseDate(ex['startDate']);
            DateTime? e = _parseDate(ex['endDate']);
            if (s != null) {
              final sStart = DateTime(s.year, s.month, s.day);
              final eEnd = e != null ? DateTime(e.year, e.month, e.day, 23, 59, 59) : null;

              if (!sStart.isAfter(yearEnd) && (eEnd == null || !eEnd.isBefore(yearStart))) {
                isYearExempted = true;
                break;
              }
            }
          }
        }

        if (!isYearExempted) {
          validYears++;
        }
      }

      return validYears * nominal;
    } else if (type == 'Sekali Bayar' ||
        type == 'Insidentil' ||
        type == 'Lainnya') {
      bool isExempted = false;
      for (var ex in _myExemptions) {
        if (ex['tariffId'] == tariff['id']) {
          isExempted = true;
          break;
        }
      }
      return isExempted ? 0 : nominal;
    }
    return 0; // Default fallback
  }

  String _formatCurrency(int amount) {
    return 'Rp ${amount.toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (Match m) => '${m[1]}.')}';
  }

  Future<void> _shareBillDetailPdf() async {
    try {
      final tariffs = <Map<String, dynamic>>[];
      int overallExpected = 0;
      int overallPaid = 0;

      for (final tariff in _tariffs) {
        if (_exemptedTariffIds.contains(tariff['id'])) continue;
        final tariffId = tariff['id']?.toString() ?? '';
        final type = tariff['type']?.toString() ?? 'Harian';
        final nominal = (tariff['amount'] as num?)?.toInt() ?? 0;
        final expectedTotal = _calculateExpectedTotal(type, nominal, tariff);
        final totalPaid = _payments[tariffId] ?? 0;
        overallExpected += expectedTotal;
        overallPaid += totalPaid;
        tariffs.add({
          'name': tariff['name']?.toString() ?? 'Tarif',
          'type': type,
          'paid': totalPaid,
          'arrears': expectedTotal - totalPaid,
        });
      }

      final overallTotal = (overallExpected - overallPaid).clamp(
        0,
        999999999999,
      );
      final currentUserData = _freshUserData ?? widget.userData;
      final residentName = currentUserData?['name']?.toString() ?? 'Warga';
      final fileName =
          'Detail_Tagihan_${residentName.replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_')}.pdf';

      await shareBillDetailPdf(
        residentName: residentName,
        fileName: fileName,
        tariffs: tariffs,
        overallExpected: overallExpected,
        overallPaid: overallPaid,
        overallTotal: overallTotal,
      );

      if (mounted) {
        CustomToast.show(context, 'PDF detail tagihan berhasil dibagikan.');
      }
    } catch (e) {
      if (mounted) {
        CustomToast.show(context, 'Gagal membuat PDF detail tagihan: $e', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    int overallExpected = 0;
    int overallPaid = 0;
    if (!_isLoading && _tariffs.isNotEmpty) {
      for (var tariff in _tariffs) {
        if (_exemptedTariffIds.contains(tariff['id'])) continue; // dibebaskan
        final tariffId = tariff['id']?.toString() ?? '';
        final type = tariff['type']?.toString() ?? 'Harian';
        final nominal = (tariff['amount'] as num?)?.toInt() ?? 0;
        overallExpected += _calculateExpectedTotal(type, nominal, tariff);
        overallPaid += _payments[tariffId] ?? 0;
      }
    }
    final overallTotal = (overallExpected - overallPaid).clamp(
      0,
      double.maxFinite.toInt(),
    );

    return ValueListenableBuilder<Color>(
      valueListenable: AppTheme.primaryColorNotifier,
      builder: (context, primaryColor, _) {
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: const SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarBrightness: Brightness.dark,
            statusBarIconBrightness: Brightness.light,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarIconBrightness: Brightness.dark,
          ),
          child: Scaffold(
            backgroundColor: const Color(0xFFF8FAFC), // Light modern background
            body: Stack(
              children: [
                // Glowing orb 1
                Positioned(
                  top: -100,
                  right: -50,
                  child: Container(
                    width: 300,
                    height: 300,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: primaryColor.withValues(alpha: 0.15),
                      boxShadow: [
                        BoxShadow(
                          color: primaryColor.withValues(alpha: 0.15),
                          blurRadius: 100,
                          spreadRadius: 50,
                        ),
                      ],
                    ),
                  ),
                ),
                // Glowing orb 2
                Positioned(
                  bottom: 50,
                  left: -100,
                  child: Container(
                    width: 250,
                    height: 250,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: primaryColor.withValues(alpha: 0.1),
                      boxShadow: [
                        BoxShadow(
                          color: primaryColor.withValues(alpha: 0.1),
                          blurRadius: 80,
                          spreadRadius: 30,
                        ),
                      ],
                    ),
                  ),
                ),
                // Main content
                _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : CustomScrollView(
                        physics: const BouncingScrollPhysics(),
                        slivers: [
                          _buildSliverAppBar(overallTotal, primaryColor),
                          if (_tariffs.isEmpty)
                            const SliverFillRemaining(
                              child: Center(
                                child: Text(
                                  "Belum ada daftar tarif di desa ini.",
                                  style: TextStyle(color: Colors.grey),
                                ),
                              ),
                            )
                          else
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(16, 24, 16, 48),
                              sliver: SliverList(
                                delegate: SliverChildBuilderDelegate(
                                  (context, index) {
                                    final visibleTariffs = _tariffs
                                        .where(
                                          (t) =>
                                              !_exemptedTariffIds.contains(t['id']),
                                        )
                                        .toList();

                                    if (index < visibleTariffs.length) {
                                      return _buildTariffCard(
                                        visibleTariffs[index],
                                      );
                                    }
                                    return const SizedBox.shrink();
                                  },
                                  childCount: _tariffs
                                      .where(
                                        (t) =>
                                            !_exemptedTariffIds.contains(t['id']),
                                      )
                                      .length,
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
    );
  }

  Widget _buildSliverAppBar(int overallTotal, Color primaryColor) {
    return SliverAppBar(
      expandedHeight: 220.0,
      floating: false,
      pinned: true,
      backgroundColor: Colors.transparent,
      systemOverlayStyle: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      elevation: 0,
      leading: Padding(
        padding: const EdgeInsets.all(8.0),
        child: InkWell(
          onTap: () => Navigator.maybePop(context),
          borderRadius: BorderRadius.circular(20),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Colors.white,
              size: 18,
            ),
          ),
        ),
      ),
      title: const Text(
        'Detail Tagihan Warga',
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: 18,
          letterSpacing: 0.3,
        ),
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4.0),
          child: InkWell(
            onTap: _shareBillDetailPdf,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.share_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
      ],
      flexibleSpace: ClipRRect(
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(24),
          bottomRight: Radius.circular(24),
        ),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                primaryColor,
                AppTheme.secondaryColor,
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: primaryColor.withValues(alpha: 0.35),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Dekorasi Lingkaran Kanan Atas
              Positioned(
                right: -30,
                top: -20,
                child: IgnorePointer(
                  child: Container(
                    width: 140,
                    height: 140,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.1),
                    ),
                  ),
                ),
              ),
              // Dekorasi Lingkaran Kiri Bawah
              Positioned(
                left: -20,
                bottom: 0,
                child: IgnorePointer(
                  child: Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.05),
                    ),
                  ),
                ),
              ),
              FlexibleSpaceBar(
                background: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 52, 20, 16),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.account_balance_wallet_outlined,
                                color: Colors.white,
                                size: 15,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'Total Semua Tagihan',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _formatCurrency(overallTotal),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 32,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                          ),
                        ),
                        if (overallTotal == 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 4.0),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.greenAccent.withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text(
                                '✨ Lunas! Terima kasih.',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Return list of unpaid periods (label, amount, paid).
  List<Map<String, dynamic>> _getUnpaidPeriods(
    String type,
    int nominal,
    int totalPaid,
    Map<String, dynamic> tariff,
  ) {
    final start = _getEffectiveStartDate(tariff);
    final now = DateTime.now();
    final periods = <Map<String, dynamic>>[];

    if (type == 'Bulanan') {
      DateTime cursor = DateTime(start.year, start.month, 1);
      final endOfYearMonth = DateTime(now.year, 12, 1);
      int accumulatedPaid = totalPaid;
      while (!cursor.isAfter(endOfYearMonth)) {
        final monthStart = DateTime(cursor.year, cursor.month, 1);
        final monthEnd = DateTime(cursor.year, cursor.month + 1, 0, 23, 59, 59);

        bool isMonthExempted = false;
        for (var ex in _myExemptions) {
          if (ex['tariffId'] == tariff['id']) {
            DateTime? s = ex['startDate'] != null
                ? DateTime.tryParse(ex['startDate'].toString())?.toLocal()
                : null;
            DateTime? e = ex['endDate'] != null
                ? DateTime.tryParse(ex['endDate'].toString())?.toLocal()
                : null;
            if (s != null) {
              final sStart = DateTime(s.year, s.month, s.day);
              final eEnd = e != null
                  ? DateTime(e.year, e.month, e.day, 23, 59, 59)
                  : null;

              if (!sStart.isAfter(monthEnd) &&
                  (eEnd == null || !eEnd.isBefore(monthStart))) {
                isMonthExempted = true;
                break;
              }
            }
          }
        }

        if (!isMonthExempted) {
          final label = '${_monthName(cursor.month)} ${cursor.year}';
          final paid = accumulatedPaid >= nominal
              ? nominal
              : (accumulatedPaid > 0 ? accumulatedPaid : 0);
          accumulatedPaid = (accumulatedPaid - nominal).clamp(0, 9999999);
          periods.add({
            'label': label,
            'amount': nominal,
            'paid': paid,
            'date': cursor,
          });
        }
        cursor = DateTime(cursor.year, cursor.month + 1, 1);
      }
    } else if (type == 'Tahunan') {
      int accumulatedPaid = totalPaid;
      for (int y = start.year; y <= now.year; y++) {
        final yearStart = DateTime(y, 1, 1);
        final yearEnd = DateTime(y, 12, 31, 23, 59, 59);

        bool isYearExempted = false;
        for (var ex in _myExemptions) {
          if (ex['tariffId'] == tariff['id']) {
            DateTime? s = ex['startDate'] != null
                ? DateTime.tryParse(ex['startDate'].toString())?.toLocal()
                : null;
            DateTime? e = ex['endDate'] != null
                ? DateTime.tryParse(ex['endDate'].toString())?.toLocal()
                : null;
            if (s != null) {
              final sStart = DateTime(s.year, s.month, s.day);
              final eEnd = e != null
                  ? DateTime(e.year, e.month, e.day, 23, 59, 59)
                  : null;

              if (!sStart.isAfter(yearEnd) &&
                  (eEnd == null || !eEnd.isBefore(yearStart))) {
                isYearExempted = true;
                break;
              }
            }
          }
        }

        if (!isYearExempted) {
          final paid = accumulatedPaid >= nominal
              ? nominal
              : (accumulatedPaid > 0 ? accumulatedPaid : 0);
          accumulatedPaid = (accumulatedPaid - nominal).clamp(0, 9999999);
          periods.add({
            'label': 'Tahun $y',
            'amount': nominal,
            'paid': paid,
            'date': DateTime(y),
          });
        }
      }
    } else if (type == 'Harian') {
      final startMidnight = DateTime(start.year, start.month, start.day);
      final todayMidnight = DateTime(now.year, now.month, now.day);
      // Hanya menghitung tanggal yang sudah lewat (kemarin dan sebelumnya), hari ini dan masa depan tidak dihitung
      final yesterdayMidnight = todayMidnight.subtract(const Duration(days: 1));
      final endOfCurrentMonth = DateTime(now.year, now.month + 1, 0);

      if (startMidnight.isAfter(endOfCurrentMonth)) {
        return periods;
      }

      Set<String> exemptedDates = {};
      for (var ex in _myExemptions) {
        if (ex['tariffId'] == tariff['id']) {
          DateTime? s = _parseDate(ex['startDate']);
          DateTime? e = _parseDate(ex['endDate']);
          if (s != null) {
            DateTime c = DateTime(s.year, s.month, s.day);
            DateTime end = e != null
                ? DateTime(e.year, e.month, e.day)
                : endOfCurrentMonth;
            while (!c.isAfter(end)) {
              exemptedDates.add(DateFormat('yyyy-MM-dd').format(c));
              c = c.add(const Duration(days: 1));
            }
          }
        }
      }

      List<DateTime> validDates = [];
      DateTime current = startMidnight;
      while (!current.isAfter(yesterdayMidnight)) {
        if (!exemptedDates.contains(DateFormat('yyyy-MM-dd').format(current))) {
          validDates.add(current);
        }
        current = current.add(const Duration(days: 1));
      }

      Map<String, int> dailyPaid = {};
      Set<String> explicitPaidDates = {};
      final history = _paymentHistory[tariff['id']] ?? [];

      for (var h in history) {
        final amt = (h['amount'] as num?)?.toInt() ?? 0;
        final periodStr = h['period']?.toString() ?? '';

        if (h['paidDates'] != null) {
          List dates = [];
          if (h['paidDates'] is List) {
            dates = h['paidDates'] as List;
          } else if (h['paidDates'] is String) {
            try {
              final decoded = jsonDecode(h['paidDates'].toString());
              if (decoded is List) dates = decoded;
            } catch (_) {}
          }
          for (var d in dates) {
            final dStr = d.toString().trim();
            if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(dStr)) {
              explicitPaidDates.add(dStr);
              dailyPaid[dStr] = (dailyPaid[dStr] ?? 0) + nominal;
            }
          }
          continue;
        }

        if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(periodStr)) {
          explicitPaidDates.add(periodStr);
          dailyPaid[periodStr] = (dailyPaid[periodStr] ?? 0) + amt;
          continue;
        }

        String? dStr;
        final rawDate = h['date']?.toString() ?? '';
        if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(rawDate)) {
          dStr = rawDate;
        } else {
          final tsStr = h['timestamp'] ?? h['createdAt'];
          if (tsStr != null) {
            final t = DateTime.tryParse(tsStr.toString())?.toLocal();
            if (t != null) {
              dStr = DateFormat('yyyy-MM-dd').format(t);
            }
          }
        }

        if (dStr != null) {
          dailyPaid[dStr] = (dailyPaid[dStr] ?? 0) + amt;
          if (amt >= nominal && nominal > 0) {
            explicitPaidDates.add(dStr);
          }
        }
      }

      int totalAssignedFromScans = 0;
      Set<String> validDateStrings =
          validDates.map((d) => DateFormat('yyyy-MM-dd').format(d)).toSet();

      for (var dStr in dailyPaid.keys.toList()) {
        if (validDateStrings.contains(dStr)) {
          int amt = dailyPaid[dStr]!;
          int applied = amt >= nominal ? nominal : amt;
          dailyPaid[dStr] = applied;
          totalAssignedFromScans += applied;
        } else {
          dailyPaid[dStr] = 0;
        }
      }

      int remainingPool = totalPaid - totalAssignedFromScans;
      if (remainingPool < 0) remainingPool = 0;

      for (var date in validDates) {
        final dStr = DateFormat('yyyy-MM-dd').format(date);
        int currentPaid = dailyPaid[dStr] ?? 0;
        if (currentPaid < nominal && remainingPool > 0) {
          int needed = nominal - currentPaid;
          int applied = remainingPool >= needed ? needed : remainingPool;
          dailyPaid[dStr] = currentPaid + applied;
          remainingPool -= applied;
        }
      }

      Map<String, Map<String, dynamic>> monthlyData = {};

      for (var date in validDates) {
        final dStr = DateFormat('yyyy-MM-dd').format(date);
        final monthKey =
            '${date.year}-${date.month.toString().padLeft(2, '0')}';
        if (!monthlyData.containsKey(monthKey)) {
          monthlyData[monthKey] = {
            'date': DateTime(date.year, date.month),
            'amount': 0,
            'paid': 0,
            'unpaidDates': <int>[],
            'paidCount': 0,
            'validCount': 0,
          };
        }

        monthlyData[monthKey]!['amount'] =
            (monthlyData[monthKey]!['amount'] as int) + nominal;
        monthlyData[monthKey]!['validCount'] =
            (monthlyData[monthKey]!['validCount'] as int) + 1;

        int paidForDay = dailyPaid[dStr] ?? 0;
        monthlyData[monthKey]!['paid'] =
            (monthlyData[monthKey]!['paid'] as int) + paidForDay;

        if (paidForDay < nominal) {
          (monthlyData[monthKey]!['unpaidDates'] as List<int>).add(date.day);
        } else {
          monthlyData[monthKey]!['paidCount'] =
              (monthlyData[monthKey]!['paidCount'] as int) + 1;
        }
      }

      // Pastikan bulan berjalan selalu ada di daftar agar bisa ditampilkan bersama bulan yang masih berhutang
      final currentMonthKey =
          '${now.year}-${now.month.toString().padLeft(2, '0')}';
      if (!monthlyData.containsKey(currentMonthKey)) {
        monthlyData[currentMonthKey] = {
          'date': DateTime(now.year, now.month),
          'amount': 0,
          'paid': 0,
          'unpaidDates': <int>[],
          'paidCount': 0,
          'validCount': 0,
        };
      }

      final sortedKeys = monthlyData.keys.toList()..sort();
      for (var key in sortedKeys) {
        final data = monthlyData[key]!;
        final date = data['date'] as DateTime;
        final unpaidDays = data['unpaidDates'] as List<int>;
        final daysInMonth = DateTime(date.year, date.month + 1, 0).day;
        final isCurrentMonth =
            date.year == now.year && date.month == now.month;

        String label = '${_monthName(date.month)} ${date.year}';

        periods.add({
          'label': label,
          'amount': data['amount'],
          'paid': data['paid'],
          'date': date,
          'isHarian': true,
          'isCurrentMonth': isCurrentMonth,
          'daysInMonth': daysInMonth,
          'nominal': nominal,
          'startMidnight': startMidnight,
          'yesterdayMidnight': yesterdayMidnight,
          'exemptedDates': exemptedDates,
          'dailyPaid': dailyPaid,
          'explicitPaidDates': explicitPaidDates,
          'paidCount': data['paidCount'] as int,
          'unpaidCount': unpaidDays.length,
          'validCount': data['validCount'] as int,
        });
      }
    }
    return periods;
  }

  String _monthName(int month) {
    const names = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Ags',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    return names[month - 1];
  }

  Widget _buildTariffCard(Map<String, dynamic> tariff) {
    final name = tariff['name']?.toString() ?? 'Tarif';
    final type = tariff['type']?.toString() ?? 'Harian';
    final nominal = (tariff['amount'] as num?)?.toInt() ?? 0;
    final tariffId = tariff['id']?.toString() ?? '';

    final expectedTotal = _calculateExpectedTotal(type, nominal, tariff);
    final totalPaid = _payments[tariffId] ?? 0;
    final arrears = expectedTotal - totalPaid;
    final (effectiveDate, effectiveSource) = _getEffectiveDateWithSource(tariff);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () => _showPaymentHistory(tariffId, name),
                child: Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryColor.withValues(
                                    alpha: 0.1,
                                  ),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.receipt_long,
                                  color: AppTheme.primaryColor,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                      color: Color(0xFF1E293B),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      type,
                                      style: const TextStyle(
                                        color: Color(0xFF64748B),
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Icon(
                            Icons.chevron_right,
                            color: Colors.grey.shade400,
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC).withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          children: [
                            _buildModernInfoRow(
                              'Tarif per $type',
                              _formatCurrency(nominal),
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8.0),
                              child: Divider(
                                height: 1,
                                color: Color(0xFFE2E8F0),
                              ),
                            ),
                            // Mulai dihitung
                            Row(
                              children: [
                                Icon(
                                  Icons.event_available,
                                  size: 14,
                                  color: AppTheme.primaryColor,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Mulai dihitung: ${DateFormat('dd MMMM yyyy', 'id_ID').format(effectiveDate)} ($effectiveSource)',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppTheme.primaryColor,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (type != 'Harian') ...[
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 8.0),
                                child: Divider(
                                  height: 1,
                                  color: Color(0xFFE2E8F0),
                                ),
                              ),
                              _buildModernInfoRow(
                                'Total Diwajibkan',
                                _formatCurrency(expectedTotal),
                              ),
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 8.0),
                                child: Divider(
                                  height: 1,
                                  color: Color(0xFFE2E8F0),
                                ),
                              ),
                              _buildModernInfoRow(
                                'Total Terbayar',
                                _formatCurrency(totalPaid),
                                valueColor: Colors.green.shade600,
                              ),
                            ],
                          ],
                        ),
                      ),

                      // Period Breakdown — hanya tampil untuk Bulanan/Tahunan/Harian
                      if (type == 'Bulanan' ||
                          type == 'Tahunan' ||
                          type == 'Harian') ...[
                        const SizedBox(height: 12),
                        _buildPeriodBreakdown(type, nominal, totalPaid, tariff),
                      ],
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Sisa Tagihan',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: arrears > 0
                                  ? Colors.red.shade50
                                  : Colors.green.shade50,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: arrears > 0
                                    ? Colors.red.shade200
                                    : Colors.green.shade200,
                              ),
                            ),
                            child: Text(
                              _formatCurrency(arrears > 0 ? arrears : 0),
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 16,
                                color: arrears > 0
                                    ? Colors.red.shade700
                                    : Colors.green.shade700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModernInfoRow(String label, String value, {Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF64748B),
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: valueColor ?? const Color(0xFF1E293B),
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildPeriodBreakdown(
    String type,
    int nominal,
    int totalPaid,
    Map<String, dynamic> tariff,
  ) {
    final allPeriods = _getUnpaidPeriods(type, nominal, totalPaid, tariff);
    // Untuk Harian: tampilkan bulan yang masih ada hutang + bulan berjalan
    // Untuk Bulanan/Tahunan: hanya tampilkan periode yang belum lunas
    final displayed = allPeriods.where((p) {
      final hasDebt = (p['amount'] as int) - (p['paid'] as int) > 0;
      final isCurrentMonth = p['isCurrentMonth'] == true;
      return type == 'Harian' ? (hasDebt || isCurrentMonth) : hasDebt;
    }).toList();
    if (displayed.isEmpty) return const SizedBox.shrink();

    final debtPeriodCount = displayed
        .where((p) => (p['amount'] as int) - (p['paid'] as int) > 0)
        .length;
    final bool hasAnyDebt = debtPeriodCount > 0;

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: Container(
        decoration: BoxDecoration(
          color: hasAnyDebt ? Colors.red.shade50 : Colors.green.shade50,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: hasAnyDebt ? Colors.red.shade100 : Colors.green.shade200,
          ),
        ),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          childrenPadding: const EdgeInsets.only(
            left: 14,
            right: 14,
            bottom: 10,
          ),
          leading: Icon(
            hasAnyDebt
                ? Icons.warning_amber_rounded
                : Icons.calendar_month_rounded,
            color: hasAnyDebt ? Colors.red.shade400 : Colors.green.shade600,
            size: 20,
          ),
          title: Text(
            hasAnyDebt
                ? '$debtPeriodCount periode belum lunas'
                : 'Rincian jimpitan bulan berjalan',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: hasAnyDebt ? Colors.red.shade700 : Colors.green.shade800,
            ),
          ),
          subtitle: Text(
            hasAnyDebt
                ? 'Ketuk untuk lihat detail'
                : 'Bulan sebelumnya lunas • Ketuk untuk lihat tanggal',
            style: TextStyle(
              fontSize: 11,
              color: hasAnyDebt ? Colors.red.shade400 : Colors.green.shade600,
            ),
          ),
          iconColor: hasAnyDebt ? Colors.red.shade400 : Colors.green.shade600,
          collapsedIconColor:
              hasAnyDebt ? Colors.red.shade300 : Colors.green.shade400,
          children: [
            if (type == 'Harian') ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8, top: 2),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    _buildDateLegendItem(
                      Colors.green.shade100,
                      Colors.green.shade400,
                      Colors.green.shade900,
                      'Sudah bayar',
                    ),
                    _buildDateLegendItem(
                      Colors.red.shade50,
                      Colors.red.shade300,
                      Colors.red.shade700,
                      'Belum bayar',
                    ),
                    _buildDateLegendItem(
                      Colors.grey.shade100,
                      Colors.grey.shade300,
                      Colors.grey.shade500,
                      'Di luar periode',
                    ),
                  ],
                ),
              ),
              ...displayed.map((p) => _buildHarianMonthDateGrid(p)),
            ] else
              ...displayed.map((p) {
                final bill = p['amount'] as int;
                final paid = p['paid'] as int;
                final sisa = bill - paid;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Icon(
                              Icons.radio_button_unchecked,
                              size: 12,
                              color: Colors.red.shade300,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                p['label'],
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.red.shade800,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _formatCurrency(sisa),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.red.shade700,
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildDateLegendItem(
    Color bgColor,
    Color borderColor,
    Color textColor,
    String label,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 11,
          height: 11,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: borderColor, width: 1),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            color: textColor,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildHarianMonthDateGrid(Map<String, dynamic> p) {
    final bill = p['amount'] as int;
    final paid = p['paid'] as int;
    final sisa = bill - paid;
    final hasDebt = sisa > 0;
    final isCurrentMonth = p['isCurrentMonth'] == true;
    final monthDate = p['date'] as DateTime;
    final daysInMonth = p['daysInMonth'] as int;
    final nominal = p['nominal'] as int;
    final startMidnight = p['startMidnight'] as DateTime;
    final yesterdayMidnight = p['yesterdayMidnight'] as DateTime;
    final exemptedDates = p['exemptedDates'] as Set<String>;
    final dailyPaid = p['dailyPaid'] as Map<String, int>;
    final explicitPaidDates = p['explicitPaidDates'] as Set<String>;
    final unpaidCount = p['unpaidCount'] as int;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: hasDebt ? Colors.red.shade100 : Colors.green.shade200,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(
                      Icons.calendar_month_rounded,
                      size: 15,
                      color:
                          hasDebt ? Colors.red.shade600 : Colors.green.shade600,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        p['label'],
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: hasDebt
                              ? Colors.red.shade800
                              : Colors.green.shade800,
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
                        color: hasDebt
                            ? Colors.red.shade50
                            : Colors.green.shade50,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        hasDebt
                            ? '$unpaidCount blm bayar'
                            : (isCurrentMonth ? 'Bulan berjalan' : 'Lunas'),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: hasDebt
                              ? Colors.red.shade600
                              : Colors.green.shade700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Text(
                hasDebt ? _formatCurrency(sisa) : 'Lunas',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: hasDebt ? Colors.red.shade700 : Colors.green.shade700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: List.generate(daysInMonth, (index) {
              final day = index + 1;
              final date = DateTime(monthDate.year, monthDate.month, day);
              final dateStr = DateFormat('yyyy-MM-dd').format(date);
              final dayLabel = day.toString().padLeft(2, '0');

              final paidAmt = dailyPaid[dateStr] ?? 0;
              final isExplicitPaid = explicitPaidDates.contains(dateStr);
              final isBeforeStart = date.isBefore(startMidnight);
              final isAfterYesterday = date.isAfter(yesterdayMidnight);
              final isExempted = exemptedDates.contains(dateStr);

              final bool isPaid =
                  (nominal > 0 && paidAmt >= nominal) || isExplicitPaid;
              final bool isPartial =
                  !isPaid && paidAmt > 0 && !isBeforeStart && !isAfterYesterday;
              final bool isOutOfRange =
                  !isPaid && (isBeforeStart || isAfterYesterday || isExempted);

              Color bgColor;
              Color borderColor;
              Color textColor;
              String statusHint;

              if (isPaid) {
                bgColor = Colors.green.shade100;
                borderColor = Colors.green.shade400;
                textColor = Colors.green.shade900;
                statusHint = 'Sudah bayar';
              } else if (isPartial) {
                bgColor = Colors.orange.shade100;
                borderColor = Colors.orange.shade400;
                textColor = Colors.orange.shade900;
                statusHint = 'Bayar sebagian (${_formatCurrency(paidAmt)})';
              } else if (isOutOfRange) {
                bgColor = Colors.grey.shade100;
                borderColor = Colors.grey.shade200;
                textColor = Colors.grey.shade400;
                statusHint = isExempted
                    ? 'Bebas iuran'
                    : (isBeforeStart ? 'Sebelum mulai' : 'Belum jatuh tempo');
              } else {
                bgColor = Colors.red.shade50;
                borderColor = Colors.red.shade300;
                textColor = Colors.red.shade700;
                statusHint = 'Belum bayar';
              }

              return Tooltip(
                message:
                    '$dayLabel ${_monthName(monthDate.month)} ${monthDate.year} • $statusHint',
                child: Container(
                  width: 26,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: borderColor, width: 1),
                  ),
                  child: Text(
                    dayLabel,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight:
                          isOutOfRange ? FontWeight.w500 : FontWeight.bold,
                      color: textColor,
                      height: 1.0,
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  void _showPaymentHistory(String tariffId, String tariffName) {
    final history = _paymentHistory[tariffId] ?? [];
    history.sort((a, b) {
      final tAStr = a['timestamp'] ?? a['createdAt'];
      final tBStr = b['timestamp'] ?? b['createdAt'];
      DateTime? tA = tAStr != null ? DateTime.tryParse(tAStr.toString())?.toLocal() : null;
      DateTime? tB = tBStr != null ? DateTime.tryParse(tBStr.toString())?.toLocal() : null;
      if (tA == null || tB == null) return 0;
      return tB.compareTo(tA);
    });

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
            child: Container(
              height: MediaQuery.of(context).size.height * 0.7,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.9),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(32),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(top: 12, bottom: 8),
                      height: 5,
                      width: 40,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Riwayat Pembayaran',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 20,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tariffName,
                          style: TextStyle(
                            color: AppTheme.primaryColor,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: history.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.history_toggle_off,
                                  size: 64,
                                  color: Colors.grey.shade300,
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'Belum ada riwayat pembayaran',
                                  style: TextStyle(
                                    color: Colors.grey.shade500,
                                    fontSize: 16,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 8,
                            ),
                            itemCount: history.length,
                            itemBuilder: (context, index) {
                              final item = history[index];
                              final amount =
                                  (item['amount'] as num?)?.toInt() ?? 0;
                              final tsStr = item['timestamp'] ?? item['createdAt'];
                              DateTime? ts = tsStr != null ? DateTime.tryParse(tsStr.toString())?.toLocal() : null;
                              final dateStr = ts != null
                                  ? '${ts.day}/${ts.month}/${ts.year}'
                                  : '-';
                              final desc =
                                  item['description']?.toString() ??
                                  item['period']?.toString() ??
                                  '';

                              return Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: const Color(0xFFF1F5F9),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.02,
                                      ),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: Colors.green.shade50,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        Icons.check,
                                        color: Colors.green.shade600,
                                        size: 20,
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            desc.isNotEmpty
                                                ? desc
                                                : 'Pembayaran Masuk',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF1E293B),
                                              fontSize: 14,
                                            ),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            dateStr,
                                            style: const TextStyle(
                                              color: Color(0xFF94A3B8),
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      '+${_formatCurrency(amount)}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        color: Colors.green.shade700,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
