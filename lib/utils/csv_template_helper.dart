import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:file_saver/file_saver.dart';
import 'package:open_filex/open_filex.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:jimpitan/utils/custom_toast.dart';

class CsvTemplateHelper {
  static const String csvHeader =
      "No KK,NIK,Nama Lengkap,Status Hubungan,Status Perkawinan,Jenis Kelamin,Tempat Lahir,Tanggal Lahir,Alamat,Agama,Pekerjaan,Status Hidup,Email,No HP,Jabatan,Kode Rumah\n";

  static const String sampleData =
      "3270123456789012,3270000000000001,Budi Santoso,Kepala Keluarga,Kawin,Laki-laki,Jakarta,1980-01-01,Jl. Merdeka No 1,Islam,Karyawan Swasta,Aktif,budi@email.com,08123456789,WARGA,\n"
      "3270123456789012,3270000000000002,Siti Aminah,Istri,Kawin,Perempuan,Bandung,1982-02-02,Jl. Merdeka No 1,Islam,Mengurus Rumah Tangga,Aktif,siti@email.com,08129876543,WARGA,\n";

  /// Mengunduh file template CSV warga massal secara standar
  static Future<void> downloadTemplate(BuildContext context) async {
    try {
      final String csvContent = csvHeader + sampleData;
      final List<int> utf8Bytes = utf8.encode(csvContent);
      final Uint8List bytes = Uint8List.fromList(utf8Bytes);

      if (kIsWeb) {
        await FileSaver.instance.saveFile(
          name: 'template_import_warga',
          bytes: bytes,
          fileExtension: 'csv',
          mimeType: MimeType.csv,
        );
        if (!context.mounted) return;
        CustomToast.show(context, 'Template CSV berhasil diunduh.');
        return;
      }

      // Di Android/iOS/Desktop: gunakan saveAs() agar muncul dialog File Manager (SAF)
      // sehingga pengguna bisa langsung menyimpan ke folder Download / Dokumen.
      try {
        final String? savedPath = await FileSaver.instance.saveAs(
          name: 'template_import_warga',
          bytes: bytes,
          fileExtension: 'csv',
          mimeType: MimeType.csv,
        );

        if (!context.mounted) return;
        if (savedPath != null && savedPath.isNotEmpty) {
          CustomToast.show(context, 'Template CSV berhasil disimpan!');
        } else {
          CustomToast.show(context, 'Penyimpanan template dibatalkan.');
        }
        return;
      } catch (e) {
        debugPrint('saveAs gagal, mencoba fallback saveFile + OpenFilex: $e');
      }

      // Fallback 1: Simpan ke direktori aplikasi lalu buka langsung file-nya
      try {
        final String path = await FileSaver.instance.saveFile(
          name: 'template_import_warga',
          bytes: bytes,
          fileExtension: 'csv',
          mimeType: MimeType.csv,
        );
        if (path.isNotEmpty) {
          await OpenFilex.open(path);
          if (!context.mounted) return;
          CustomToast.show(context, 'Template CSV disimpan & dibuka.');
          return;
        }
      } catch (e) {
        debugPrint('Fallback saveFile/OpenFilex gagal, mencoba browser: $e');
      }

      // Fallback 2: Unduh langsung lewat browser dari server tutorial
      final Uri templateUri = Uri.parse(
        'https://jimpitan-backend.appsbee.my.id/tutorial/download_template',
      );
      final bool launched = await launchUrl(
        templateUri,
        mode: LaunchMode.externalApplication,
      );
      if (!context.mounted) return;
      if (launched) {
        CustomToast.show(context, 'Membuka unduhan template CSV di browser...');
      } else {
        CustomToast.show(
          context,
          'Gagal mengunduh template CSV.',
          isError: true,
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      CustomToast.show(context, 'Gagal mengunduh template: $e', isError: true);
    }
  }
}
