import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import '../../main.dart';

class ReviewsScreen extends StatefulWidget {
  const ReviewsScreen({super.key});
  @override
  State<ReviewsScreen> createState() => _ReviewsScreenState();
}

class _ReviewsScreenState extends State<ReviewsScreen> {
  String _search = '';

  // The 'reviews' collection is shared across every restaurant and the
  // customer app doesn't stamp a hotelId on a review — so we scope reviews
  // to this restaurant by matching each review's orderId against this
  // restaurant's own order ids.
  Set<String>? _myOrderIds;

  @override
  void initState() {
    super.initState();
    _loadOrderIds();
  }

  Future<void> _loadOrderIds() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final snap = await FirebaseFirestore.instance
          .collection('orders')
          .where('hotelId', isEqualTo: uid)
          .get();
      if (mounted) setState(() => _myOrderIds = snap.docs.map((d) => d.id).toSet());
    } catch (_) {
      if (mounted) setState(() => _myOrderIds = <String>{});
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 700;
    return Padding(
        padding: EdgeInsets.all(isMobile ? 16 : 20),
        child: Column(children: [
          if (isMobile)
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Customers Reviews', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: InputDecoration(
                      hintText: 'Search by food name or phone...',
                      hintStyle: const TextStyle(fontSize: 12),
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.grey.shade300)))),
            ])
          else
            Row(children: [
              const Text('Customers Reviews', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const Spacer(),
              SizedBox(width: 260, child: TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: InputDecoration(
                      hintText: 'Search by food name or phone...',
                      hintStyle: const TextStyle(fontSize: 12),
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.grey.shade300))))),
            ]),
          const SizedBox(height: 16),
          Expanded(child: _myOrderIds == null
              ? const Center(child: CircularProgressIndicator(color: kOrange))
              : StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('reviews')
                  .orderBy('createdAt', descending: true).snapshots(),
              builder: (ctx, snap) {
                var docs = snap.data?.docs ?? [];
                docs = docs.where((d) {
                  final data = d.data() as Map;
                  // Keep reviews for this restaurant's orders. Also keep any
                  // review that carries a matching hotelId, in case the
                  // customer app starts stamping one.
                  return _myOrderIds!.contains((data['orderId'] ?? '').toString())
                      || data['hotelId'] == FirebaseAuth.instance.currentUser?.uid;
                }).toList();
                if (_search.isNotEmpty) {
                  docs = docs.where((d) {
                    final data = d.data() as Map;
                    return (data['foodName'] ?? '').toString().toLowerCase().contains(_search.toLowerCase())
                        || (data['reviewerPhone'] ?? '').toString().contains(_search);
                  }).toList();
                }

                if (docs.isEmpty) return Center(child: Column(
                    mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Text('⭐', style: TextStyle(fontSize: 48)),
                  const SizedBox(height: 12),
                  Text('No reviews yet', style: TextStyle(color: Colors.grey.shade500, fontSize: 16)),
                ]));

                if (isMobile) {
                  return ListView.separated(
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final data = docs[i].data() as Map<String, dynamic>;
                      final rating = (data['rating'] ?? 5).toInt();
                      final hasReply = data['reply'] != null;
                      DateTime? dt;
                      if (data['createdAt'] is Timestamp) dt = (data['createdAt'] as Timestamp).toDate();
                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8)]),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Container(width: 48, height: 48,
                                decoration: BoxDecoration(color: kOrangeLight, borderRadius: BorderRadius.circular(10)),
                                child: const Center(child: Text('🍽️', style: TextStyle(fontSize: 22)))),
                            const SizedBox(width: 10),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(data['foodName'] ?? 'Food',
                                  maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                              const SizedBox(height: 3),
                              Row(children: List.generate(5, (j) => Icon(Icons.star_rounded, size: 15,
                                  color: j < rating ? const Color(0xFFF59E0B) : Colors.grey.shade300))),
                            ])),
                          ]),
                          const SizedBox(height: 10),
                          Row(children: [
                            Text('Reviewer: ', style: TextStyle(fontSize: 12, color: Colors.grey.shade500, fontWeight: FontWeight.w600)),
                            Expanded(child: Text(data['reviewerName'] ?? 'Customer',
                                maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
                            if (data['isVerified'] == true) ...[
                              const SizedBox(width: 4),
                              const Icon(Icons.verified_rounded, size: 14, color: Color(0xFF2196F3)),
                            ],
                          ]),
                          if ((data['review'] ?? '').toString().isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text('Review:', style: TextStyle(fontSize: 12, color: Colors.grey.shade500, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 2),
                            Text(data['review'], style: TextStyle(fontSize: 13, color: Colors.grey.shade700, height: 1.35),
                                maxLines: 4, overflow: TextOverflow.ellipsis),
                          ],
                          const SizedBox(height: 8),
                          Row(children: [
                            Text('Date: ', style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500, fontWeight: FontWeight.w600)),
                            Expanded(child: Text(
                                dt != null ? DateFormat('MMM d, yyyy • hh:mm a').format(dt) : '-',
                                maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500))),
                          ]),
                          const SizedBox(height: 12),
                          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                            ElevatedButton(
                                onPressed: () => _showReplyDialog(docs[i], data),
                                style: ElevatedButton.styleFrom(
                                    backgroundColor: hasReply ? Colors.grey.shade100 : kOrange,
                                    foregroundColor: hasReply ? const Color(0xFF1A1A1A) : Colors.white,
                                    elevation: 0,
                                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                                child: Text(hasReply ? 'View Reply' : 'Give Reply',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                          ]),
                        ]),
                      );
                    },
                  );
                }

                return Container(
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)]),
                    child: Column(children: [
                      Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          decoration: BoxDecoration(color: Colors.grey.shade50,
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(14))),
                          child: const Row(children: [
                            SizedBox(width: 40, child: Text('SI', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                            Expanded(flex: 2, child: Text('Food', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                            Expanded(flex: 2, child: Text('Reviewer', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                            Expanded(flex: 3, child: Text('Review', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                            Expanded(flex: 2, child: Text('Date', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                            SizedBox(width: 120, child: Text('Action', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                          ])),
                      Expanded(child: ListView.builder(
                          itemCount: docs.length,
                          itemBuilder: (_, i) {
                            final data = docs[i].data() as Map<String, dynamic>;
                            final rating = (data['rating'] ?? 5).toInt();
                            final hasReply = data['reply'] != null;

                            DateTime? dt;
                            if (data['createdAt'] is Timestamp) dt = (data['createdAt'] as Timestamp).toDate();

                            return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                                decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.grey.shade100))),
                                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  SizedBox(width: 40, child: Text('${i + 1}',
                                      style: TextStyle(color: Colors.grey.shade500))),

                                  // Food
                                  Expanded(flex: 2, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Row(children: [
                                      Container(width: 40, height: 40,
                                          decoration: BoxDecoration(color: kOrangeLight, borderRadius: BorderRadius.circular(8)),
                                          child: const Center(child: Text('🍽️', style: TextStyle(fontSize: 20)))),
                                      const SizedBox(width: 8),
                                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Text(data['foodName'] ?? 'Food', style: const TextStyle(
                                            fontWeight: FontWeight.w600, fontSize: 13)),
                                        Text('Order ID #${data['orderId'] ?? ''}',
                                            style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                                      ])),
                                    ]),
                                  ])),

                                  // Reviewer
                                  Expanded(flex: 2, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Row(children: [
                                      Text(data['reviewerName'] ?? 'Customer',
                                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                      if (data['isVerified'] == true) ...[
                                        const SizedBox(width: 4),
                                        const Icon(Icons.verified_rounded, size: 14, color: Color(0xFF2196F3)),
                                      ],
                                    ]),
                                    Text(data['reviewerPhone'] ?? '',
                                        style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                                  ])),

                                  // Review
                                  Expanded(flex: 3, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Row(children: List.generate(5, (j) =>
                                        Icon(Icons.star_rounded, size: 14,
                                            color: j < rating ? const Color(0xFFF59E0B) : Colors.grey.shade300))),
                                    const SizedBox(height: 4),
                                    Text(data['review'] ?? '', style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                                        maxLines: 2, overflow: TextOverflow.ellipsis),
                                  ])),

                                  // Date
                                  Expanded(flex: 2, child: Text(
                                      dt != null ? DateFormat('dd MMM yyyy\nhh:mm a').format(dt) : '-',
                                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600))),

                                  // Action
                                  SizedBox(width: 120,
                                      child: ElevatedButton(
                                          onPressed: () => _showReplyDialog(docs[i], data),
                                          style: ElevatedButton.styleFrom(
                                              backgroundColor: hasReply ? Colors.grey.shade100 : kOrange,
                                              foregroundColor: hasReply ? const Color(0xFF1A1A1A) : Colors.white,
                                              elevation: 0,
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                                          child: Text(hasReply ? 'View Reply' : 'Give Reply',
                                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)))),
                                ]));
                          })),
                    ]));
              })),
        ]));
  }

  void _showReplyDialog(DocumentSnapshot doc, Map<String, dynamic> data) {
    final replyCtrl = TextEditingController(text: data['reply'] ?? '');
    final hasReply = data['reply'] != null;
    showDialog(context: context, builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(children: [
        const Icon(Icons.star_rounded, color: Color(0xFFF59E0B), size: 20),
        const SizedBox(width: 8),
        const Text('Customer Review', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
      ]),
      content: SizedBox(width: 480, child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Review
            Container(padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(10)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(data['reviewerName'] ?? 'Customer',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    const Spacer(),
                    Row(children: List.generate(5, (i) => Icon(Icons.star_rounded, size: 14,
                        color: i < (data['rating'] ?? 5) ? const Color(0xFFF59E0B) : Colors.grey.shade300))),
                  ]),
                  const SizedBox(height: 6),
                  Text(data['review'] ?? '', style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
                ])),
            const SizedBox(height: 14),
            const Text('Your Reply', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            TextField(controller: replyCtrl, maxLines: 3,
                readOnly: hasReply,
                decoration: InputDecoration(
                    hintText: 'Type your reply...',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: Colors.grey.shade300)))),
          ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx),
            child: const Text('Close', style: TextStyle(color: Colors.grey))),
        if (!hasReply)
          ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: kOrange, foregroundColor: Colors.white),
              onPressed: () async {
                if (replyCtrl.text.isEmpty) return;
                await doc.reference.update({'reply': replyCtrl.text,
                  'repliedAt': FieldValue.serverTimestamp()});
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Submit Reply')),
      ],
    ));
  }
}