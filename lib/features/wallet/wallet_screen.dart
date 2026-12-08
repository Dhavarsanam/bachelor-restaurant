import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import '../../main.dart';
import '../../core/localization/app_strings.dart';

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});
  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;
  final _db = FirebaseFirestore.instance;
  String get uid => FirebaseAuth.instance.currentUser?.uid ?? '';
  double _cashInHand = 0, _withdrawable = 0, _pending = 0, _totalWithdrawn = 0, _totalEarning = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 3, vsync: this);
    _loadWallet();
  }

  @override
  void dispose() { _tab.dispose(); super.dispose(); }

  Future<void> _loadWallet() async {
    final snap = await _db.collection('hotels').doc(uid).get();
    final d = snap.data() ?? {};
    // ✅ FIX — two bugs here:
    // 1) No hotelId filter meant this summed EVERY restaurant's delivered
    //    orders into THIS restaurant's wallet (every restaurant saw the
    //    whole platform's revenue as their own).
    // 2) 'status' is a shared int field (see order_service.dart's
    //    OrderStatus enum — delivered = index 4), not the string
    //    'delivered' this used to compare against, so the old filter
    //    silently matched zero orders regardless of restaurant.
    final ordersSnap = await _db.collection('orders')
        .where('hotelId', isEqualTo: uid).get();
    double total = 0;
    for (final o in ordersSnap.docs) {
      final data = o.data();
      // ✅ FIX — this only counted status==4 (delivered via the delivery-
      // partner flow). POS orders are walk-in, cash-in-hand sales handed
      // over immediately at the counter — they never go through that
      // flow, so they never reached status 4 and never counted as
      // earnings here at all. Now any POS-sourced order counts too.
      final isDelivered = data['status'] == 4; // OrderStatus.delivered
      final isPosSale = data['source'] == 'POS';
      if (isDelivered || isPosSale) {
        total += (data['totalAmount'] ?? 0).toDouble();
      }
    }
    setState(() {
      _cashInHand    = (d['cashInHand'] ?? 0).toDouble();
      _withdrawable  = total * 0.9; // After 10% commission
      _totalEarning  = total;
      _loading       = false;
    });
  }

  void _showWithdrawDialog() {
    final amtCtrl = TextEditingController();
    showDialog(context: context, builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(AppStrings.of(context, 'request_withdrawal'), style: const TextStyle(fontWeight: FontWeight.w800)),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Available: ₹${_withdrawable.toStringAsFixed(2)}',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
        const SizedBox(height: 12),
        TextField(controller: amtCtrl, keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: 'Amount',
                prefixText: '₹ ',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: Colors.grey.shade300)))),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
        ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: kOrange, foregroundColor: Colors.white),
            onPressed: () async {
              final amt = double.tryParse(amtCtrl.text) ?? 0;
              if (amt <= 0 || amt > _withdrawable) return;
              await _db.collection('wallet_transactions').add({
                'restaurantId': uid,
                'amount': amt,
                'type': 'Withdraw Request',
                'status': 'pending',
                'method': 'Bank Transfer',
                'createdAt': FieldValue.serverTimestamp(),
              });
              if (ctx.mounted) Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(AppStrings.of(context, 'withdrawal_requested')),
                  backgroundColor: const Color(0xFF27AE60)));
            },
            child: Text(AppStrings.of(context, 'request'))),
      ],
    ));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator(color: kOrange));
    // Two logical groups, so mobile wrapping keeps them visually together
    // instead of interleaving a "position" card with an "activity" card in
    // the same row.
    final positionCards = <Widget>[
      _walletCard(AppStrings.of(context, 'cash_in_hand_r'), _cashInHand, '💵', const Color(0xFFFFF9C4), const Color(0xFFF59E0B)),
      _walletCard(AppStrings.of(context, 'withdrawable_balance'), _withdrawable, '💳', const Color(0xFFE8F5E9), const Color(0xFF27AE60)),
      _walletCard(AppStrings.of(context, 'balance_unadjusted'), _withdrawable - _pending, '🏦', const Color(0xFFE3F2FD), const Color(0xFF2196F3)),
    ];
    final activityCards = <Widget>[
      _walletCard('Pending Withdraw', _pending, '⏳', const Color(0xFFFFF0EB), kOrange),
      _walletCard('Total Withdrawn', _totalWithdrawn, '✅', const Color(0xFFE8F5E9), const Color(0xFF27AE60)),
      _walletCard('Total Earning', _totalEarning, '💰', const Color(0xFFE3F2FD), const Color(0xFF2196F3)),
    ];
    return Column(children: [
      // ── Summary Cards ──
      Container(color: Colors.white, padding: const EdgeInsets.all(16),
          child: Column(children: [
            _cardGrid(positionCards),
            const SizedBox(height: 12),
            _cardGrid(activityCards),
            const SizedBox(height: 14),
            SizedBox(width: double.infinity, child: ElevatedButton.icon(
                onPressed: _showWithdrawDialog,
                icon: const Icon(Icons.account_balance_rounded, size: 16),
                label: Text(AppStrings.of(context, 'request_withdraw')),
                style: ElevatedButton.styleFrom(backgroundColor: kOrange,
                    foregroundColor: Colors.white, elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))))),
          ])),

      // ── Tabs ──
      Container(color: Colors.white,
          child: TabBar(controller: _tab, indicatorColor: kOrange,
              labelColor: kOrange, unselectedLabelColor: Colors.grey,
              isScrollable: true,
              labelPadding: const EdgeInsets.symmetric(horizontal: 16),
              labelStyle: const TextStyle(fontWeight: FontWeight.w700),
              tabs: const [
                Tab(text: 'Withdraw Request'),
                Tab(text: 'Payment History'),
                Tab(text: 'Next Payouts'),
              ])),

      Expanded(child: TabBarView(controller: _tab, children: [
        _TransactionList(type: 'Withdraw Request'),
        _TransactionList(type: 'Payment'),
        _NextPayouts(),
      ])),
    ]);
  }

  // Never fewer than 2 columns on a real phone — each card's amount already
  // shrinks via FittedBox and the label already wraps at 2 lines with
  // ellipsis, so 2-per-row stays readable even on a 320px-wide screen.
  // 3-per-row only once there's genuinely tablet-width room.
  Widget _cardGrid(List<Widget> cards) => LayoutBuilder(builder: (ctx, c) {
    const gap = 12.0;
    final perRow = c.maxWidth >= 720 ? 3 : 2;
    final w = (c.maxWidth - gap * (perRow - 1)) / perRow;
    return Wrap(spacing: gap, runSpacing: gap,
        children: cards.map((card) => SizedBox(width: w, child: card)).toList());
  });

  Widget _walletCard(String label, double amount, String emoji, Color bg, Color color) =>
      Container(padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            Text(emoji, style: const TextStyle(fontSize: 26)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                  child: Text('₹${amount.toStringAsFixed(2)}',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: color))),
              Text(label, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
            ])),
          ]));
}

