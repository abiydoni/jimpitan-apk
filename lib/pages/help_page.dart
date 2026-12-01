import 'package:flutter/material.dart';
import '../widgets/custom_gradient_app_bar.dart';
import 'package:jimpitan/utils/app_theme.dart';
import 'package:jimpitan/utils/api_service.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:flutter/services.dart';

import 'package:jimpitan/utils/custom_toast.dart';
import 'package:jimpitan/widgets/help_subscription_status_widget.dart';
import 'package:jimpitan/utils/csv_template_helper.dart';

class HelpPage extends StatelessWidget {
  final String? villageId;
  const HelpPage({super.key, this.villageId});

  void _downloadCsvTemplate(BuildContext context) async {
    await CsvTemplateHelper.downloadTemplate(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const CustomGradientAppBar(titleText: 'Pusat Bantuan'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
        children: [
          if (villageId != null)
            HelpSubscriptionStatusWidget(villageId: villageId!),
          _buildVillageInfoCard(),
          _buildHelpCard(
            title: 'Tutorial Lengkap Pemakaian Aplikasi (Web Bergambar)',
            icon: Icons.menu_book_rounded,
            description:
                'Pelajari panduan visual lengkap mulai dari pembuatan desa baru, cara warga bergabung, input data warga & KK, hingga scan QR jimpitan harian yang kompatibel dengan tampilan HP.',
            buttonText: 'Buka Tutorial Online',
            onPressed: () async {
              final Uri tutorialUri = Uri.parse(
                'https://jimpitan-backend.appsbee.my.id/tutorial',
              );
              try {
                bool launched = await launchUrl(
                  tutorialUri,
                  mode: LaunchMode.externalApplication,
                );
                if (!launched) {
                  launched = await launchUrl(
                    tutorialUri,
                    mode: LaunchMode.platformDefault,
                  );
                }
                if (!launched && context.mounted) {
                  CustomToast.show(
                    context,
                    'Tidak dapat membuka browser untuk tutorial online.',
                    isError: true,
                  );
                }
              } catch (e) {
                debugPrint('Error launching tutorial URL: $e');
                if (context.mounted) {
                  CustomToast.show(
                    context,
                    'Gagal membuka tutorial online.',
                    isError: true,
                  );
                }
              }
            },
          ),
          const SizedBox(height: 16),
          _buildHelpCard(
            title: 'Import Data Warga Massal (CSV)',
            icon: Icons.file_download,
            description:
                'Gunakan fitur ini untuk mengunduh format template CSV yang dibutuhkan saat Anda ingin menambahkan banyak warga sekaligus ke dalam sistem.',
            buttonText: 'Unduh Template CSV',
            onPressed: () => _downloadCsvTemplate(context),
          ),
        ],
      ),
    );
  }

  Widget _buildHelpCard({
    required String title,
    required IconData icon,
    required String description,
    String? buttonText,
    VoidCallback? onPressed,
  }) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: AppTheme.primaryColor),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              description,
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade700,
                height: 1.5,
              ),
            ),
            if (buttonText != null && onPressed != null) ...[
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: onPressed,
                  icon: const Icon(Icons.download),
                  label: Text(buttonText),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildVillageInfoCard() {
    if (villageId == null) return const SizedBox.shrink();

    return FutureBuilder<Map<String, dynamic>?>(
      future: ApiService.getVillage(villageId!),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError || !snapshot.hasData || snapshot.data == null) {
          return const SizedBox.shrink();
        }

        final villageData = snapshot.data!;
        final String villageName = villageData['name'] ?? 'Desa';
        final String uniqueCode = villageData['uniqueCode'] ?? '-';

        return Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: Colors.grey.shade200),
          ),
          color: Colors.white,
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header Section
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: AppTheme.primaryColor),
                child: Row(
                  children: [
                    const Icon(
                      Icons.location_city,
                      color: Colors.white,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Informasi & Bergabung',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.white70,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            villageName,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Code Section (Ticket Style)
                    const Text(
                      'Kode Undangan Desa / RT',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 16,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppTheme.primaryColor.withValues(alpha: 0.3),
                          style: BorderStyle.solid,
                          width: 2,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              uniqueCode,
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 4.0,
                                color: AppTheme.primaryColor,
                              ),
                            ),
                          ),
                          Builder(
                            builder: (ctx) => ElevatedButton.icon(
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: uniqueCode),
                                );
                                CustomToast.show(ctx, 'Kode berhasil disalin!');
                              },
                              icon: const Icon(Icons.copy, size: 16),
                              label: const Text(
                                'Salin',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.primaryColor,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),
                    const Divider(),
                    const SizedBox(height: 20),

                    // Instructions Section
                    const Text(
                      'Bagaimana cara warga bergabung?',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildStepRow(
                      icon: Icons.download_rounded,
                      step: '1',
                      title: 'Unduh Aplikasi',
                      desc:
                          'Warga mengunduh aplikasi Jimpitan Warga dari Play Store atau App Store.',
                      extraAction: Padding(
                        padding: const EdgeInsets.only(top: 8.0),
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final Uri marketUri = Uri.parse(
                              'market://details?id=jimpitan.appsbee.my.id',
                            );
                            final Uri webUrl = Uri.parse(
                              'https://play.google.com/store/apps/details?id=jimpitan.appsbee.my.id',
                            );
                            try {
                              bool launched = await launchUrl(
                                marketUri,
                                mode: LaunchMode.externalApplication,
                              );
                              if (!launched) {
                                launched = await launchUrl(
                                  webUrl,
                                  mode: LaunchMode.externalApplication,
                                );
                              }
                              if (!launched) {
                                await launchUrl(
                                  webUrl,
                                  mode: LaunchMode.platformDefault,
                                );
                              }
                            } catch (e) {
                              try {
                                await launchUrl(
                                  webUrl,
                                  mode: LaunchMode.externalApplication,
                                );
                              } catch (err) {
                                debugPrint('Could not launch play store: $err');
                              }
                            }
                          },
                          icon: const Icon(Icons.shop, size: 16),
                          label: const Text(
                            'Buka Play Store',
                            style: TextStyle(fontSize: 12),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.primaryColor,
                            side: BorderSide(color: AppTheme.primaryColor),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                      ),
                    ),
                    _buildStepRow(
                      icon: Icons.person_add_alt_1_rounded,
                      step: '2',
                      title: 'Buat Akun Baru',
                      desc:
                          'Warga mendaftar atau masuk dengan instan menggunakan akun Google.',
                    ),
                    _buildStepRow(
                      icon: Icons.login_rounded,
                      step: '3',
                      title: 'Masukkan Kode',
                      desc:
                          'Warga memilih menu "Bergabung dengan Desa" dan memasukkan kode di atas.',
                    ),
                    _buildStepRow(
                      icon: Icons.verified_user_rounded,
                      step: '4',
                      title: 'Tunggu Persetujuan',
                      desc:
                          'Admin (Anda) menyetujui permintaan warga yang masuk melalui aplikasi.',
                      isLast: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStepRow({
    required IconData icon,
    required String step,
    required String title,
    required String desc,
    bool isLast = false,
    Widget? extraAction,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppTheme.primaryColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Icon(icon, color: AppTheme.primaryColor, size: 20),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Langkah $step: $title',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  desc,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Colors.black54,
                    height: 1.4,
                  ),
                ),
                ?extraAction,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
