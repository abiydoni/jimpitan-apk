import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:in_app_update/in_app_update.dart';
import '../utils/api_service.dart';
import '../utils/app_theme.dart';

const String kPlayStoreUrl =
    'https://play.google.com/store/apps/details?id=jimpitan.appsbee.my.id';
const String kPlayStoreMarketUri = 'market://details?id=jimpitan.appsbee.my.id';

/// Membuka aplikasi Google Play Store ke halaman aplikasi Jimpitan Digital.
/// Langsung memanggil launchUrl tanpa bergantung pada canLaunchUrl agar kebal
/// terhadap pembatasan package visibility di Android 11+.
Future<void> launchPlayStore() async {
  final marketUri = Uri.parse(kPlayStoreMarketUri);
  final webUri = Uri.parse(kPlayStoreUrl);

  try {
    final launched = await launchUrl(
      marketUri,
      mode: LaunchMode.externalApplication,
    );
    if (launched) return;
  } catch (e) {
    debugPrint('Could not launch market uri: $e');
  }

  try {
    final launched = await launchUrl(
      webUri,
      mode: LaunchMode.externalApplication,
    );
    if (launched) return;
  } catch (e) {
    debugPrint('Could not launch web play store uri (external): $e');
  }

  try {
    await launchUrl(webUri, mode: LaunchMode.platformDefault);
  } catch (e) {
    debugPrint('Could not launch web play store uri (default): $e');
  }
}

/// Cek apakah platform mendukung Google Play In-App Update (khusus Android native).
bool get _isAndroidNative =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Cek versi app ke Google Play Store & server backend.
/// Menampilkan dialog konfirmasi kecil dan elegan jika ada pembaruan.
Future<void> checkAndShowUpdateDialog(
  BuildContext context, {
  bool forceShow = false,
}) async {
  try {
    final info = await PackageInfo.fromPlatform();
    final currentVersion = info.version; // contoh: "1.10.5"

    // 1. Cek pembaruan via Google Play In-App Update API (khusus Android)
    bool hasPlayStoreUpdate = false;
    AppUpdateInfo? playUpdateInfo;
    if (_isAndroidNative) {
      try {
        final updateInfo = await InAppUpdate.checkForUpdate();

        // Jika update fleksibel sebelumnya sudah selesai terunduh, langsung selesaikan instalasi
        if (updateInfo.installStatus == InstallStatus.downloaded) {
          await InAppUpdate.completeFlexibleUpdate();
          return;
        }

        // Jika immediate update sempat tertunda di tengah proses, lanjutkan otomatis
        if (updateInfo.updateAvailability ==
            UpdateAvailability.developerTriggeredUpdateInProgress) {
          await InAppUpdate.performImmediateUpdate();
          return;
        }

        if (updateInfo.updateAvailability ==
            UpdateAvailability.updateAvailable) {
          hasPlayStoreUpdate = true;
          playUpdateInfo = updateInfo;
        }
      } catch (e) {
        debugPrint('Play Store In-App Update check skipped: $e');
      }
    }

    // 2. Cek metadata versi dari server backend
    final versionData = await ApiService.checkAppVersion();
    final latestVersion = versionData?['latestVersion']?.toString() ?? '';
    final minVersion = versionData?['minVersion']?.toString() ?? '';
    final forceUpdate = versionData?['forceUpdate'] == true;
    final showNotification =
        versionData?['showNotification'] ??
        versionData?['showUpdateNotification'] ??
        true;
    final releaseNotes = versionData?['releaseNotes']?.toString() ?? '';

    final hasBackendUpdate =
        latestVersion.isNotEmpty &&
        _isNewerVersion(latestVersion, currentVersion);
    final hasUpdate = hasPlayStoreUpdate || hasBackendUpdate;

    if (!hasUpdate && !forceShow) return;

    final isForced =
        forceUpdate ||
        (minVersion.isNotEmpty && _isNewerVersion(minVersion, currentVersion));

    // Jika notifikasi ditutup di backend & bukan update wajib & bukan pemicu manual, lewati
    if (showNotification == false && !isForced && !forceShow) return;

    if (!context.mounted) return;

    final displayLatestVersion = (hasBackendUpdate && latestVersion.isNotEmpty)
        ? 'v$latestVersion'
        : 'Terbaru';

    showDialog(
      context: context,
      barrierDismissible: !isForced,
      builder: (ctx) => CompactUpdateDialog(
        currentVersion: currentVersion,
        latestVersion: displayLatestVersion,
        releaseNotes: releaseNotes,
        isForced: isForced,
        playUpdateInfo: playUpdateInfo,
      ),
    );
  } catch (e) {
    debugPrint('checkAndShowUpdateDialog error: $e');
  }
}

/// Dialog Konfirmasi Pembaruan: mendukung Google Play In-App Update
/// (Immediate & Flexible) serta fallback aman ke Google Play Store.
class CompactUpdateDialog extends StatefulWidget {
  final String currentVersion;
  final String latestVersion;
  final String releaseNotes;
  final bool isForced;
  final AppUpdateInfo? playUpdateInfo;

  const CompactUpdateDialog({
    super.key,
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseNotes,
    required this.isForced,
    this.playUpdateInfo,
  });

  @override
  State<CompactUpdateDialog> createState() => _CompactUpdateDialogState();
}

class _CompactUpdateDialogState extends State<CompactUpdateDialog> {
  bool _isUpdating = false;
  String _statusText = '';

