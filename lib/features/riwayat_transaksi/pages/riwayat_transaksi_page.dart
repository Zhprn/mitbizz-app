import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/widgets/custom_app_bar.dart';
import '../../../core/providers/auth_provider.dart';
import '../widgets/invoice_modal.dart';

class RiwayatTransaksiPage extends StatefulWidget {
  const RiwayatTransaksiPage({super.key});

  @override
  State<RiwayatTransaksiPage> createState() => _RiwayatTransaksiPageState();
}

class _RiwayatTransaksiPageState extends State<RiwayatTransaksiPage> {
  List<dynamic> transactionData = [];
  List<dynamic> filteredData = [];
  bool isLoading = true;
  String? errorMessage;
  final TextEditingController _searchController = TextEditingController();

  int currentPage = 1;
  int totalPages = 1;
  int _total = 0;

  // Filter dikirim ke API; null = semua.
  List<dynamic> _capsters = [];
  String? _capsterFilter;
  DateTimeRange? _period;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      fetchTransactions();
      _fetchCapsters();
    });
  }

  /// Semua capster, termasuk yang nonaktif: transaksi lamanya tetap perlu difilter.
  /// Tenant tanpa capster (bukan barbershop) tidak melihat filter ini.
  Future<void> _fetchCapsters() async {
    final authProv = context.read<AuthProvider>();
    try {
      final res = await authProv.authenticatedGet(
        '/api/capsters?tenantId=${authProv.tenantId}&limit=100',
      );
      if (res.statusCode == 200 && mounted) {
        setState(() => _capsters = json.decode(res.body)['data']['data'] ?? []);
      }
    } catch (e) {
      debugPrint("Error Fetching Capster: $e");
    }
  }

  Future<void> _pickPeriod() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange: _period,
      helpText: "Pilih Periode",
    );
    if (picked == null) return;
    setState(() => _period = picked);
    fetchTransactions(page: 1);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> fetchTransactions({int page = 1}) async {
    if (!mounted) return;

    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final authProv = context.read<AuthProvider>();
      final String? outletId = authProv.outletId;
      final String? tenantId = authProv.tenantId;

      if (outletId == null) {
        setState(() {
          errorMessage = "Outlet ID tidak ditemukan";
          isLoading = false;
        });
        return;
      }

      final ymd = DateFormat('yyyy-MM-dd');
      final filters =
          [
            if (_capsterFilter != null) '&capsterId=$_capsterFilter',
            if (_period != null)
              '&startDate=${ymd.format(_period!.start)}&endDate=${ymd.format(_period!.end)}',
          ].join();

      final responses = await Future.wait([
        authProv.authenticatedGet(
          '/api/orders?outletId=$outletId&page=$page&limit=10$filters',
        ),
        authProv.authenticatedGet('/api/order-items?outletId=$outletId'),
      ]);

      final orderResponse = responses[0];
      final itemResponse = responses[1];

      if (orderResponse.statusCode == 200) {
        final Map<String, dynamic> orderJson = json.decode(orderResponse.body);

        List<dynamic> orders = [];
        if (orderJson['data'] != null && orderJson['data']['data'] != null) {
          orders = orderJson['data']['data'];
        } else if (orderJson['data'] is List) {
          orders = orderJson['data'];
        }

        int parsedTotalPages = 1;
        int parsedTotal = orders.length;
        final meta =
            orderJson['data'] is Map
                ? orderJson['data']['meta']
                : orderJson['meta'];
        if (meta != null) {
          parsedTotalPages = meta['totalPages'] ?? 1;
          parsedTotal = meta['total'] ?? parsedTotal;
        }

        List<dynamic> allItems = [];
        if (itemResponse.statusCode == 200) {
          final Map<String, dynamic> itemJson = json.decode(itemResponse.body);
          if (itemJson['data'] is List) {
            allItems = itemJson['data'];
          } else if (itemJson['data'] != null &&
              itemJson['data']['data'] is List) {
            allItems = itemJson['data']['data'];
          }
        }

        for (var order in orders) {
          final String currentOrderId = order['id']?.toString() ?? '';
          final int itemCount =
              allItems
                  .where(
                    (item) => item['orderId']?.toString() == currentOrderId,
                  )
                  .length;
          order['itemCount'] = itemCount;
        }

        if (mounted) {
          setState(() {
            transactionData = orders;
            currentPage = page;
            totalPages = parsedTotalPages;
            _total = parsedTotal;
            isLoading = false;
          });
          _filterSearch(_searchController.text);
        }
      } else if (orderResponse.statusCode == 401) {
        if (mounted) {
          setState(() {
            errorMessage = "Sesi telah berakhir. Silakan login kembali.";
            isLoading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            errorMessage = "Gagal memuat data (${orderResponse.statusCode})";
            isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          errorMessage = "Terjadi kesalahan koneksi: $e";
          isLoading = false;
        });
      }
    }
  }

  Future<void> _fetchAndShowInvoice(
    BuildContext context,
    dynamic orderData,
  ) async {
    final authProv = context.read<AuthProvider>();
    final String? outletId = authProv.outletId;
    final String? tenantId =
        orderData['tenantId'] ?? orderData['tenant']?['Id'];
    final String? orderId = orderData['id']?.toString();

    if (outletId == null || orderId == null || outletId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Data tidak lengkap untuk memuat invoice'),
        ),
      );
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final responses = await Future.wait([
        authProv.authenticatedGet('/api/outlets/$outletId'),
        authProv.authenticatedGet('/api/order-items?orderId=$orderId'),
        authProv.authenticatedGet('/api/tenants/id/$tenantId'),
      ]);

      if (mounted) Navigator.pop(context);

      final outletResponse = responses[0];
      final itemsResponse = responses[1];
      final tenantResponse = responses[2];

      if (outletResponse.statusCode == 200 && itemsResponse.statusCode == 200) {
        final Map<String, dynamic> outletJson = json.decode(
          outletResponse.body,
        );
        final outletData = outletJson['data'] ?? {};

        final Map<String, dynamic> itemsJson = json.decode(itemsResponse.body);
        List<dynamic> rawOrderItems = [];
        if (itemsJson['data'] is List) {
          rawOrderItems = itemsJson['data'];
        } else if (itemsJson['data'] != null &&
            itemsJson['data']['data'] is List) {
          rawOrderItems = itemsJson['data']['data'];
        }

        List<dynamic> orderItems =
            rawOrderItems.map((item) {
              Map<String, dynamic> mappedItem = Map<String, dynamic>.from(item);

              if (mappedItem['product'] == null &&
                  mappedItem['productName'] != null) {
                mappedItem['nama'] = mappedItem['productName'];
              }

              if (mappedItem['quantity'] == null) {
                mappedItem['quantity'] = mappedItem['qty'] ?? 1;
              }

              if (mappedItem['hargaSatuan'] == null) {
                mappedItem['hargaSatuan'] = mappedItem['price'] ?? 0;
              }

              if (mappedItem['total'] == null) {
                final int q =
                    int.tryParse(mappedItem['quantity'].toString()) ?? 1;
                final double p =
                    double.tryParse(mappedItem['hargaSatuan'].toString()) ?? 0;
                mappedItem['total'] = mappedItem['subtotal'] ?? (q * p);
              }
              return mappedItem;
            }).toList();

        Map<String, dynamic> structuredOrderData = {
          ...orderData,
          'subtotal': orderData['subtotal'] ?? 0,
          'jumlahDiskon':
              orderData['jumlahDiskon'] ?? orderData['discount'] ?? 0,
          'jumlahPajak': orderData['jumlahPajak'] ?? orderData['tax'] ?? 0,
          'total': orderData['total'] ?? 0,
          'bayar':
              orderData['bayar'] ??
              orderData['tunai'] ??
              orderData['total'] ??
              0,
          'kembali': orderData['kembali'] ?? orderData['kembalian'] ?? 0,

          'customerName':
              orderData['nama'] ?? orderData['customerName'] ?? 'Guest',
          'cashierName':
              orderData['cashier'] is Map
                  ? (orderData['cashier']['name'] ??
                      orderData['cashier']['nama'] ??
                      '-')
                  : (orderData['cashierName'] ?? orderData['namaKasir'] ?? '-'),
          'orderNumber':
              orderData['orderNumber'] ?? orderData['invoiceNumber'] ?? '-',
          'nomorAntrian': orderData['nomorAntrian'] ?? '-',
        };

        Map<String, dynamic> tenantSettings = {};
        if (tenantResponse.statusCode == 200) {
          final Map<String, dynamic> tenantJson = json.decode(
            tenantResponse.body,
          );
          tenantSettings = tenantJson['data']?['settings'] ?? {};
        }

        if (mounted) {
          showDialog(
            context: context,
            builder:
                (context) => InvoiceModal(
                  orderData: structuredOrderData,
                  outletData: outletData,
                  orderItems: orderItems,
                  tenantSettings: tenantSettings,
                ),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Gagal memuat detail transaksi')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Terjadi kesalahan koneksi: $e')),
        );
      }
    }
  }

  void _filterSearch(String query) {
    setState(() {
      if (query.isEmpty) {
        filteredData = List.from(transactionData);
      } else {
        filteredData =
            transactionData.where((item) {
              final invoice =
                  item['orderNumber']?.toString().toLowerCase() ?? '';
              final searchLower = query.toLowerCase();
              return invoice.contains(searchLower);
            }).toList();
      }
    });
  }

  String formatCurrency(dynamic amount) {
    if (amount == null) return "Rp 0";
    final double value = double.tryParse(amount.toString()) ?? 0;
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(value);
  }

  String formatDate(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '-';
    try {
      DateTime dt = DateTime.parse(dateStr).toLocal();
      return DateFormat('d MMM yyyy, HH:mm', 'id_ID').format(dt);
    } catch (e) {
      return dateStr;
    }
  }

  String truncateInvoice(String text) {
    if (text.length <= 15) return text;
    return '${text.substring(0, 15)}...';
  }

  @override
  Widget build(BuildContext context) {
    double screenWidth = MediaQuery.of(context).size.width;
    bool isMobile = screenWidth < 600;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: const CustomAppBar(activeMenu: "Riwayat"),
      body: RefreshIndicator(
        onRefresh: () => fetchTransactions(page: 1),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24.0),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: Colors.grey.shade200),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.only(left: 16, top: 20, bottom: 8),
                  child: Text(
                    "Riwayat Transaksi",
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
                _buildFilters(isMobile, screenWidth),
                if (isLoading)
                  const Padding(
                    padding: EdgeInsets.all(60.0),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.all(60.0),
                    child: Center(
                      child: Column(
                        children: [
                          Text(
                            errorMessage!,
                            style: const TextStyle(color: Colors.red),
                          ),
                          const SizedBox(height: 12),
                          TextButton(
                            onPressed:
                                () => fetchTransactions(page: currentPage),
                            child: const Text("Coba Lagi"),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Column(children: [_buildTable(context), _buildPagination()]),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  OutlineInputBorder _filterBorder() => OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: BorderSide(color: Colors.grey.shade200),
  );

  Widget _buildFilters(bool isMobile, double screenWidth) {
    final dayMonth = DateFormat('d MMM yyyy', 'id_ID');
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _buildSearchField(isMobile, screenWidth),
          if (_capsters.isNotEmpty)
            SizedBox(
              width: 200,
              height: 40,
              child: DropdownButtonFormField<String?>(
                initialValue: _capsterFilter,
                isExpanded: true,
                isDense: true,
                style: const TextStyle(fontSize: 14, color: Colors.black87),
                decoration: InputDecoration(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: _filterBorder(),
                  enabledBorder: _filterBorder(),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text("Semua Capster"),
                  ),
                  ..._capsters.map(
                    (c) => DropdownMenuItem<String?>(
                      value: c['id'].toString(),
                      child: Text(
                        c['nama'] ?? '-',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                onChanged: (value) {
                  setState(() => _capsterFilter = value);
                  fetchTransactions(page: 1);
                },
              ),
            ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 40,
                child: OutlinedButton.icon(
                  onPressed: _pickPeriod,
                  icon: const Icon(Icons.date_range, size: 18),
                  label: Text(
                    _period == null
                        ? "Semua Tanggal"
                        : "${dayMonth.format(_period!.start)} – ${dayMonth.format(_period!.end)}",
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.black87,
                    side: BorderSide(color: Colors.grey.shade300),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
              if (_period != null)
                IconButton(
                  tooltip: "Hapus periode",
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () {
                    setState(() => _period = null);
                    fetchTransactions(page: 1);
                  },
                ),
            ],
          ),
          if (!isLoading && errorMessage == null)
            Text(
              "$_total transaksi",
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.black54,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSearchField(bool isMobile, double screenWidth) {
    return SizedBox(
      width: isMobile ? screenWidth - 80 : 400,
      height: 40,
      child: TextField(
        controller: _searchController,
        onChanged: _filterSearch,
        decoration: InputDecoration(
          hintText: "Cari nomor invoice...",
          hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14),
          prefixIcon: Icon(Icons.search, color: Colors.grey.shade400, size: 20),
          suffixIcon:
              _searchController.text.isNotEmpty
                  ? IconButton(
                    icon: const Icon(Icons.clear, size: 16),
                    onPressed: () {
                      _searchController.clear();
                      _filterSearch('');
                    },
                  )
                  : null,
          contentPadding: EdgeInsets.zero,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: Colors.grey.shade200),
          ),
        ),
      ),
    );
  }

  Widget _buildTable(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Halaman ini tidak memuat setting tenant; transaksi mode barbershop selalu punya capster.
        final showCapster = filteredData.any(
          (d) => (d['capsters'] as List?)?.isNotEmpty ?? false,
        );
        double minTableWidth = showCapster ? 1100 : 950;
        double tableWidth =
            constraints.maxWidth.isFinite &&
                    constraints.maxWidth > minTableWidth
                ? constraints.maxWidth
                : minTableWidth;

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: tableWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 14,
                      horizontal: 16,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        _buildFlexTextCell("No. Invoice", 3, true),
                        _buildFlexTextCell("Tanggal", 2, true),
                        if (showCapster) _buildFlexTextCell("Capster", 2, true),
                        _buildFlexTextCell("Item", 1, true),
                        _buildFlexTextCell("Subtotal", 2, true),
                        _buildFlexTextCell("Diskon", 1, true),
                        _buildFlexTextCell("Pajak", 2, true),
                        _buildFlexTextCell("Total", 2, true),
                        _buildFlexTextCell("Pembayaran", 2, true),
                        _buildFlexTextCell("Aksi", 1, true),
                      ],
                    ),
                  ),
                ),
                if (filteredData.isEmpty)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20.0),
                      child: Text("Data tidak ditemukan"),
                    ),
                  )
                else
                  ...filteredData.map((data) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 32,
                      ),
                      child: Row(
                        children: [
                          _buildFlexTextCell(
                            truncateInvoice(data['orderNumber'] ?? '-'),
                            3,
                            false,
                          ),
                          _buildFlexTextCell(
                            formatDate(data['createdAt']),
                            2,
                            false,
                          ),
                          if (showCapster)
                            _buildFlexTextCell(
                              capsterNames(data['capsters']),
                              2,
                              false,
                            ),
                          _buildFlexTextCell(
                            "${data['itemCount'] ?? 0} Items",
                            1,
                            false,
                          ),
                          _buildFlexTextCell(
                            formatCurrency(data['subtotal']),
                            2,
                            false,
                          ),
                          _buildFlexTextCell(
                            formatCurrency(data['jumlahDiskon']),
                            1,
                            false,
                          ),
                          _buildFlexTextCell(
                            formatCurrency(data['jumlahPajak']),
                            2,
                            false,
                          ),
                          _buildFlexTextCell(
                            formatCurrency(data['total']),
                            2,
                            false,
                          ),
                          _buildPaymentBadge(
                            data['paymentMethod']?['nama'] ?? '-',
                          ),
                          _buildActionCell(context, data),
                        ],
                      ),
                    );
                  }).toList(),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPaymentBadge(String label) {
    return Expanded(
      flex: 2,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionCell(BuildContext context, dynamic data) {
    return Expanded(
      flex: 1,
      child: Align(
        alignment: Alignment.centerLeft,
        child: InkWell(
          onTap: () => _fetchAndShowInvoice(context, data),
          borderRadius: BorderRadius.circular(4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade300),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Icon(
              Icons.visibility_outlined,
              size: 18,
              color: Colors.grey.shade600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFlexTextCell(String text, int flex, bool isHeader) {
    return Expanded(
      flex: flex,
      child: Text(
        text,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: isHeader ? 13 : 12,
          fontWeight: isHeader ? FontWeight.w800 : FontWeight.w600,
          color: isHeader ? Colors.black87 : Colors.black54,
        ),
      ),
    );
  }

  Widget _buildPagination() {
    if (totalPages <= 1) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 24.0, bottom: 16.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed:
                currentPage > 1
                    ? () => fetchTransactions(page: currentPage - 1)
                    : null,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Text(
              "Page $currentPage of $totalPages",
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed:
                currentPage < totalPages
                    ? () => fetchTransactions(page: currentPage + 1)
                    : null,
          ),
        ],
      ),
    );
  }
}