class _TransactionList extends StatelessWidget {
  final String type;
  const _TransactionList({required this.type});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final isMobile = MediaQuery.of(context).size.width < 700;
    return StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection('wallet_transactions')
            .where('restaurantId', isEqualTo: uid).snapshots(),
        builder: (ctx, snap) {
          var docs = snap.data?.docs ?? [];
          if (type != 'Payment') {
            docs = docs.where((d) => (d.data() as Map)['type'] == type).toList();
          }
          if (docs.isEmpty) return Center(child: Text(AppStrings.of(context, 'no_transactions'),
              style: TextStyle(color: Colors.grey.shade500)));

          if (isMobile) {
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: docs.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final data = docs[i].data() as Map<String, dynamic>;
                final status = data['status'] ?? 'pending';
                final isApproved = status == 'approved';
                DateTime? dt;
                if (data['createdAt'] is Timestamp) dt = (data['createdAt'] as Timestamp).toDate();
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8)]),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text('₹${(data['amount'] ?? 0).toString()}',
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                      Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                              color: isApproved ? const Color(0xFFE8F5E9) : const Color(0xFFFFF3E0),
                              borderRadius: BorderRadius.circular(8)),
                          child: Text(status.toString().toUpperCase(),
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700,
                                  color: isApproved ? const Color(0xFF27AE60) : const Color(0xFFF59E0B)))),
                    ]),
                    const SizedBox(height: 8),
                    Text(data['method'] ?? 'Bank Transfer',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(
                        '${data['type'] ?? ''} • ${dt != null ? DateFormat('dd MMM yyyy, hh:mm a').format(dt) : '-'}',
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600)),
                  ]),
                );
              },
            );
          }

          return SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Container(
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)]),
                  child: Column(children: [
                    Container(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        decoration: BoxDecoration(color: Colors.grey.shade50,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(14))),
                        child: const Row(children: [
                          SizedBox(width: 40, child: Text('SI', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                          Expanded(child: Text('Amount', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                          Expanded(flex: 2, child: Text('Request Time', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                          Expanded(flex: 2, child: Text('Method', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                          Expanded(flex: 2, child: Text('Type', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                          Expanded(child: Text('Status', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                        ])),
                    ...docs.asMap().entries.map((e) {
                      final data = e.value.data() as Map<String, dynamic>;
                      final status = data['status'] ?? 'pending';
                      final isApproved = status == 'approved';
                      DateTime? dt;
                      if (data['createdAt'] is Timestamp) dt = (data['createdAt'] as Timestamp).toDate();
                      return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.grey.shade100))),
                          child: Row(children: [
                            SizedBox(width: 40, child: Text('${e.key + 1}',
                                style: TextStyle(color: Colors.grey.shade500))),
                            Expanded(child: Text('₹${(data['amount'] ?? 0).toString()}',
                                style: const TextStyle(fontWeight: FontWeight.w700))),
                            Expanded(flex: 2, child: Text(dt != null ? DateFormat('dd MMM yyyy hh:mm a').format(dt) : '-',
                                style: TextStyle(fontSize: 12, color: Colors.grey.shade600))),
                            Expanded(flex: 2, child: Text(data['method'] ?? 'Bank Transfer',
                                style: const TextStyle(fontSize: 13))),
                            Expanded(flex: 2, child: Text(data['type'] ?? '',
                                style: TextStyle(fontSize: 12, color: Colors.grey.shade600))),
                            Expanded(child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                    color: isApproved ? const Color(0xFFE8F5E9) : const Color(0xFFFFF3E0),
                                    borderRadius: BorderRadius.circular(8)),
                                child: Text(status.toUpperCase(),
                                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700,
                                        color: isApproved ? const Color(0xFF27AE60) : const Color(0xFFF59E0B))))),
                          ]));
                    }),
                  ])));
        });
  }
}

