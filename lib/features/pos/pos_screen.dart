import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../main.dart';
import '../../core/localization/app_strings.dart';

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});
  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final _db = FirebaseFirestore.instance;
  final List<Map<String, dynamic>> _cart = [];
  String _search = '';
  String _category = 'all';
  bool _placing = false;

  double get _subtotal => _cart.fold(0, (s, i) => s + i['price'] * i['qty']);
  double get _total => _subtotal;

  void _addToCart(Map<String, dynamic> product) {
    setState(() {
      final idx = _cart.indexWhere((i) => i['id'] == product['id']);
      if (idx >= 0) _cart[idx]['qty']++;
      else _cart.add({...product, 'qty': 1});
    });
  }

  void _removeFromCart(int idx) => setState(() {
    if (_cart[idx]['qty'] > 1) _cart[idx]['qty']--;
    else _cart.removeAt(idx);
  });

  Future<void> _placeOrder() async {
    if (_cart.isEmpty) return;
    setState(() => _placing = true);
    try {
      final orderId = 'POS${DateTime.now().millisecondsSinceEpoch}';
      final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      await _db.collection('orders').doc(orderId).set({
        'id': orderId,
        'items': _cart.map((i) => {'name': i['name'], 'price': i['price'], 'quantity': i['qty']}).toList(),
        'totalAmount': _total,
        // ✅ FIX — this used to save status as the STRING 'confirmed', but
        // every other part of the app (customer/delivery apps, and this
        // restaurant app's own kitchenStage→status mapping) treats
        // 'status' as an INT (see _stageToStatus above: confirmed = 1).
        // A string here meant this field could never match anything.
        'status': 1, // Confirmed
        'statusLabel': 'Confirmed',
        // ✅ FIX — kitchenStage (this restaurant app's own tracking field,
        // used by the Orders screen's status filter chips) was never set
        // at all, so POS orders had no status the restaurant UI could
        // filter/display them under.
        'kitchenStage': 'confirmed',
        'paymentMethod': 'Cash',
        'userName': 'Walk-in Customer',
        'source': 'POS',
        // ✅ FIX — this was the actual bug behind "POS orders don't show
        // up in the restaurant's own Orders screen": hotelId was never
        // set at all, and that screen filters strictly by
        // hotelId == this restaurant's uid.
        'hotelId': uid,
        'placedAt': FieldValue.serverTimestamp(),
      });

      // ── Payment record — powers the admin Online/Offline payments view ──
      try {
        await _db.collection('payments').add({
          'orderId': orderId,
          'amount': _total,
          'mode': 'offline',
          'method': 'Cash',
          'paymentId': null,
          'source': 'POS',
          'userName': 'Walk-in Customer',
          'status': 'success',
          // ✅ NEW — same fix as the order doc above: without hotelId, this
          // payment couldn't be filtered to this restaurant either.
          'hotelId': uid,
          'createdAt': FieldValue.serverTimestamp(),
        });
      } catch (_) {
        // Order already placed successfully — don't fail the sale over this.
      }
      setState(() => _cart.clear());
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context, 'order_placed_success')),
              backgroundColor: Color(0xFF27AE60), behavior: SnackBarBehavior.floating));
    } finally { if (mounted) setState(() => _placing = false); }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 800;
    if (isMobile) {
      // Stack the food grid over the billing panel — the side-by-side
      // layout needs ~660px minimum and overflows badly on a phone. The
      // billing panel no longer claims a fixed 40%-of-screen slice
      // (Expanded flex:2) — with only 1-2 items that left a big dead gap
      // between the cart rows and Subtotal/Total. It now hugs its own
      // content up to a cap and only scrolls internally once the cart
      // genuinely needs more room, handing the rest of the height back to
      // the food grid.
      return Column(children: [
        Expanded(child: _foodSection()),
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.55),
          child: Container(
            decoration: BoxDecoration(color: Colors.white,
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 12, offset: const Offset(0, -4))]),
            child: _billingSection(shrinkToFit: true),
          ),
        ),
      ]);
    }
    return Row(children: [
      Expanded(flex: 3, child: _foodSection()),
      Container(width: 320,
          decoration: BoxDecoration(color: Colors.white,
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 12, offset: const Offset(-4, 0))]),
          child: _billingSection()),
    ]);
  }

  Widget _foodSection() {
    return Column(children: [
      // Filter + Search
      Container(color: Colors.white, padding: const EdgeInsets.all(14),
          child: Row(children: [
            Expanded(flex: 2, child: TextField(
                onChanged: (v) => setState(() => _search = v),
                decoration: InputDecoration(
                    hintText: AppStrings.of(context, 'search_food'), hintStyle: const TextStyle(fontSize: 13),
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: Colors.grey.shade300))))),
            const SizedBox(width: 12),
            Expanded(flex: 3, child: StreamBuilder<QuerySnapshot>(
                stream: _db.collection('categories').snapshots(),
                builder: (_, snap) {
                  final allCat = {'id': 'all', 'name': 'All'};
                  final cats = [allCat, ...(snap.data?.docs ?? []).map((d) =>
                  {'id': d.id, 'name': (d.data() as Map)['name']?.toString() ?? ''})];
                  return SingleChildScrollView(scrollDirection: Axis.horizontal,
                      child: Row(children: cats.map((c) {
                        final isActive = _category == c['id'];
                        return GestureDetector(
                            onTap: () => setState(() => _category = c['id']!),
                            child: Container(
                                margin: const EdgeInsets.only(right: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                    color: isActive ? kOrange : Colors.grey.shade100,
                                    borderRadius: BorderRadius.circular(20)),
                                child: Text(c['name']!, style: TextStyle(
                                    color: isActive ? Colors.white : Colors.grey.shade700,
                                    fontSize: 12, fontWeight: FontWeight.w600))));
                      }).toList()));
                })),
          ])),
      // Food Grid
      Expanded(child: StreamBuilder<QuerySnapshot>(
          stream: _db.collection('products').where('isAvailable', isEqualTo: true).snapshots(),
          builder: (_, snap) {
            final uid = FirebaseAuth.instance.currentUser?.uid;
            var docs = snap.data?.docs ?? [];
            // Only this restaurant's own products (shared collection).
            docs = docs.where((d) => (d.data() as Map)['hotelId'] == uid).toList();
            if (_search.isNotEmpty) docs = docs.where((d) =>
                (d.data() as Map)['name'].toString().toLowerCase().contains(_search.toLowerCase())).toList();
            if (_category != 'all') docs = docs.where((d) =>
            (d.data() as Map)['category'] == _category).toList();

            if (docs.isEmpty) {
              return Center(
                child: Text(
                  _search.isNotEmpty || _category != 'all'
                      ? 'No foods found in this category'
                      : 'No foods available',
                  style: TextStyle(color: Colors.grey.shade500),
                ),
              );
            }
            return GridView.builder(
              padding: const EdgeInsets.all(14),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 160, childAspectRatio: 0.85,
                  crossAxisSpacing: 12, mainAxisSpacing: 12),
              itemCount: docs.length,
              itemBuilder: (_, i) {
                final data = docs[i].data() as Map<String, dynamic>;
                return GestureDetector(
                    onTap: () => _addToCart({...data, 'id': docs[i].id}),
                    child: Container(
                        decoration: BoxDecoration(color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8)]),
                        child: Column(children: [
                          Expanded(child: Container(
                              decoration: BoxDecoration(color: kOrangeLight,
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(12))),
                              child: const Center(child: Text('🍽️', style: TextStyle(fontSize: 36))))),
                          Padding(padding: const EdgeInsets.all(8), child: Column(children: [
                            Text(data['name'] ?? '', style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 12),
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 2),
                            Text('₹${data['price'] ?? 0}', style: const TextStyle(
                                color: kOrange, fontWeight: FontWeight.w800, fontSize: 13)),
                          ])),
                        ])));
              },
            );
          })),
    ]);
  }

  Widget _billingSection({bool shrinkToFit = false}) {
    return Column(mainAxisSize: shrinkToFit ? MainAxisSize.min : MainAxisSize.max, children: [
      Container(padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colors.grey.shade100))),
          child: const Row(children: [
            Icon(Icons.receipt_long_rounded, color: kOrange, size: 20),
            SizedBox(width: 8),
            Text('Billing Section', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          ])),
      // Cart items — on the desktop side panel this fills the whole
      // remaining height (Expanded, as before); on the mobile
      // shrink-to-fit panel it hugs its own content instead, so a
      // 1-2 item cart doesn't leave a big blank gap above the totals,
      // and only actually scrolls once there's more content than the
      // panel's own maxHeight cap allows.
      if (shrinkToFit)
        _cart.isEmpty
            ? Padding(padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('🛒', style: TextStyle(fontSize: 40)),
              const SizedBox(height: 8),
              Text('Cart is empty', style: TextStyle(color: Colors.grey.shade500)),
            ]))
            : Flexible(
            child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.all(12),
                itemCount: _cart.length,
                itemBuilder: (_, i) => _billingItem(i)))
      else
        Expanded(child: _cart.isEmpty
            ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Text('🛒', style: TextStyle(fontSize: 48)),
          const SizedBox(height: 8),
          Text('Cart is empty', style: TextStyle(color: Colors.grey.shade500)),
        ]))
            : ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: _cart.length,
            itemBuilder: (_, i) => _billingItem(i))),
      // Bill summary
      Container(padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.grey.shade100))),
          child: Column(children: [
            _billRow('Subtotal', '₹${_subtotal.toStringAsFixed(0)}'),
            const Divider(),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(AppStrings.of(context, 'total_pos'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text('₹${_total.toStringAsFixed(0)}', maxLines: 1, softWrap: false, style: const TextStyle(
                  color: kOrange, fontWeight: FontWeight.w900, fontSize: 20)),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: OutlinedButton(
                  onPressed: () => setState(() => _cart.clear()),
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red,
                      side: const BorderSide(color: Colors.red),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                  child: Text(AppStrings.of(context, 'clear')))),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: ElevatedButton(
                  onPressed: _placing || _cart.isEmpty ? null : _placeOrder,
                  style: ElevatedButton.styleFrom(backgroundColor: kOrange,
                      foregroundColor: Colors.white, elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                  child: _placing
                      ? const SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : Text(AppStrings.of(context, 'place_order'), style: const TextStyle(fontWeight: FontWeight.w700)))),
            ]),
          ])),
    ]);
  }

  Widget _billingItem(int i) => Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: Colors.grey.shade50,
          borderRadius: BorderRadius.circular(10)),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_cart[i]['name'] ?? '',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          Text('₹${_cart[i]['price']} × ${_cart[i]['qty']}',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
        ])),
        const SizedBox(width: 6),
        Text('₹${(_cart[i]['price'] * _cart[i]['qty']).toStringAsFixed(0)}',
            maxLines: 1, softWrap: false,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(width: 8),
        GestureDetector(onTap: () => _removeFromCart(i),
            child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.remove_circle_rounded, color: Colors.red, size: 20))),
      ]));

  Widget _billRow(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label, style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
        Text(value, maxLines: 1, softWrap: false,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
      ]));
}