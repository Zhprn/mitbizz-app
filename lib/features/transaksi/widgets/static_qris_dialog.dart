import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _blue = Color(0xFF1976D2);

/// QRIS statis (setting tenant `qrisMode: static`): menampilkan gambar QR toko.
/// Tidak ada pengecekan otomatis; kasir sendiri yang memastikan uang sudah masuk.
///
/// true bila kasir menekan "Sudah Dibayar".
Future<bool> showStaticQris(
  BuildContext context, {
  required int total,
  required String? tenantId,
}) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => StaticQrisDialog(total: total, tenantId: tenantId),
    ) ??
    false;

class StaticQrisDialog extends StatefulWidget {
  final int total;
  final String? tenantId;

  const StaticQrisDialog({
    super.key,
    required this.total,
    required this.tenantId,
  });

  @override
  State<StaticQrisDialog> createState() => _StaticQrisDialogState();
}

class _StaticQrisDialogState extends State<StaticQrisDialog> {
  Uint8List? _image;
  bool _loading = true;

  // Per tenant: satu HP bisa dipakai login ke tenant lain.
  String get _key => 'static_qris_${widget.tenantId}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final saved = (await SharedPreferences.getInstance()).getString(_key);
    if (!mounted) return;
    setState(() {
      _image = saved == null ? null : base64Decode(saved);
      _loading = false;
    });
  }

  Future<void> _pick() async {
    try {
      // Dikecilkan supaya muat di SharedPreferences; QR tetap terbaca.
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1000,
        imageQuality: 90,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      await (await SharedPreferences.getInstance()).setString(
        _key,
        base64Encode(bytes),
      );
      if (mounted) setState(() => _image = bytes);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red,
          content: Text("Gagal memilih gambar: $e"),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = MediaQuery.of(context).size.width < 1000;
    final total = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(widget.total);
    final padding = EdgeInsets.symmetric(vertical: isCompact ? 12 : 16);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
    );

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(isCompact ? 16 : 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                "Total Pembayaran",
                style: TextStyle(
                  fontSize: isCompact ? 12 : 14,
                  color: Colors.grey.shade600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                total,
                style: TextStyle(
                  fontSize: isCompact ? 24 : 28,
                  fontWeight: FontWeight.bold,
                  color: _blue,
                ),
              ),
              SizedBox(height: isCompact ? 16 : 20),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator(color: _blue),
                )
              else if (_image != null) ...[
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: isCompact ? 300 : 340),
                  child: Image.memory(
                    _image!,
                    fit: BoxFit.contain,
                    semanticLabel: "QRIS toko, total $total",
                  ),
                ),
                TextButton(onPressed: _pick, child: const Text("Ganti gambar")),
              ] else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: OutlinedButton.icon(
                    onPressed: _pick,
                    icon: const Icon(Icons.qr_code_2),
                    label: const Text("Pilih gambar QRIS dari galeri"),
                  ),
                ),
              Text(
                "Pastikan uang sudah masuk sebelum menekan Sudah Dibayar.",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: isCompact ? 12 : 13,
                  color: Colors.grey.shade600,
                ),
              ),
              SizedBox(height: isCompact ? 16 : 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context, false),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: _blue),
                        padding: padding,
                        shape: shape,
                      ),
                      child: const Text(
                        "Batal",
                        style: TextStyle(
                          color: _blue,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: isCompact ? 12 : 16),
                  Expanded(
                    child: ElevatedButton(
                      onPressed:
                          _image == null
                              ? null
                              : () => Navigator.pop(context, true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _blue,
                        padding: padding,
                        shape: shape,
                      ),
                      child: const Text(
                        "Sudah Dibayar",
                        style: TextStyle(
                          color: Colors.white,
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
