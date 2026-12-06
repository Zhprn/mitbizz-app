import 'package:flutter/material.dart';

/// Menampilkan loading layar penuh (tidak bisa ditutup) selama [task] berjalan.
Future<T> withLoading<T>(
  BuildContext context,
  Future<T> Function() task,
) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder:
        (_) => const PopScope(
          canPop: false,
          child: Center(child: CircularProgressIndicator()),
        ),
  );
  try {
    return await task();
  } finally {
    navigator.pop();
  }
}
