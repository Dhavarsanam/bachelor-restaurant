import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../main.dart';
import '../../core/localization/app_strings.dart';

class SubscriptionsScreen extends StatefulWidget {
  const SubscriptionsScreen({super.key});
  @override
  State<SubscriptionsScreen> createState() => _SubscriptionsScreenState();
}

class _SubscriptionsScreenState extends State<SubscriptionsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;

  @override
  void initState() { super.initState(); _tabCtrl = TabController(length: 2, vsync: this); }
  @override
  void dispose() { _tabCtrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Container(
        color: Colors.white,
        child: TabBar(controller: _tabCtrl,
            indicatorColor: kOrange, labelColor: kOrange,
            unselectedLabelColor: Colors.grey,
            labelStyle: const TextStyle(fontWeight: FontWeight.w700),
            tabs: [Tab(text: AppStrings.of(context, 'tab_weekly_emoji')), Tab(text: AppStrings.of(context, 'tab_monthly_emoji'))]),
      ),
      Expanded(child: TabBarView(controller: _tabCtrl, children: const [
        _SubList(planType: 'Weekly'),
        _SubList(planType: 'Monthly'),
      ])),
    ]);
  }
}

// ✅ NEW — small helper to open the dialer for a customer's phone number.
Future<void> _callNumber(String phone) async {
  final uri = Uri.parse('tel:$phone');
  if (await canLaunchUrl(uri)) await launchUrl(uri);
}

// ✅ NEW — shows full contact + delivery details for a subscription in a
// bottom sheet. Desktop table rows don't have room for phone/address
// columns without cramming, so tapping a row opens this instead.
void _showSubscriptionDetails(BuildContext context, Map<String, dynamic> data) {
  final phone = (data['customerPhone'] ?? '').toString();
  final address = (data['customerAddress'] ?? '').toString();
  final items = (data['items'] as List?) ?? const [];
  final menu = items
      .map((e) {
        final m = (e as Map);
        final q = m['quantity'] ?? 1;
        final qn = q is num ? q : num.tryParse('$q') ?? 1;
        return '${m['name'] ?? ''}${qn > 1 ? ' ×$qn' : ''}';
      })
      .where((s) => s.trim().isNotEmpty)
      .join(', ');
  showModalBottomSheet(
    context: context,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(data['customerName'] ?? 'N/A', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          Text(data['planTitle'] ?? '', style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
          const SizedBox(height: 16),
          Row(children: [
            const Icon(Icons.phone_rounded, size: 18, color: kOrange),
            const SizedBox(width: 10),
            Expanded(child: Text(phone.isNotEmpty ? phone : 'Not available',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
            if (phone.isNotEmpty)
              TextButton(onPressed: () => _callNumber(phone), child: const Text('Call')),
          ]),
          const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.location_on_rounded, size: 18, color: kOrange),
            const SizedBox(width: 10),
            Expanded(child: Text(address.isNotEmpty ? address : 'Not available',
                style: const TextStyle(fontSize: 14))),
          ]),
          const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.restaurant_menu_rounded, size: 18, color: kOrange),
            const SizedBox(width: 10),
            Expanded(child: Text(menu.isNotEmpty ? menu : 'Menu as per the plan',
                style: const TextStyle(fontSize: 14))),
          ]),
          const SizedBox(height: 20),
        ]),
      ),
    ),
  );
}

// Normalises whatever the backend stored for the billing period onto the
// two tabs this screen shows.
String _normalizePlanType(dynamic raw) {
  final s = raw?.toString().toLowerCase() ?? '';
  if (s.contains('month') || s.contains('30')) return 'Monthly';
  return 'Weekly';
}

// Dates on the canonical subscription doc are Firestore Timestamps; legacy
// docs used ISO strings. Handle both (and a plain millis int, just in case).
DateTime? _subDate(dynamic v) {
  if (v == null) return null;
  if (v is Timestamp) return v.toDate();
  if (v is DateTime) return v;
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
  final s = v.toString();
  return DateTime.tryParse(s.contains('T') ? s.split('T')[0] : s);
}

