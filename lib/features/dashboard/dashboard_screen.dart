import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../main.dart';
import '../../core/localization/app_strings.dart';

// ─────────────────────────────────────────────────────────────────────────
//  DashboardScreen — the restaurant's own Home / analytics screen.
//
//  NOTE: the file at this path previously contained an accidental copy of
//  the *customer* app's ordering UI (HomeContent / SubscriptionContent /
//  CartContent / HotelDetailScreen — none of which are used anywhere else
//  in this project). That's why Total Earnings and Yearly Statistics never
//  worked: this screen never actually computed them. This file replaces
//  that with the real thing, driven entirely by this restaurant's own
//  `orders` documents.
//
//  Earnings rule mirrors wallet_screen.dart exactly (status == 4 i.e.
//  delivered, OR source == 'POS') so Dashboard and Wallet never disagree.
//  Everything is computed from ONE realtime `orders` stream, scoped to
//  hotelId == the signed-in restaurant — no per-month queries, no
//  cross-restaurant data.
// ─────────────────────────────────────────────────────────────────────────

bool _isEarningOrder(Map<String, dynamic> data) {
  final isDelivered = data['status'] == 4; // OrderStatus.delivered
  final isPosSale = data['source'] == 'POS';
  return isDelivered || isPosSale;
}

double _amountOf(Map<String, dynamic> data) =>
    ((data['totalAmount'] ?? data['total'] ?? 0) as num).toDouble();

DateTime? _placedAtOf(Map<String, dynamic> data) {
  final raw = data['placedAt'] ?? data['createdAt'];
  if (raw is Timestamp) return raw.toDate();
  if (raw is String) return DateTime.tryParse(raw);
  return null;
}

class _TopFood {
  final String name;
  final int sold;
  const _TopFood(this.name, this.sold);
}

/// Everything the dashboard needs, computed once per snapshot from the raw
/// order docs — kept out of the widget tree so the UI stays a pure render.
class _DashboardStats {
  final double totalEarnings; // lifetime, all earning-eligible orders
  final int todaysOrders; // all orders (any status) placed today
  final List<double> monthlyEarnings; // 12 entries, Jan..Dec, current year
  final List<_TopFood> topSellingFoods; // sorted desc, top 5

  const _DashboardStats({
    required this.totalEarnings,
    required this.todaysOrders,
    required this.monthlyEarnings,
    required this.topSellingFoods,
  });

  factory _DashboardStats.fromDocs(List<QueryDocumentSnapshot> docs) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));

    double totalEarnings = 0;
    int todaysOrders = 0;
    final monthly = List<double>.filled(12, 0);
    final foodCounts = <String, int>{};

    for (final doc in docs) {
      final data = doc.data() as Map<String, dynamic>;
      final placedAt = _placedAtOf(data);
      final earning = _isEarningOrder(data);
      final amount = _amountOf(data);

      if (placedAt != null &&
          !placedAt.isBefore(today) &&
          placedAt.isBefore(tomorrow)) {
        todaysOrders++;
      }

      if (!earning) continue; // cancelled / pending / failed never count

      totalEarnings += amount;

      if (placedAt != null && placedAt.year == now.year) {
        monthly[placedAt.month - 1] += amount;
      }

      final items = (data['items'] as List?) ?? const [];
      for (final raw in items) {
        if (raw is! Map) continue;
        final name = (raw['name'] ?? raw['foodName'] ?? raw['title'] ?? '')
            .toString()
            .trim();
        if (name.isEmpty) continue;
        final qty = ((raw['quantity'] ?? raw['qty'] ?? 1) as num).toInt();
        foodCounts[name] = (foodCounts[name] ?? 0) + qty;
      }
    }

    final topFoods = foodCounts.entries.map((e) => _TopFood(e.key, e.value)).toList()
      ..sort((a, b) => b.sold.compareTo(a.sold));

    return _DashboardStats(
      totalEarnings: totalEarnings,
      todaysOrders: todaysOrders,
      monthlyEarnings: monthly,
      topSellingFoods: topFoods.take(5).toList(),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  // name -> imageUrl, this restaurant's own menu. One-time fetch (the menu
  // doesn't need to be realtime for this purpose) purely to decorate the
  // Top Selling Foods cards; falls back to a placeholder icon either way.
  Map<String, String> _foodImages = const {};

  @override
  void initState() {
    super.initState();
    _loadFoodImages();
  }

  Future<void> _loadFoodImages() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final snap = await FirebaseFirestore.instance
          .collection('products')
          .where('hotelId', isEqualTo: uid)
          .get();
      final map = <String, String>{};
      for (final d in snap.docs) {
        final data = d.data();
        final name = (data['name'] ?? '').toString().trim();
        final url = (data['imageUrl'] ?? '').toString();
        if (name.isNotEmpty && url.isNotEmpty) map[name] = url;
      }
      if (mounted) setState(() => _foodImages = map);
    } catch (_) {
      // Non-critical — cards just show the placeholder icon instead.
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      return const Center(child: Text('Not signed in.'));
    }

    return StreamBuilder<QuerySnapshot>(
      // Scoped to THIS restaurant only — every figure below comes from
      // this one realtime query, so a new/updated order updates every
      // card and the chart without a rebuild or a second query.
      stream: FirebaseFirestore.instance
          .collection('orders')
          .where('hotelId', isEqualTo: uid)
          .snapshots(),
      builder: (context, snap) {
        if (snap.hasError) {
          return _ErrorState(onRetry: () => setState(() {}));
        }
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const _LoadingState();
        }

        final stats = _DashboardStats.fromDocs(snap.data?.docs ?? const []);

        return RefreshIndicator(
          onRefresh: () async => setState(() {}),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              Row(children: [
                Expanded(
                  child: _StatCard(
                    color: kOrange,
                    icon: Icons.account_balance_wallet_rounded,
                    label: AppStrings.of(context, 'total_earnings'),
                    value: '₹${_formatAmount(stats.totalEarnings)}',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _StatCard(
                    color: const Color(0xFF3B82F6),
                    icon: Icons.calendar_today_rounded,
                    label: AppStrings.of(context, 'todays_orders'),
                    value: '${stats.todaysOrders}',
                  ),
                ),
              ]),
              const SizedBox(height: 20),
              Text(AppStrings.of(context, 'yearly_statistics'),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              _YearlyChart(monthlyEarnings: stats.monthlyEarnings),
              const SizedBox(height: 20),
              Text(AppStrings.of(context, 'top_selling_foods'),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              stats.topSellingFoods.isEmpty
                  ? _EmptyFoodsState(text: AppStrings.of(context, 'no_orders_yet'))
                  : GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.3,
                children: stats.topSellingFoods
                    .map((f) => _TopFoodCard(
                  name: f.name,
                  sold: f.sold,
                  imageUrl: _foodImages[f.name],
                  soldLabel: AppStrings.of(context, 'sold_count'),
                ))
                    .toList(),
              ),
            ],
          ),
        );
      },
    );
  }

  static String _formatAmount(double v) {
    // 24850 -> "24,850" (rupees, no decimals — matches the rest of the app).
    final whole = v.round();
    final s = whole.toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      final posFromEnd = s.length - i;
      if (i != 0 && posFromEnd % 3 == 0 && posFromEnd != s.length) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }
}

