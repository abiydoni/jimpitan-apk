import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:jimpitan/utils/api_service.dart';
import 'package:jimpitan/utils/app_theme.dart';
import 'package:jimpitan/utils/custom_toast.dart';

/// Membuat ID room personal yang konsisten dengan ChatPage (`PERSONAL_<uidA>_<uidB>` terurut).
String buildPersonalChatRoomId(String uidA, String uidB) {
  final uids = [uidA, uidB]..sort();
  return 'PERSONAL_${uids[0]}_${uids[1]}';
}

/// Format teks struk pembayaran iuran warga untuk dikirim ke Chat Jimpitan.
String formatDuesReceiptMessage({
  required String residentName,
  required String tariffName,
  required String tariffType,
  required int totalAmount,
  required int paidTotal,
  required int remainingTotal,
  required List<Map<String, dynamic>> payments,
  String? houseCode,
}) {
  final fmt = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );
  final nowText = DateFormat('dd MMM yyyy HH:mm', 'id_ID').format(DateTime.now());
  final statusText = remainingTotal <= 0 ? 'LUNAS ✅' : 'BELUM LUNAS';

  final buf = StringBuffer()
    ..writeln('🧾 *STRUK PEMBAYARAN IURAN*')
    ..writeln('━━━━━━━━━━━━━━━━━━━━')
    ..writeln('👤 Warga : *$residentName*')
    ..writeln(
      houseCode != null && houseCode.trim().isNotEmpty
          ? '🏠 Kode  : $houseCode'
          : '📋 Jenis : $tariffName ($tariffType)',
    );
  if (houseCode != null && houseCode.trim().isNotEmpty) {
    buf.writeln('📋 Jenis : $tariffName ($tariffType)');
  }
  buf
    ..writeln('💰 Tagihan : ${fmt.format(totalAmount)}')
    ..writeln('✅ Dibayar : ${fmt.format(paidTotal)}')
    ..writeln('📌 Sisa    : ${fmt.format(remainingTotal)}')
    ..writeln('🏷️ Status  : *$statusText*');

  if (payments.isNotEmpty) {
    buf.writeln('\n📜 *Riwayat Pembayaran:*');
    final recent = payments.length > 6
        ? payments.sublist(payments.length - 6)
        : payments;
    for (final p in recent) {
      final label = (p['label'] ?? 'Pembayaran').toString();
      final dateText = (p['dateText'] ?? '-').toString();
      final amt = (p['amount'] as num?)?.toInt() ?? 0;
      buf.writeln('• $label — ${fmt.format(amt)} ($dateText)');
    }
    if (payments.length > 6) {
      buf.writeln('_(+${payments.length - 6} transaksi sebelumnya)_');
    }
  }

  buf
    ..writeln('━━━━━━━━━━━━━━━━━━━━')
    ..writeln('_Dikirim via Jimpitan • ${nowText}_');

  return buf.toString().trim();
}

/// Format teks nota langganan desa untuk dibagikan ke Chat Grup Desa.
String formatSubscriptionReceiptMessage({
  required String invoiceId,
  required String planName,
  required num totalAmount,
  required String status,
  String? durationLabel,
}) {
  final fmt = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );
  final statusLabel = status == 'PAID'
      ? 'LUNAS / TERVERIFIKASI ✅'
      : (status == 'UNPAID' ? 'MENUNGGU PEMBAYARAN' : 'MENUNGGU VALIDASI');
  final nowText = DateFormat('dd MMM yyyy HH:mm', 'id_ID').format(DateTime.now());

  return [
    '🧾 *NOTA LANGGANAN APLIKASI JIMPITAN*',
    '━━━━━━━━━━━━━━━━━━━━',
    '🔖 No. Invoice : *$invoiceId*',
    '📦 Paket       : *$planName*${durationLabel != null && durationLabel.isNotEmpty ? ' ($durationLabel)' : ''}',
    '💰 Total       : *${fmt.format(totalAmount)}*',
    '🏷️ Status      : *$statusLabel*',
    '━━━━━━━━━━━━━━━━━━━━',
    '_Transparansi Kas RT • ${nowText}_',
  ].join('\n');
}