num _subPrice(Map<String, dynamic> d) =>
    (d['totalAmount'] ?? d['amount'] ?? d['price'] ?? 0) as num;

class _SubList extends StatelessWidget {
  // 'Weekly' | 'Monthly' — which tab this list is for.
  final String planType;
  const _SubList({required this.planType});

  @override
  Widget build(BuildContext context) {
    // ✅ FIX — this used to read the legacy nested collections
    // `subscriptions/{weekly|monthly}_subscriptions/documents`, which the
    // current server flow never writes to, so the screen was always empty.
    // The live flow writes flat `subscriptions/{id}` docs; read those and
    // split Weekly / Monthly + sort client-side (a where+orderBy here would
    // need a composite index — same trade-off as the Orders screen).
    final stream = FirebaseFirestore.instance.collection('subscriptions').snapshots();

    return StreamBuilder<QuerySnapshot>(
      stream: stream,
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting)
          return const Center(child: CircularProgressIndicator(color: kOrange));

        var docs = (snap.data?.docs ?? []).where((d) {
          final data = d.data() as Map<String, dynamic>;
          if (_normalizePlanType(data['planType']) != planType) return false;
          // Hide never-completed checkout attempts — only real subscriptions.
          final status = (data['status'] ?? 'active').toString();
          return status != 'pending' && status != 'payment_failed';
        }).toList();
        docs.sort((a, b) {
          final at = (a.data() as Map)['createdAt'];
          final bt = (b.data() as Map)['createdAt'];
          final am = at is Timestamp ? at.millisecondsSinceEpoch : 0;
          final bm = bt is Timestamp ? bt.millisecondsSinceEpoch : 0;
          return bm.compareTo(am); // newest first
        });

        if (docs.isEmpty) return Center(child: Column(
            mainAxisAlignment: MainAxisAlignment.center, children: [
          const Text('📅', style: TextStyle(fontSize: 48)),
          const SizedBox(height: 12),
          Text('No subscriptions yet', style: TextStyle(color: Colors.grey.shade500, fontSize: 16)),
        ]));

        final isMobile = MediaQuery.of(context).size.width < 700;

        return SingleChildScrollView(
            padding: EdgeInsets.all(isMobile ? 14 : 20),
            child: isMobile
                ? Column(children: docs.asMap().entries.map((e) {
              final i = e.key;
              final data = e.value.data() as Map<String, dynamic>;
              final status = data['status'] ?? 'active';
              final isActive = status == 'active';
              // ✅ NEW — pull contact/location fields for display below.
              final phone = (data['customerPhone'] ?? '').toString();
              final address = (data['customerAddress'] ?? '').toString();

              final start = _subDate(data['startDate']);
              final end = _subDate(data['endDate']);

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8)],
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text('${i + 1}. ', style: TextStyle(color: Colors.grey.shade400, fontSize: 13)),
                    Expanded(
                      child: Text(data['customerName'] ?? 'N/A',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                          color: isActive ? const Color(0xFFE8F5E9) : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(10)),
                      child: Text(status.toString().toUpperCase(),
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700,
                              color: isActive ? const Color(0xFF27AE60) : Colors.grey)),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  Text(data['planTitle'] ?? '',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Row(children: [
                    if ((data['mealType'] ?? '').toString().isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                            color: kOrangeLight, borderRadius: BorderRadius.circular(6)),
                        child: Text(data['mealType'] ?? '',
                            style: const TextStyle(fontSize: 11, color: kOrange, fontWeight: FontWeight.w600)),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        '${start != null ? DateFormat('dd MMM').format(start) : '-'} → ${end != null ? DateFormat('dd MMM').format(end) : '-'}',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                      ),
                    ),
                  ]),
                  // ✅ NEW — contact number + delivery address, previously
                  // never shown anywhere on this screen even though the
                  // subscription document carries both fields.
                  if (phone.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(children: [
                      Icon(Icons.phone_rounded, size: 13, color: Colors.grey.shade500),
                      const SizedBox(width: 6),
                      Expanded(child: Text(phone, style: TextStyle(fontSize: 12, color: Colors.grey.shade700))),
                      GestureDetector(
                        onTap: () => _callNumber(phone),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(color: kOrangeLight, borderRadius: BorderRadius.circular(8)),
                          child: const Icon(Icons.call_rounded, size: 14, color: kOrange),
                        ),
                      ),
                    ]),
                  ],
                  if (address.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(Icons.location_on_rounded, size: 13, color: Colors.grey.shade500),
                      const SizedBox(width: 6),
                      Expanded(child: Text(address,
                          maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade700))),
                    ]),
                  ],
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text('₹${_subPrice(data)}',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: kOrange)),
                  ),
                ]),
              );
            }).toList())
                : Container(
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 10)]),
              child: Column(children: [
                Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    decoration: BoxDecoration(color: Colors.grey.shade50,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(16))),
                    child: Row(children: [
                      const SizedBox(width: 28, child: Text('#', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280), fontSize: 13))),
                      Expanded(flex: 3, child: Text(AppStrings.of(context, 'customer_col'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280), fontSize: 13))),
                      Expanded(flex: 3, child: Text(AppStrings.of(context, 'plan_col'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280), fontSize: 13))),
                      Expanded(flex: 2, child: Text(AppStrings.of(context, 'meal_col'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280), fontSize: 13))),
                      Expanded(flex: 3, child: Text(AppStrings.of(context, 'period_col'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280), fontSize: 13))),
                      Expanded(flex: 2, child: Text(AppStrings.of(context, 'amount_col'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280), fontSize: 13))),
                      Expanded(flex: 2, child: Text(AppStrings.of(context, 'status_col'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280), fontSize: 13))),
                      // ✅ NEW — compact header for the tappable contact column.
                      const SizedBox(width: 90, child: Text('Contact', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280), fontSize: 13))),
                    ])),
                ...docs.asMap().entries.map((e) {
                  final i = e.key;
                  final data = e.value.data() as Map<String, dynamic>;
                  final status = data['status'] ?? 'active';
                  final isActive = status == 'active';

                  final start = _subDate(data['startDate']);
                  final end = _subDate(data['endDate']);

                  return InkWell(
                    // ✅ NEW — tapping a row opens the phone/address detail
                    // sheet, since the table itself has no room for those
                    // two extra columns without cramming.
                    onTap: () => _showSubscriptionDetails(context, data),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.grey.shade100))),
                      child: Row(children: [
                        SizedBox(width: 28, child: Text('${i + 1}',
                            style: TextStyle(color: Colors.grey.shade500, fontSize: 13))),
                        Expanded(flex: 3, child: Text(data['customerName'] ?? 'N/A',
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                        Expanded(flex: 3, child: Text(data['planTitle'] ?? '',
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13))),
                        Expanded(flex: 2, child: Text(data['mealType'] ?? '',
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: Colors.grey.shade600))),
                        Expanded(flex: 3, child: Text(
                            '${start != null ? DateFormat('dd MMM').format(start) : '-'} → ${end != null ? DateFormat('dd MMM').format(end) : '-'}',
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: Colors.grey.shade600))),
                        Expanded(flex: 2, child: Text('₹${_subPrice(data)}',
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                        Expanded(flex: 2, child: Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                    color: isActive ? const Color(0xFFE8F5E9) : Colors.grey.shade100,
                                    borderRadius: BorderRadius.circular(10)),
                                child: Text(status.toUpperCase(),
                                    maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700,
                                        color: isActive ? const Color(0xFF27AE60) : Colors.grey))))),
                        // ✅ NEW — "View" link that opens the phone/address sheet.
                        SizedBox(width: 90, child: Align(alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () => _showSubscriptionDetails(context, data),
                              icon: const Icon(Icons.contact_phone_rounded, size: 15, color: kOrange),
                              label: const Text('View', style: TextStyle(fontSize: 12, color: kOrange)),
                              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 0), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                            ))),
                      ]),
                    ),
                  );
                }),
              ]),
            ));
      },
    );
  }
}