  Future<void> _handleUpdate() async {
    if (_isUpdating) return;

    setState(() {
      _isUpdating = true;
      _statusText = 'Menghubungkan ke Google Play...';
    });

    try {
      AppUpdateInfo? updateInfo = widget.playUpdateInfo;

      // Cek ulang ke Google Play saat tombol ditekan jika sebelumnya belum terdeteksi
      if (_isAndroidNative && updateInfo == null) {
        try {
          final freshInfo = await InAppUpdate.checkForUpdate();
          if (freshInfo.installStatus == InstallStatus.downloaded) {
            await InAppUpdate.completeFlexibleUpdate();
            return;
          }
          if (freshInfo.updateAvailability ==
                  UpdateAvailability.updateAvailable ||
              freshInfo.updateAvailability ==
                  UpdateAvailability.developerTriggeredUpdateInProgress) {
            updateInfo = freshInfo;
          }
        } catch (e) {
          debugPrint('InAppUpdate re-check skipped: $e');
        }
      }

      if (_isAndroidNative && updateInfo != null) {
        // 1. Prioritas utama: Immediate In-App Update (layar penuh resmi di dalam aplikasi)
        if (updateInfo.immediateUpdateAllowed) {
          if (mounted) {
            setState(() => _statusText = 'Memulai pembaruan...');
          }
          try {
            final result = await InAppUpdate.performImmediateUpdate();
            if (result == AppUpdateResult.success) {
              if (mounted && !widget.isForced) {
                Navigator.of(context).pop();
              }
              return;
            }
            if (result == AppUpdateResult.userDeniedUpdate) {
              if (mounted) {
                if (!widget.isForced) {
                  Navigator.of(context).pop();
                } else {
                  setState(() {
                    _isUpdating = false;
                    _statusText = '';
                  });
                }
              }
              return;
            }
          } catch (e) {
            debugPrint('performImmediateUpdate error: $e');
          }
        }

        // 2. Alternatif di dalam aplikasi: Flexible In-App Update (unduh lalu pasang)
        if (updateInfo.flexibleUpdateAllowed) {
          if (mounted) {
            setState(() => _statusText = 'Mengunduh pembaruan...');
          }
          try {
            final result = await InAppUpdate.startFlexibleUpdate();
            if (result == AppUpdateResult.success) {
              if (mounted) {
                setState(() => _statusText = 'Memasang pembaruan...');
              }
              await InAppUpdate.completeFlexibleUpdate();
              if (mounted && !widget.isForced) {
                Navigator.of(context).pop();
              }
              return;
            }
            if (result == AppUpdateResult.userDeniedUpdate) {
              if (mounted) {
                if (!widget.isForced) {
                  Navigator.of(context).pop();
                } else {
                  setState(() {
                    _isUpdating = false;
                    _statusText = '';
                  });
                }
              }
              return;
            }
          } catch (e) {
            debugPrint('startFlexibleUpdate error: $e');
          }
        }
      }

      // 3. Fallback: Buka halaman aplikasi di Google Play Store
      if (mounted) {
        setState(() => _statusText = 'Membuka Google Play Store...');
      }
      await launchPlayStore();
      if (mounted) {
        if (!widget.isForced) {
          Navigator.of(context).pop();
        } else {
          setState(() {
            _isUpdating = false;
            _statusText = '';
          });
        }
      }
    } catch (e) {
      debugPrint('_handleUpdate error: $e');
      if (mounted) {
        setState(() {
          _isUpdating = false;
          _statusText = '';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final canClose = !widget.isForced && !_isUpdating;

    return PopScope(
      canPop: canClose,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        elevation: 8,
        backgroundColor: Colors.white,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header Icon Kecil & Modern
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [AppTheme.primaryColor, AppTheme.secondaryColor],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.primaryColor.withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.rocket_launch_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(height: 12),

              // Judul & Badge Versi
              const Text(
                'Pembaruan Tersedia',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E293B),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'v${widget.currentVersion} ➔ ${widget.latestVersion}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primaryColor,
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Pesan Singkat
              Text(
                widget.isForced
                    ? 'Versi terbaru wajib diperbarui untuk dapat melanjutkan penggunaan aplikasi.'
                    : 'Versi baru sudah siap di Google Play Store. Perbarui sekarang untuk performa dan stabilitas terbaik.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: widget.isForced
                      ? Colors.red.shade700
                      : const Color(0xFF64748B),
                  height: 1.4,
                ),
              ),

              // Catatan Rilis (jika ada)
              if (widget.releaseNotes.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    widget.releaseNotes.trim(),
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF475569),
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],

              // Status proses update (saat sedang menghubungkan/mengunduh)
              if (_isUpdating && _statusText.isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _statusText,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 16),

              // Tombol Tindakan (Tunda / Perbarui)
              Row(
                children: [
                  if (!widget.isForced) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _isUpdating
                            ? null
                            : () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF64748B),
                          side: const BorderSide(color: Color(0xFFE2E8F0)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        child: const Text(
                          'Nanti',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _isUpdating ? null : _handleUpdate,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryColor,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      child: Text(
                        _isUpdating ? 'Memproses...' : 'Perbarui',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bandingkan dua versi dalam format "X.Y.Z".
/// Return true jika [a] lebih baru dari [b].
bool _isNewerVersion(String a, String b) {
  try {
    final partsA = a.split('.').map(int.parse).toList();
    final partsB = b.split('.').map(int.parse).toList();
    for (int i = 0; i < 3; i++) {
      final va = i < partsA.length ? partsA[i] : 0;
      final vb = i < partsB.length ? partsB[i] : 0;
      if (va > vb) return true;
      if (va < vb) return false;
    }
    return false; // sama
  } catch (_) {
    return false;
  }
}