/// Menampilkan Bottom Sheet untuk mengirim struk langsung ke Chat Jimpitan
/// (Chat Pribadi Warga terkait atau Chat Grup Warga RT).
Future<void> showSendReceiptToChatSheet({
  required BuildContext context,
  required String villageId,
  required String receiptMessage,
  String title = 'Kirim Struk ke Chat Jimpitan',
  String? targetKkId,
  String? targetKkNumber,
  String? targetHouseCode,
  String? targetName,
  bool allowPersonal = true,
}) async {
  final currentUser = FirebaseAuth.instance.currentUser;
  if (currentUser == null || villageId.trim().isEmpty) {
    CustomToast.show(
      context,
      'Sesi login atau ID desa tidak ditemukan.',
      isError: true,
    );
    return;
  }

  // Cari akun warga yang cocok dengan KK/rumah target (untuk opsi Chat Pribadi)
  List<Map<String, dynamic>> matchedResidents = [];
  if (allowPersonal) {
    try {
      final allUsers = await ApiService.getUsers(villageId);
      final targetKeys = <String>{
        if (targetKkId != null && targetKkId.trim().isNotEmpty)
          targetKkId.trim().toLowerCase(),
        if (targetKkNumber != null && targetKkNumber.trim().isNotEmpty)
          targetKkNumber.trim().toLowerCase(),
        if (targetHouseCode != null && targetHouseCode.trim().isNotEmpty)
          targetHouseCode.trim().toLowerCase(),
      };

      for (final raw in allUsers) {
        if (raw is! Map) continue;
        final u = Map<String, dynamic>.from(raw);
        final uid = (u['uid'] ?? '').toString().trim();
        if (uid.isEmpty || uid == currentUser.uid || uid.startsWith('UID-')) {
          continue;
        }
        final status = (u['status'] ?? 'ACTIVE').toString().toUpperCase();
        if (status != 'ACTIVE' && status.isNotEmpty) continue;

        final candidates = [
          u['familyId']?.toString().trim().toLowerCase(),
          u['noKK']?.toString().trim().toLowerCase(),
          u['uniqueCode']?.toString().trim().toLowerCase(),
          u['uid']?.toString().trim().toLowerCase(),
        ];

        final nameMatch =
            targetName != null &&
            targetName.trim().isNotEmpty &&
            (u['name']?.toString().trim().toLowerCase() ==
                targetName.trim().toLowerCase());

        if (candidates.any((c) => c != null && c.isNotEmpty && targetKeys.contains(c)) ||
            nameMatch) {
          matchedResidents.add(u);
        }
      }
    } catch (e) {
      debugPrint('Error mencari akun warga penerima struk: $e');
    }
  }

  if (!context.mounted) return;

  final senderName = await ApiService.getCurrentCitizenName(villageId);
  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) {
      bool isSending = false;

      Future<void> doSend({
        required String? receiverUid,
        required String roomId,
        required String roomLabel,
      }) async {
        final ok = await ApiService.sendMessage(
          villageId,
          currentUser.uid,
          receiverUid,
          receiptMessage,
          roomId: roomId,
          senderName: senderName.isNotEmpty ? senderName : 'Pengurus RT',
        );

        if (!sheetCtx.mounted) return;
        Navigator.of(sheetCtx).pop();

        if (!context.mounted) return;
        if (ok) {
          CustomToast.show(
            context,
            'Struk berhasil dikirim ke $roomLabel!',
            type: ToastType.success,
          );
        } else {
          CustomToast.show(
            context,
            'Gagal mengirim struk ke Chat Jimpitan.',
            isError: true,
          );
        }
      }

      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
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
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.forum_rounded,
                          color: AppTheme.primaryColor,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                            const Text(
                              'Struk akan langsung masuk ke obrolan beserta notifikasi HP.',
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

                  // Preview singkat struk
                  Container(
                    constraints: const BoxConstraints(maxHeight: 140),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: SingleChildScrollView(
                      child: Text(
                        receiptMessage,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF334155),
                          height: 1.4,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  if (allowPersonal) ...[
                    const Text(
                      'Chat Pribadi Warga',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF475569),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (matchedResidents.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.amber.shade200),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 18,
                              color: Colors.amber,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Belum ada akun aplikasi aktif untuk keluarga ini. Anda tetap bisa mengirim ke Grup Warga RT di bawah.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF78350F),
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      ...matchedResidents.take(4).map((res) {
                        final rUid = res['uid'].toString();
                        final rName = (res['name'] ?? 'Warga').toString();
                        final rRole = (res['statusHubungan'] ?? '').toString();
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(color: Colors.grey.shade200),
                            ),
                            leading: CircleAvatar(
                              backgroundColor: AppTheme.primaryColor.withValues(
                                alpha: 0.12,
                              ),
                              child: Icon(
                                Icons.person,
                                color: AppTheme.primaryColor,
                              ),
                            ),
                            title: Text(
                              rName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: rRole.isNotEmpty
                                ? Text(
                                    rRole,
                                    style: const TextStyle(fontSize: 12),
                                  )
                                : const Text(
                                    'Kirim ke chat pribadi warga',
                                    style: TextStyle(fontSize: 12),
                                  ),
                            trailing: isSending
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Icon(
                                    Icons.send_rounded,
                                    color: AppTheme.primaryColor,
                                    size: 20,
                                  ),
                            onTap: isSending
                                ? null
                                : () async {
                                    setSheetState(() => isSending = true);
                                    final roomId = buildPersonalChatRoomId(
                                      currentUser.uid,
                                      rUid,
                                    );
                                    await doSend(
                                      receiverUid: rUid,
                                      roomId: roomId,
                                      roomLabel: 'Chat $rName',
                                    );
                                  },
                          ),
                        );
                      }),
                    const SizedBox(height: 10),
                  ],

                  const Text(
                    'Chat Grup Desa',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF475569),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: AppTheme.primaryColor.withValues(alpha: 0.35),
                      ),
                    ),
                    tileColor: AppTheme.primaryColor.withValues(alpha: 0.05),
                    leading: CircleAvatar(
                      backgroundColor: AppTheme.primaryColor,
                      child: const Icon(Icons.groups, color: Colors.white),
                    ),
                    title: const Text(
                      'Grup Warga RT',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: const Text(
                      'Kirim struk ke ruang obrolan grup desa',
                      style: TextStyle(fontSize: 12),
                    ),
                    trailing: isSending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            Icons.send_rounded,
                            color: AppTheme.primaryColor,
                            size: 20,
                          ),
                    onTap: isSending
                        ? null
                        : () async {
                            setSheetState(() => isSending = true);
                            await doSend(
                              receiverUid: null,
                              roomId: 'GROUP_$villageId',
                              roomLabel: 'Grup Warga RT',
                            );
                          },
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