// Upcoming payouts = withdrawal requests that have been raised but not yet
// paid out (status still 'pending' / 'approved'). Once an admin marks them
// 'paid' they drop off this list and show under Payment History instead.
class _NextPayouts extends StatelessWidget {
  const _NextPayouts();
  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('wallet_transactions')
          .where('restaurantId', isEqualTo: uid).snapshots(),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: kOrange));
        }
        final docs = (snap.data?.docs ?? []).where((d) {
          final data = d.data() as Map<String, dynamic>;
          final status = (data['status'] ?? 'pending').toString();
          return status == 'pending' || status == 'approved';
        }).toList()
          ..sort((a, b) {
            final at = (a.data() as Map)['createdAt'];
            final bt = (b.data() as Map)['createdAt'];
            final am = at is Timestamp ? at.millisecondsSinceEpoch : 0;
            final bm = bt is Timestamp ? bt.millisecondsSinceEpoch : 0;
            return am.compareTo(bm);
          });
        if (docs.isEmpty) {
          return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Text('💰', style: TextStyle(fontSize: 48)),
            const SizedBox(height: 12),
            Text('No upcoming payouts', style: TextStyle(color: Colors.grey.shade500, fontSize: 16)),
            const SizedBox(height: 4),
            Text('Withdrawal requests appear here until they are paid out',
                style: TextStyle(color: Colors.grey.shade400, fontSize: 12)),
          ]));
        }
        final total = docs.fold<double>(0, (s, d) =>
        s + (((d.data() as Map)['amount'] ?? 0) as num).toDouble());
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(color: kOrangeLight, borderRadius: BorderRadius.circular(14)),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('${docs.length} pending payout${docs.length == 1 ? '' : 's'}',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                Text('₹${total.toStringAsFixed(0)}',
                    style: const TextStyle(color: kOrange, fontWeight: FontWeight.w800, fontSize: 18)),
              ]),
            ),
            ...docs.map((d) {
              final data = d.data() as Map<String, dynamic>;
              final status = (data['status'] ?? 'pending').toString();
              final approved = status == 'approved';
              DateTime? dt;
              if (data['createdAt'] is Timestamp) dt = (data['createdAt'] as Timestamp).toDate();
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200)),
                child: Row(children: [
                  Container(width: 38, height: 38,
                      decoration: BoxDecoration(color: kOrangeLight, borderRadius: BorderRadius.circular(10)),
                      child: const Icon(Icons.schedule_rounded, color: kOrange, size: 20)),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('₹${(data['amount'] ?? 0)}',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                    Text('${data['method'] ?? 'Bank Transfer'} · '
                        '${dt != null ? DateFormat('dd MMM yyyy').format(dt) : '-'}',
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                  ])),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                        color: approved ? const Color(0xFFE8F5E9) : const Color(0xFFFFF3E0),
                        borderRadius: BorderRadius.circular(8)),
                    child: Text(approved ? 'APPROVED' : 'PENDING',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700,
                            color: approved ? const Color(0xFF27AE60) : const Color(0xFFF59E0B))),
                  ),
                ]),
              );
            }),
          ],
        );
      },
    );
  }
}