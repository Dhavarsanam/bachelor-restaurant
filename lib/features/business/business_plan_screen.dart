import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../main.dart';

class BusinessPlanScreen extends StatefulWidget {
  const BusinessPlanScreen({super.key});
  @override
  State<BusinessPlanScreen> createState() => _BusinessPlanScreenState();
}

class _BusinessPlanScreenState extends State<BusinessPlanScreen> {
  final _db = FirebaseFirestore.instance;
  Map<String, dynamic> _shopData = {};
  bool _loading = true;
  // ✅ NEW — the restaurant's own pending plan-change request, if any.
  // While this is non-null, "Shift In This Plan" buttons are disabled and
  // a "Request Pending" banner shows instead — the plan only actually
  // changes once an admin approves it (see notifyPlanRequestUpdate in
  // Cloud Functions, which flips hotels/{uid}.businessPlan on approval).
  Map<String, dynamic>? _pendingRequest;

  static const _plans = [
    {
      'name': 'Commission Base',
      'price': 'Free',
      'duration': 'Unlimited',
      'commission': '10%',
      'description': 'Restaurant will pay 10% Commission to Bachelor Foods from each order. You will get access of all the features.',
      'features': ['POS', 'Mobile app', 'Chatting options', 'Review section', 'Self delivery', 'Unlimited Orders'],
      'isCommission': true,
    },
    {
      'name': 'Pro',
      'price': '₹1,199.00',
      'duration': '365 Days',
      'commission': '0%',
      'description': 'Full access with no commission for 1 year.',
      'features': ['POS', 'Mobile app', 'Chatting options', 'Review section', 'Self delivery', 'Unlimited Orders', 'Priority Support'],
      'isCommission': false,
    },
    {
      'name': 'Standard',
      'price': '₹799.00',
      'duration': '180 Days',
      'commission': '0%',
      'description': 'Standard plan for 6 months with all features.',
      'features': ['POS', 'Mobile app', 'Chatting options', 'Review section', 'Unlimited Orders'],
      'isCommission': false,
    },
    {
      'name': 'Basic',
      'price': '₹399.00',
      'duration': '120 Days',
      'commission': '0%',
      'description': 'Basic plan for 4 months.',
      'features': ['POS', 'Mobile app', 'Review section', '400 Orders', '20 Uploads'],
      'isCommission': false,
    },
  ];

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    Map<String, dynamic> shop = {};
    Map<String, dynamic>? pending;
    try {
      final snap = await _db.collection('hotels').doc(uid).get();
      shop = snap.data() ?? {};
      // Single equality filter only (auto-indexed) — the 'pending' check is
      // done client-side so no composite index is required. A failure here
      // must NOT leave the screen stuck on its loading spinner.
      final reqSnap = await _db.collection('plan_requests')
          .where('hotelId', isEqualTo: uid)
          .get();
      for (final d in reqSnap.docs) {
        if ((d.data()['status'] ?? '').toString() == 'pending') {
          pending = d.data();
          break;
        }
      }
    } catch (_) {
      // Fall through with whatever loaded — screen still renders.
    }
    if (!mounted) return;
    setState(() {
      _shopData = shop;
      _pendingRequest = pending;
      _loading = false;
    });
  }

  void _showChangePlan() {
    showDialog(context: context, builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          width: 900,
          constraints: BoxConstraints(
              maxWidth: MediaQuery.of(ctx).size.width - 32,
              maxHeight: MediaQuery.of(ctx).size.height * 0.85),
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Choose a Business', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                Text('Choose a Business plan to get better experience!',
                    style: TextStyle(color: Colors.grey, fontSize: 13)),
              ])),
              IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(ctx)),
            ]),
            const SizedBox(height: 20),
            Flexible(child: SingleChildScrollView(
              child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: _plans.map((plan) {
                final isCurrent = plan['name'] == (_shopData['businessPlan'] ?? 'Commission Base');
                return Container(
                    width: 220, margin: const EdgeInsets.only(right: 14),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: isCurrent ? const Color(0xFF2D3748) : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: isCurrent ? Colors.transparent : Colors.grey.shade200),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 12)],
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(plan['name'] as String, style: TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800,
                          color: isCurrent ? Colors.white : const Color(0xFF1A1A1A))),
                      const SizedBox(height: 8),
                      if (plan['isCommission'] as bool) ...[
                        Text(plan['commission'] as String, style: TextStyle(
                            fontSize: 36, fontWeight: FontWeight.w900,
                            color: isCurrent ? Colors.white : kOrange)),
                        Text('Commission per order', style: TextStyle(
                            fontSize: 11, color: isCurrent ? Colors.white60 : Colors.grey)),
                      ] else ...[
                        Text(plan['price'] as String, style: TextStyle(
                            fontSize: 22, fontWeight: FontWeight.w900,
                            color: isCurrent ? Colors.white : const Color(0xFF1A1A1A))),
                        Text(plan['duration'] as String, style: TextStyle(
                            fontSize: 11, color: isCurrent ? Colors.white60 : Colors.grey)),
                      ],
                      const SizedBox(height: 12),
                      Text(plan['description'] as String, style: TextStyle(
                          fontSize: 11, height: 1.5,
                          color: isCurrent ? Colors.white70 : Colors.grey.shade600)),
                      const SizedBox(height: 12),
                      ...(plan['features'] as List).map((f) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(children: [
                            Icon(Icons.check_circle_rounded, size: 14,
                                color: isCurrent ? Colors.white : const Color(0xFF27AE60)),
                            const SizedBox(width: 6),
                            Text(f, style: TextStyle(fontSize: 12,
                                color: isCurrent ? Colors.white70 : Colors.grey.shade700)),
                          ]))),
                      const SizedBox(height: 16),
                      SizedBox(width: double.infinity,
                          child: ElevatedButton(
                              onPressed: (isCurrent || _pendingRequest != null) ? null : () async {
                                final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
                                // ✅ FIX — this used to update hotels/{uid}.businessPlan
                                // immediately with no approval step at all. Now it
                                // creates a pending request instead; the plan only
                                // actually changes once an admin approves it.
                                await _db.collection('plan_requests').add({
                                  'hotelId': uid,
                                  'hotelName': _shopData['name'] ?? 'Restaurant',
                                  'currentPlan': _shopData['businessPlan'] ?? 'Commission Base',
                                  'requestedPlan': plan['name'],
                                  'status': 'pending',
                                  'createdAt': FieldValue.serverTimestamp(),
                                });
                                if (ctx.mounted) Navigator.pop(ctx);
                                _load();
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                    content: Text('Request sent — waiting for admin approval.'),
                                    backgroundColor: kOrange,
                                    behavior: SnackBarBehavior.floating,
                                  ));
                                }
                              },
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: isCurrent ? Colors.grey.shade700 : const Color(0xFF2D3748),
                                  foregroundColor: Colors.white, elevation: 0,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                              child: Text(
                                  isCurrent
                                      ? 'Current Plan'
                                      : (_pendingRequest != null && _pendingRequest!['requestedPlan'] == plan['name'])
                                      ? 'Request Pending'
                                      : 'Shift In This Plan',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)))),
                    ]));
              }).toList()),
            ))),
          ]),
        )));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator(color: kOrange));
    final planName = _shopData['businessPlan'] ?? 'Commission Base';
    final currentPlan = _plans.firstWhere((p) => p['name'] == planName, orElse: () => _plans[0]);

    final wide = MediaQuery.of(context).size.width >= 748;
    return SingleChildScrollView(
        padding: EdgeInsets.all(wide ? 24 : 14),
        child: Center(child: SizedBox(
          width: wide ? 700 : double.infinity,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${_shopData['name'] ?? 'Restaurant'} Business Plan',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 20),
            // ✅ NEW — visible reminder that a plan-change request is
            // awaiting admin approval, so the restaurant knows why their
            // plan hasn't changed yet.
            if (_pendingRequest != null)
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: const Color(0xFFFFF3CD), borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  const Icon(Icons.hourglass_top_rounded, color: Color(0xFFF59E0B), size: 20),
                  const SizedBox(width: 10),
                  Expanded(child: Text(
                    'Your request to switch to "${_pendingRequest!['requestedPlan']}" is waiting for admin approval.',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF92400E)),
                  )),
                ]),
              ),
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)]),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.grid_view_rounded, color: kOrange, size: 20),
                  const SizedBox(width: 8),
                  const Text('Overview', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: 20),
                Text(planName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kOrange)),
                const SizedBox(height: 8),
                if (currentPlan['isCommission'] as bool)
                  RichText(text: TextSpan(children: [
                    const TextSpan(text: '10 % ', style: TextStyle(fontSize: 32,
                        fontWeight: FontWeight.w900, color: Color(0xFF1A1A1A))),
                    TextSpan(text: 'Commission per order',
                        style: TextStyle(fontSize: 14, color: Colors.grey.shade600)),
                  ])),
                const SizedBox(height: 12),
                Text(currentPlan['description'] as String,
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13, height: 1.6)),
                const SizedBox(height: 20),
                const Text('Features:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: (currentPlan['features'] as List).map((f) =>
                    Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(color: kOrangeLight, borderRadius: BorderRadius.circular(20)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.check_circle_rounded, color: kOrange, size: 14),
                          const SizedBox(width: 6),
                          Text(f, style: const TextStyle(color: kOrange, fontWeight: FontWeight.w600, fontSize: 12)),
                        ]))).toList()),
                const SizedBox(height: 24),
                Align(alignment: Alignment.centerRight,
                    child: ElevatedButton(
                        onPressed: _showChangePlan,
                        style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2D3748), foregroundColor: Colors.white, elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14)),
                        child: const Text('Change Business Plan', style: TextStyle(fontWeight: FontWeight.w700)))),
              ]),
            ),
          ]),
        )));
  }
}