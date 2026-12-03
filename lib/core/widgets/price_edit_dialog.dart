import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

String _rupiah(int number) => number.toString().replaceAllMapped(
  RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
  (Match m) => '${m[1]}.',
);

/// Asks the cashier for a unit price, starting from [currentPrice]. Only for products with
/// "Harga Bisa Diubah": the backend keeps hargaJual for every other product.
/// Returns null when cancelled.
Future<int?> showPriceEditDialog(
  BuildContext context, {
  required String productName,
  required int currentPrice,
  required int defaultPrice,
}) async {
  final controller = TextEditingController(text: '$currentPrice');
  final result = await showDialog<int>(
    context: context,
    builder:
        (ctx) => AlertDialog(
          title: Text('Harga $productName'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  prefixText: 'Rp ',
                  labelText: 'Harga satuan',
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(ctx, defaultPrice),
                child: Text('Pakai harga awal Rp ${_rupiah(defaultPrice)}'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () {
                final value = int.tryParse(controller.text);
                if (value != null) Navigator.pop(ctx, value);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
  );
  controller.dispose();
  return result;
}