class _StatCard extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String label;
  final String value;
  const _StatCard({required this.color, required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, color: Colors.white70, size: 18),
          const SizedBox(width: 6),
          Expanded(
            child: Text(label,
                style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis),
          ),
        ]),
        const SizedBox(height: 10),
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
      ]),
    );
  }
}

class _YearlyChart extends StatelessWidget {
  final List<double> monthlyEarnings; // 12 entries, rupees
  const _YearlyChart({required this.monthlyEarnings});

  static const _monthLabels = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  @override
  Widget build(BuildContext context) {
    final thousands = monthlyEarnings.map((v) => v / 1000).toList();
    final maxK = thousands.fold<double>(0, math.max);
    // A little headroom above the tallest bar/point so it isn't clipped.
    final yMax = maxK <= 0 ? 1.0 : maxK * 1.2;

    return Container(
      height: 220,
      padding: const EdgeInsets.fromLTRB(12, 20, 20, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: LineChart(
        LineChartData(
          minY: 0,
          maxY: yMax,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 34,
                getTitlesWidget: (v, meta) => Text('₹${v.toStringAsFixed(0)}K',
                    style: const TextStyle(fontSize: 9, color: Colors.grey)),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (v, meta) {
                  final i = v.toInt();
                  if (i < 0 || i > 11) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(_monthLabels[i], style: const TextStyle(fontSize: 10, color: Colors.grey)),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipItems: (spots) => spots.map((s) {
                final i = s.x.toInt();
                final label = (i >= 0 && i <= 11) ? _monthLabels[i] : '';
                return LineTooltipItem('$label\n₹${s.y.toStringAsFixed(1)}K',
                    const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12));
              }).toList(),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              isCurved: false,
              color: kOrange,
              barWidth: 2,
              dashArray: [6, 4],
              dotData: const FlDotData(show: true),
              belowBarData: BarAreaData(show: false),
              spots: [for (int i = 0; i < 12; i++) FlSpot(i.toDouble(), thousands[i])],
            ),
          ],
        ),
      ),
    );
  }
}

class _TopFoodCard extends StatelessWidget {
  final String name;
  final int sold;
  final String? imageUrl;
  final String soldLabel;
  const _TopFoodCard({required this.name, required this.sold, required this.imageUrl, required this.soldLabel});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: (imageUrl != null && imageUrl!.isNotEmpty)
              ? Image.network(imageUrl!, height: 48, width: 48, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _placeholder())
              : _placeholder(),
        ),
        const Spacer(),
        Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 2),
        Text('$soldLabel: $sold', style: TextStyle(color: kOrange, fontSize: 12, fontWeight: FontWeight.w700)),
      ]),
    );
  }

  Widget _placeholder() => Container(
    height: 48, width: 48,
    color: const Color(0xFFF3F3F3),
    child: const Icon(Icons.restaurant_rounded, color: Colors.grey, size: 22),
  );
}

class _EmptyFoodsState extends StatelessWidget {
  final String text;
  const _EmptyFoodsState({required this.text});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 32),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
      child: Center(child: Text(text, style: const TextStyle(color: Colors.grey))),
    );
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();
  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator(color: kOrange));
}

class _ErrorState extends StatelessWidget {
  final VoidCallback onRetry;
  const _ErrorState({required this.onRetry});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.error_outline_rounded, color: Colors.grey, size: 40),
        const SizedBox(height: 12),
        const Text('Unable to load dashboard statistics.', style: TextStyle(color: Colors.grey)),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: onRetry,
          style: ElevatedButton.styleFrom(backgroundColor: kOrange, foregroundColor: Colors.white),
          child: const Text('Retry'),
        ),
      ]),
    );
  }
}