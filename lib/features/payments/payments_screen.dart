import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import '../../main.dart';

// ─────────────────────────────────────────────
//  PaymentsScreen — Online vs Offline payments
//  (reads the shared 'payments' collection written by
//   the customer app on checkout and by POS on cash sale)
// ─────────────────────────────────────────────
class PaymentsScreen extends StatefulWidget {
  const PaymentsScreen({super.key});
  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tab;
  final _db = FirebaseFirestore.instance;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  // Only a SINGLE equality filter (hotelId) so Firestore serves it from the
  // automatic single-field index — no composite index to deploy. The
  // Online/Offline split and the newest-first sort both happen client-side
  // in _PaymentList.
  Stream<QuerySnapshot<Map<String, dynamic>>> get _stream {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    return _db.collection('payments').where('hotelId', isEqualTo: uid).snapshots();
  }

  @override
  Widget build(BuildContext context) {
    if (FirebaseAuth.instance.currentUser == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Your session has expired. Please log in again.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
        ),
      );
    }
    return Column(children: [
      Container(
        color: Colors.white,
        child: TabBar(
          controller: _tab,
          labelColor: kOrange,
          unselectedLabelColor: Colors.grey.shade600,
          indicatorColor: kOrange,
          labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          tabs: const [
            Tab(text: 'Online'),
            Tab(text: 'Offline'),
          ],
        ),
      ),
      Expanded(
        child: TabBarView(
          controller: _tab,
          children: [
            _PaymentList(stream: _stream, mode: 'online', emptyLabel: 'No online payments yet'),
            _PaymentList(stream: _stream, mode: 'offline', emptyLabel: 'No offline payments yet'),
          ],
        ),
      ),
    ]);
  }
}

class _PaymentList extends StatelessWidget {
  final Stream<QuerySnapshot<Map<String, dynamic>>> stream;
  final String mode; // 'online' | 'offline' — filtered client-side
  final String emptyLabel;
  const _PaymentList({required this.stream, required this.mode, required this.emptyLabel});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: kOrange));
        }
        if (snap.hasError) {
          final isPermissionDenied =
          snap.error.toString().contains('permission-denied');
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.lock_outline_rounded, size: 40, color: Colors.grey.shade400),
                const SizedBox(height: 12),
                Text(
                  isPermissionDenied
                      ? 'Unable to load payments. Please check your account access.'
                      : 'Unable to load payments. Please check your connection and try again.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                ),
              ]),
            ),
          );
        }
        final docs = (snap.data?.docs ?? [])
            .where((d) {
          final m = (d.data()['mode'] ?? '').toString().toLowerCase();
          // Legacy rows without a 'mode' fall back to the payment method:
          // cash-like methods are offline, everything else online.
          if (m.isEmpty) {
            final method = (d.data()['method'] ?? '').toString().toLowerCase();
            final looksOffline = method.contains('cash') || method.contains('cod');
            return mode == (looksOffline ? 'offline' : 'online');
          }
          return m == mode;
        })
            .toList()
          ..sort((a, b) {
            final at = a.data()['createdAt'];
            final bt = b.data()['createdAt'];
            if (at is Timestamp && bt is Timestamp) return bt.compareTo(at);
            return 0;
          });
        if (docs.isEmpty) {
          return Center(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.receipt_long_rounded, size: 56, color: Colors.grey.shade300),
              const SizedBox(height: 12),
              Text(emptyLabel, style: TextStyle(color: Colors.grey.shade600)),
            ]),
          );
        }

        final total = docs.fold<double>(
            0, (s, d) => s + ((d.data()['amount'] ?? 0) as num).toDouble());

        return Column(children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.all(14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: kOrangeLight,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('${docs.length} payment${docs.length == 1 ? '' : 's'}',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                Text('₹${total.toStringAsFixed(0)}',
                    style: const TextStyle(
                        color: kOrange, fontWeight: FontWeight.w800, fontSize: 18)),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              itemCount: docs.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final data = docs[i].data();
                final ts = data['createdAt'];
                final dateStr = ts is Timestamp
                    ? DateFormat('dd MMM, hh:mm a').format(ts.toDate())
                    : '—';
                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Row(children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: kOrangeLight,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        data['mode'] == 'online'
                            ? Icons.bolt_rounded
                            : Icons.money_rounded,
                        color: kOrange,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${data['orderId'] ?? '-'}',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          const SizedBox(height: 2),
                          Text(
                            '${data['method'] ?? '-'} · ${data['userName'] ?? 'Customer'} · $dateStr',
                            style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    Text('₹${((data['amount'] ?? 0) as num).toStringAsFixed(0)}',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                  ]),
                );
              },
            ),
          ),
        ]);
      },
    );
  }
}