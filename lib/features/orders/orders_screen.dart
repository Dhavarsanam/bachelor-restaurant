import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../main.dart';
import '../../core/localization/app_strings.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});
  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  final _db = FirebaseFirestore.instance;
  String _filter = 'all';
  String _search = '';
  final _searchCtrl = TextEditingController();

  static const _statuses = [
    ('all', 'All'), ('pending', 'Pending'), ('confirmed', 'Confirmed'),
    ('cooking', 'Cooking'), ('ready', 'Ready'), ('on_the_way', 'On The Way'),
    ('delivered', 'Delivered'), ('cancelled', 'Cancelled'),
  ];

  // ✅ NEW — the id ('all', 'pending', ...) stays fixed English (it's a
  // Firestore filter key), only the DISPLAY label gets translated.
  String _statusLabel(BuildContext context, String id) {
    final key = id == 'all' ? 'all_status' : id;
    return AppStrings.of(context, key);
  }

  static const _statusColors = {
    'pending': Color(0xFFF59E0B),
    'confirmed': Color(0xFF27AE60),
    'cooking': Color(0xFFFF6B2C),
    'ready': Color(0xFF2196F3),
    'on_the_way': Color(0xFF9C27B0),
    'delivered': Color(0xFF27AE60),
    'cancelled': Colors.red,
    'all': Color(0xFF6B7280),
  };

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 700;
    return Column(children: [
      // ── Filter Bar ──
      Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: isMobile
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _search = v),
            decoration: InputDecoration(
                hintText: AppStrings.of(context, 'search_by_order_id'),
                hintStyle: const TextStyle(fontSize: 13),
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: Colors.grey.shade300)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: kOrange))),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: _statuses.map((s) {
              final isActive = _filter == s.$1;
              return GestureDetector(
                  onTap: () => setState(() => _filter = s.$1),
                  child: Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                          color: isActive ? kOrange : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(20)),
                      child: Text(_statusLabel(context, s.$1), style: TextStyle(
                          color: isActive ? Colors.white : Colors.grey.shade700,
                          fontSize: 12, fontWeight: FontWeight.w600))));
            }).toList()),
          ),
        ])
            : Row(children: [
          Expanded(child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: _statuses.map((s) {
              final isActive = _filter == s.$1;
              return GestureDetector(
                  onTap: () => setState(() => _filter = s.$1),
                  child: Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                          color: isActive ? kOrange : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(20)),
                      child: Text(_statusLabel(context, s.$1), style: TextStyle(
                          color: isActive ? Colors.white : Colors.grey.shade700,
                          fontSize: 12, fontWeight: FontWeight.w600))));
            }).toList()),
          )),
          const SizedBox(width: 12),
          SizedBox(width: 220, child: TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _search = v),
            decoration: InputDecoration(
                hintText: AppStrings.of(context, 'search_by_order_id'),
                hintStyle: const TextStyle(fontSize: 13),
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: Colors.grey.shade300)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: kOrange))),
          )),
        ]),
      ),

      // ── Orders Table ──
      Expanded(child: StreamBuilder<QuerySnapshot>(
        // ✅ FIX — this used to query ALL orders with no restaurant filter,
        // so every restaurant using this app saw every other restaurant's
        // orders (customer names, phone numbers, addresses, revenue —
        // all of it). Now it only streams orders for THIS restaurant
        // (hotelId == this logged-in restaurant owner's uid), same as how
        // the customer and delivery apps already scope their own queries.
        // orderBy is left off here — combined with the where() above it
        // would need a Firestore composite index — so we sort client-side
        // instead, just below.
        stream: _db.collection('orders')
            .where('hotelId', isEqualTo: FirebaseAuth.instance.currentUser?.uid)
            .snapshots(),
        builder: (ctx, snap) {
          if (snap.connectionState == ConnectionState.waiting)
            return const Center(child: CircularProgressIndicator(color: kOrange));

          var orders = (snap.data?.docs ?? []).toList();
          orders.sort((a, b) {
            final at = (a.data() as Map)['placedAt'];
            final bt = (b.data() as Map)['placedAt'];
            final aStr = at?.toString() ?? '';
            final bStr = bt?.toString() ?? '';
            return bStr.compareTo(aStr); // newest first
          });

          // Filter — uses 'kitchenStage' (restaurant's own tracking field),
          // NOT 'status' (a shared int field the customer/delivery apps own).
          if (_filter != 'all') {
            orders = orders.where((d) =>
            _stageOf(d.data() as Map) == _filter).toList();
          }
          if (_search.isNotEmpty) {
            orders = orders.where((d) =>
                d.id.toLowerCase().contains(_search.toLowerCase())).toList();
          }

          if (orders.isEmpty) return Center(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Text('📦', style: TextStyle(fontSize: 48)),
                const SizedBox(height: 12),
                Text('No orders found', style: TextStyle(color: Colors.grey.shade500, fontSize: 16)),
              ]));

          if (isMobile) {
            return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: orders.length,
                itemBuilder: (_, i) {
                  final data = orders[i].data() as Map<String, dynamic>;
                  final status = _stageOf(data);
                  final color = _statusColors[status] ?? Colors.grey;
                  final amount = (data['totalAmount'] ?? data['total'] ?? 0).toDouble();

                  DateTime? dt;
                  final placedAt = data['placedAt'];
                  if (placedAt is Timestamp) dt = placedAt.toDate();
                  else if (placedAt != null) dt = DateTime.tryParse(placedAt.toString());

                  return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8)]),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(orders[i].id.substring(0, 10),
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: kOrange))),
                          Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20)),
                              child: Text(status.replaceAll('_', ' ').toUpperCase(),
                                  style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700))),
                        ]),
                        const SizedBox(height: 6),
                        Text(data['userName'] ?? data['customerName'] ?? 'Customer',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        if ((data['userPhone'] ?? data['customerPhone'] ?? '').toString().isNotEmpty)
                          GestureDetector(
                            onTap: () => _callNumber((data['userPhone'] ?? data['customerPhone']).toString()),
                            child: Row(children: [
                              Icon(Icons.phone_rounded, size: 12, color: Colors.grey.shade500),
                              const SizedBox(width: 4),
                              Text((data['userPhone'] ?? data['customerPhone']).toString(),
                                  style: const TextStyle(fontSize: 12, color: kOrange, fontWeight: FontWeight.w600)),
                            ]),
                          ),
                        if ((data['userPhone'] ?? data['customerPhone'] ?? '').toString().isNotEmpty)
                          const SizedBox(height: 2),
                        Text(dt != null ? DateFormat('dd MMM yyyy, hh:mm a').format(dt) : '-',
                            style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                        const SizedBox(height: 6),
                        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          Text('₹${amount.toStringAsFixed(0)}',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                          Row(children: [
                            IconButton(icon: const Icon(Icons.visibility_rounded, size: 18),
                                color: Colors.grey.shade600,
                                onPressed: () => _showOrderDetail(data, orders[i].id)),
                            if (status == 'pending')
                              IconButton(icon: const Icon(Icons.check_circle_rounded, size: 18),
                                  color: const Color(0xFF27AE60),
                                  onPressed: () => _updateStatus(orders[i].id, 'confirmed')),
                          ]),
                        ]),
                      ]));
                });
          }

          return SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Container(
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 10, offset: const Offset(0, 4))]),
                child: Column(children: [
                  // Header
                  Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      decoration: BoxDecoration(
                          color: Colors.grey.shade50,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(16))),
                      child: const Row(children: [
                        SizedBox(width: 40, child: Text('#', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF6B7280)))),
                        Expanded(flex: 2, child: Text('Order ID', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF6B7280)))),
                        Expanded(flex: 2, child: Text('Customer', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF6B7280)))),
                        Expanded(flex: 2, child: Text('Date', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF6B7280)))),
                        Expanded(flex: 1, child: Text('Amount', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF6B7280)))),
                        Expanded(flex: 2, child: Text('Status', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF6B7280)))),
                        SizedBox(width: 60, child: Text('Actions', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF6B7280)))),
                      ])),
                  // Rows
                  ...orders.asMap().entries.map((e) {
                    final i = e.key;
                    final data = e.value.data() as Map<String, dynamic>;
                    final status = _stageOf(data);
                    final color = _statusColors[status] ?? Colors.grey;
                    final amount = (data['totalAmount'] ?? data['total'] ?? 0).toDouble();

                    DateTime? dt;
                    final placedAt = data['placedAt'];
                    if (placedAt is Timestamp) dt = placedAt.toDate();
                    else if (placedAt != null) dt = DateTime.tryParse(placedAt.toString());

                    return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                        decoration: BoxDecoration(
                            border: Border(top: BorderSide(color: Colors.grey.shade100))),
                        child: Row(children: [
                          SizedBox(width: 40, child: Text('${i + 1}',
                              style: TextStyle(color: Colors.grey.shade500, fontSize: 13))),
                          Expanded(flex: 2, child: Text(e.value.id.substring(0, 10),
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: kOrange))),
                          Expanded(flex: 2, child: Text(data['userName'] ?? data['customerName'] ?? 'Customer',
                              style: const TextStyle(fontSize: 13))),
                          Expanded(flex: 2, child: Text(
                              dt != null ? DateFormat('dd MMM yyyy\nhh:mm a').format(dt) : '-',
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade600))),
                          Expanded(flex: 1, child: Text('₹${amount.toStringAsFixed(0)}',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                          Expanded(flex: 2, child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20)),
                              child: Text(status.replaceAll('_', ' ').toUpperCase(),
                                  style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)))),
                          SizedBox(width: 60, child: Row(children: [
                            IconButton(icon: const Icon(Icons.visibility_rounded, size: 18),
                                color: Colors.grey.shade600,
                                onPressed: () => _showOrderDetail(data, e.value.id)),
                            if (status == 'pending')
                              IconButton(icon: const Icon(Icons.check_circle_rounded, size: 18),
                                  color: const Color(0xFF27AE60),
                                  onPressed: () => _updateStatus(e.value.id, 'confirmed')),
                          ])),
                        ]));
                  }),
                ]),
              ));
        },
      )),
    ]);
  }

  // Maps this restaurant's kitchen-workflow stage to the shared int 'status'
  // that the customer app and delivery app both read (OrderStatus enum:
  // 0 placed, 1 confirmed, 2 preparing, 3 outForDelivery, 4 delivered, 5 cancelled).
  // Writing a plain string into 'status' (the old behaviour) broke the
  // customer app's Order.fromFirestore() parsing — that was why edits made
  // here never showed up on the user side.
  static const _stageToStatus = {
    'pending':    (0, 'Order Placed'),
    'confirmed':  (1, 'Confirmed'),
    'cooking':    (2, 'Preparing'),
    'ready':      (2, 'Preparing'),
    'on_the_way': (3, 'Out for Delivery'),
    'delivered':  (4, 'Delivered'),
    'cancelled':  (5, 'Cancelled'),
  };

  // Restaurant controls pending→confirmed→cooking→ready via kitchenStage.
  // Everything after that (on_the_way, delivered, cancelled) is driven by
  // the delivery app / customer app through the shared int 'status' field —
  // so derive those from 'status' instead of an unset kitchenStage.
  String _stageOf(Map data) {
    final statusInt = data['status'];
    if (statusInt == 5) return 'cancelled';
    if (statusInt == 4) return 'delivered';
    if (statusInt == 3) return 'on_the_way';
    final stage = (data['kitchenStage'] ?? '').toString();
    return stage.isNotEmpty ? stage : 'pending';
  }

  Future<void> _updateStatus(String id, String kitchenStage) async {
    final mapped = _stageToStatus[kitchenStage] ?? (0, 'Order Placed');
    await _db.collection('orders').doc(id).update({
      'kitchenStage': kitchenStage,       // restaurant's own filter/badge field
      'status': mapped.$1,                // int — customer & delivery apps read this
      'statusLabel': mapped.$2,           // matches OrderStatusExt.label exactly
    });
  }

  void _showOrderDetail(Map<String, dynamic> data, String id) {
    final items = (data['items'] as List?) ?? [];
    showDialog(context: context, builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(children: [
        const Icon(Icons.receipt_long_rounded, color: kOrange),
        const SizedBox(width: 8),
        Text('Order #${id.substring(0, 10)}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      ]),
      content: SizedBox(width: MediaQuery.of(context).size.width < 450
          ? MediaQuery.of(context).size.width * 0.8 : 400,
          child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                _detailRow('Customer', data['userName'] ?? data['customerName'] ?? 'N/A'),
                // ✅ NEW — the customer's contact number. The customer app
                // writes `userPhone` on every order; it was never shown here,
                // so the restaurant had no way to call the customer about
                // their order.
                Builder(builder: (_) {
                  final phone = (data['userPhone'] ?? data['customerPhone'] ?? '').toString();
                  return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(width: 80, child: Text('Contact:', style: TextStyle(
                        color: Colors.grey.shade600, fontSize: 13, fontWeight: FontWeight.w500))),
                    Expanded(child: Text(phone.isNotEmpty ? phone : 'Not available',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                    if (phone.isNotEmpty)
                      GestureDetector(
                        onTap: () => _callNumber(phone),
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(color: kOrangeLight, borderRadius: BorderRadius.circular(8)),
                          child: const Icon(Icons.call_rounded, size: 14, color: kOrange),
                        ),
                      ),
                  ]);
                }),
                _detailRow('Address', data['address'] ?? 'N/A'),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => _openMap(data['address'] ?? '',
                        lat: (data['deliveryLat'] as num?)?.toDouble(),
                        lng: (data['deliveryLng'] as num?)?.toDouble()),
                    icon: const Icon(Icons.directions_rounded, color: kOrange, size: 16),
                    label: Text(AppStrings.of(context, 'get_directions'), style: const TextStyle(color: kOrange, fontSize: 12, fontWeight: FontWeight.w700)),
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 0)),
                  ),
                ),
                _detailRow('Payment', data['paymentMethod'] ?? 'N/A'),
                _detailRow('Status', _stageOf(data)),
                if (data['assignedPartnerName'] != null && data['assignedPartnerName'].toString().isNotEmpty)
                  _detailRow('Delivery Partner',
                      '${data['assignedPartnerName']}${data['assignedPartnerPhone'] != null && data['assignedPartnerPhone'].toString().isNotEmpty ? ' · ${data['assignedPartnerPhone']}' : ''}'),
                if (data['estimatedDeliveryTime'] != null)
                  _detailRow('Expected By', _formatIsoTime(data['estimatedDeliveryTime'])),
                if (data['deliveredAt'] != null)
                  _detailRow('Delivered At', _formatTimestamp(data['deliveredAt'])),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    SizedBox(width: 80, child: Text('Received:', style: TextStyle(
                        color: Colors.grey.shade600, fontSize: 13, fontWeight: FontWeight.w500))),
                    Icon(
                      data['customerConfirmed'] == true ? Icons.check_circle_rounded : Icons.hourglass_empty_rounded,
                      size: 15,
                      color: data['customerConfirmed'] == true ? const Color(0xFF27AE60) : Colors.grey,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      data['customerConfirmed'] == true ? 'Confirmed by customer' : 'Not confirmed yet',
                      style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600,
                        color: data['customerConfirmed'] == true ? const Color(0xFF27AE60) : Colors.grey.shade600,
                      ),
                    ),
                  ]),
                ),
                const Divider(),
                const Text('Items:', style: TextStyle(fontWeight: FontWeight.w700)),
                ...items.map((item) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Expanded(child: Text(item['name'] ?? '', style: const TextStyle(fontSize: 13))),
                      Text('x${item['quantity'] ?? 1}', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                      const SizedBox(width: 8),
                      Text('₹${item['price'] ?? 0}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    ]))),
                const Divider(),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  const Text('Total', style: TextStyle(fontWeight: FontWeight.w800)),
                  Text('₹${(data['totalAmount'] ?? data['total'] ?? 0).toString()}',
                      style: const TextStyle(fontWeight: FontWeight.w900, color: kOrange, fontSize: 16)),
                ]),
              ])),
      actions: [
        if ((data['kitchenStage'] ?? 'pending') == 'confirmed')
          ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: kOrange, foregroundColor: Colors.white),
              onPressed: () { Navigator.pop(ctx); _updateStatus(id, 'cooking'); },
              child: Text(AppStrings.of(context, 'mark_cooking'))),
        if ((data['kitchenStage'] ?? '') == 'cooking')
          ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2196F3), foregroundColor: Colors.white),
              onPressed: () { Navigator.pop(ctx); _updateStatus(id, 'ready'); },
              child: Text(AppStrings.of(context, 'mark_ready'))),
        TextButton(onPressed: () => Navigator.pop(ctx),
            child: const Text('Close', style: TextStyle(color: Colors.grey))),
      ],
    ));
  }

  Future<void> _callNumber(String phone) async {
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  // OpenStreetMap-only — no Google Maps anywhere in this app. With a pin,
  // OSM's own directions page (OSRM routing) opens; without one, falls back
  // to an OSM search for the address text.
  Future<void> _openMap(String address, {double? lat, double? lng}) async {
    final uri = (lat != null && lng != null)
        ? Uri.parse('https://www.openstreetmap.org/directions?from=&to=$lat%2C$lng')
        : Uri.parse('https://www.openstreetmap.org/search?query=${Uri.encodeComponent(address)}');
    if (await canLaunchUrl(uri)) await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Widget _detailRow(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 80, child: Text('$label:', style: TextStyle(
            color: Colors.grey.shade600, fontSize: 13, fontWeight: FontWeight.w500))),
        Expanded(child: Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
      ]));

  String _formatIsoTime(dynamic iso) {
    final dt = DateTime.tryParse(iso.toString());
    if (dt == null) return 'N/A';
    final h = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final m = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '$h:$m $ampm';
  }

  String _formatTimestamp(dynamic ts) {
    if (ts is Timestamp) {
      final dt = ts.toDate();
      final h = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
      final m = dt.minute.toString().padLeft(2, '0');
      final ampm = dt.hour >= 12 ? 'PM' : 'AM';
      return '$h:$m $ampm';
    }
    return 'N/A';
  }
}