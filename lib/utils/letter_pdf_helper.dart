import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Membuat dan membagikan / mencetak PDF Surat Pengantar RT resmi dari data pengajuan.
Future<void> shareOfficialLetterPdf({
  required Map<String, dynamic> letter,
  required String villageName,
  String? villageAddress,
}) async {
  final doc = pw.Document();

  final letterNumber = (letter['letterNumber'] ?? '-').toString();
  final letterType = (letter['letterType'] ?? 'Surat Pengantar').toString();
  final requesterName = (letter['requesterName'] ?? '-').toString();
  final nik = (letter['nik'] ?? '-').toString();
  final noKK = (letter['noKK'] ?? '-').toString();
  final jenisKelamin = (letter['jenisKelamin'] ?? '-').toString();
  final ttl = (letter['tempatTanggalLahir'] ?? '-').toString();
  final agama = (letter['agama'] ?? '-').toString();
  final pekerjaan = (letter['pekerjaan'] ?? '-').toString();
  final alamat = (letter['alamat'] ?? '-').toString();
  final purpose = (letter['purpose'] ?? '-').toString();
  final notes = (letter['notes'] ?? '').toString().trim();
  final approverName = (letter['approvedByName'] ?? 'Ketua RT').toString();

  final approvedAtRaw = letter['approvedAt'] ?? letter['updatedAt'] ?? letter['createdAt'];
  final letterDate = (approvedAtRaw != null
          ? DateTime.tryParse(approvedAtRaw.toString())?.toLocal()
          : null) ??
      DateTime.now();
  final formattedDate = DateFormat('d MMMM yyyy', 'id_ID').format(letterDate);

  pw.TableRow buildRow(String label, String value) {
    return pw.TableRow(
      children: [
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3.5),
          child: pw.Text(label, style: const pw.TextStyle(fontSize: 11)),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3.5, horizontal: 6),
          child: pw.Text(':', style: const pw.TextStyle(fontSize: 11)),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3.5),
          child: pw.Text(
            value.trim().isEmpty ? '-' : value,
            style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
          ),
        ),
      ],
    );
  }

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(46, 40, 46, 40),
      build: (pw.Context ctx) {
        return pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            // Kop Surat
            pw.Center(
              child: pw.Column(
                children: [
                  pw.Text(
                    'PENGURUS RUKUN TETANGGA / LINGKUNGAN',
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    villageName.toUpperCase(),
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.indigo900,
                    ),
                    textAlign: pw.TextAlign.center,
                  ),
                  if (villageAddress != null && villageAddress.trim().isNotEmpty) ...[
                    pw.SizedBox(height: 3),
                    pw.Text(
                      villageAddress.trim(),
                      style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700),
                      textAlign: pw.TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
            pw.SizedBox(height: 10),
            pw.Container(height: 2.2, color: PdfColors.black),
            pw.SizedBox(height: 2),
            pw.Container(height: 0.7, color: PdfColors.black),
            pw.SizedBox(height: 20),

            // Judul & Nomor Surat
            pw.Center(
              child: pw.Column(
                children: [
                  pw.Text(
                    'SURAT PENGANTAR',
                    style: pw.TextStyle(
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                      decoration: pw.TextDecoration.underline,
                      letterSpacing: 1.2,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Nomor: $letterNumber',
                    style: const pw.TextStyle(fontSize: 11),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 20),

            // Pembuka
            pw.Text(
              'Yang bertanda tangan di bawah ini Pengurus $villageName menerangkan dengan sebenarnya bahwa:',
              style: const pw.TextStyle(fontSize: 11, lineSpacing: 4),
              textAlign: pw.TextAlign.justify,
            ),
            pw.SizedBox(height: 14),

            // Tabel Biodata Pemohon
            pw.Padding(
              padding: const pw.EdgeInsets.only(left: 14),
              child: pw.Table(
                columnWidths: const {
                  0: pw.FixedColumnWidth(135),
                  1: pw.FixedColumnWidth(16),
                  2: pw.FlexColumnWidth(),
                },
                children: [
                  buildRow('Nama Lengkap', requesterName),
                  buildRow('NIK', nik),
                  buildRow('Nomor KK', noKK),
                  buildRow('Jenis Kelamin', jenisKelamin),
                  buildRow('Tempat, Tgl Lahir', ttl),
                  buildRow('Agama', agama),
                  buildRow('Pekerjaan', pekerjaan),
                  buildRow('Alamat', alamat),
                ],
              ),
            ),
            pw.SizedBox(height: 16),

            // Jenis & Keperluan
            pw.Text(
              'Orang tersebut di atas adalah benar-benar warga kami yang berdomisili di lingkungan $villageName. Surat pengantar ini diberikan untuk keperluan:',
              style: const pw.TextStyle(fontSize: 11, lineSpacing: 4),
              textAlign: pw.TextAlign.justify,
            ),
            pw.SizedBox(height: 10),
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                border: pw.Border.all(color: PdfColors.grey400),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    letterType,
                    style: pw.TextStyle(
                      fontSize: 11.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    purpose,
                    style: const pw.TextStyle(fontSize: 11, lineSpacing: 3),
                  ),
                  if (notes.isNotEmpty) ...[
                    pw.SizedBox(height: 4),
                    pw.Text(
                      'Catatan: $notes',
                      style: pw.TextStyle(
                        fontSize: 10,
                        fontStyle: pw.FontStyle.italic,
                        color: PdfColors.grey700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            pw.SizedBox(height: 16),

            // Penutup
            pw.Text(
              'Demikian surat pengantar ini dibuat dengan sebenarnya untuk dapat dipergunakan sebagaimana mestinya. Atas perhatian dan kerja samanya kami ucapkan terima kasih.',
              style: const pw.TextStyle(fontSize: 11, lineSpacing: 4),
              textAlign: pw.TextAlign.justify,
            ),
            pw.Spacer(),

            // Area Tanda Tangan & QR Verifikasi Nomor Surat
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.BarcodeWidget(
                      barcode: pw.Barcode.qrCode(),
                      data: 'SP-RT|$letterNumber|$requesterName|$formattedDate',
                      width: 68,
                      height: 68,
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      'Dokumen digital Jimpitan',
                      style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
                    ),
                  ],
                ),
                pw.SizedBox(
                  width: 200,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pw.Text(
                        formattedDate,
                        style: const pw.TextStyle(fontSize: 11),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        'Pengurus $villageName',
                        style: pw.TextStyle(
                          fontSize: 11,
                          fontWeight: pw.FontWeight.bold,
                        ),
                        textAlign: pw.TextAlign.center,
                      ),
                      pw.SizedBox(height: 54),
                      pw.Text(
                        '( $approverName )',
                        style: pw.TextStyle(
                          fontSize: 11,
                          fontWeight: pw.FontWeight.bold,
                          decoration: pw.TextDecoration.underline,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );

  final bytes = await doc.save();
  final safeName = requesterName.replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_');
  await Printing.sharePdf(
    bytes: bytes,
    filename: 'Surat_Pengantar_$safeName.pdf',
  );
}
