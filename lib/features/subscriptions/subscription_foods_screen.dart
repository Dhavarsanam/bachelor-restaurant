import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../main.dart';

// ─────────────────────────────────────────────────────────────────────────
//  Subscription Foods
//
//  The customer app sells meal-subscription PLANS whose price is fixed
//  server-side (functions/subscriptions.js — the client is never trusted
//  with an amount). What the plan price never carried was the actual daily
//  MENU — the list of dishes the kitchen packs for that plan. That list is
//  what this screen lets the restaurant maintain.
//
//  Firestore:  subscription_plans/{planId}
//    { planId, title, emoji, mealType, weeklyPrice, monthlyPrice,
//      items: [ { name, quantity } ], updatedAt, updatedBy }
//
//  Flow it feeds:
//    edit here → subscription_plans/{planId}.items
//      → createSubscriptionOrder reads it onto the subscription doc
//      → createSubscriptionAssignment copies it onto the weekly assignment
//      → delivery partner sees the exact dishes (WeeklyAssignment.menuSummary)
//      → customer sees it on the subscription summary screen
//
//  The plan id / title / meal type / prices below MIRROR
//  lib/features/subscription/subscription_models.dart (kSubscriptionPlans)
//  in the customer app. They are display-only here — editing them would not
//  change what the customer app or the server use, so they are read-only.
// ─────────────────────────────────────────────────────────────────────────

class SubscriptionPlanCatalogEntry {
  final String id;
  final String title;
  final String emoji;
  final String mealType; // Breakfast | Lunch | Dinner
  final int weeklyPrice;
  final int monthlyPrice;
  const SubscriptionPlanCatalogEntry(this.id, this.title, this.emoji,
      this.mealType, this.weeklyPrice, this.monthlyPrice);
}

const List<SubscriptionPlanCatalogEntry> kSubscriptionPlanCatalog = [
  // ── Breakfast ──
  SubscriptionPlanCatalogEntry('bf_basic', 'Basic Breakfast', '🍳', 'Breakfast', 400, 1400),
  SubscriptionPlanCatalogEntry('bf_south_combo', 'South Indian Combo', '🥘', 'Breakfast', 550, 1900),
  SubscriptionPlanCatalogEntry('bf_healthy', 'Healthy Start', '🥗', 'Breakfast', 650, 2300),
  // ── Lunch ──
  SubscriptionPlanCatalogEntry('ln_basic', 'Basic Meals', '🍱', 'Lunch', 700, 2500),
  SubscriptionPlanCatalogEntry('ln_thali', 'Full Thali', '🥙', 'Lunch', 950, 3400),
  SubscriptionPlanCatalogEntry('ln_nonveg', 'Non-Veg Combo', '🍗', 'Lunch', 1100, 3900),
  // ── Dinner ──
  SubscriptionPlanCatalogEntry('dn_light', 'Light Dinner', '🫓', 'Dinner', 500, 1800),
  SubscriptionPlanCatalogEntry('dn_comfort', 'Comfort Dinner', '🍲', 'Dinner', 750, 2700),
  SubscriptionPlanCatalogEntry('dn_premium', 'Premium Dinner', '🥘', 'Dinner', 1000, 3600),
];

const List<String> _kMealOrder = ['Breakfast', 'Lunch', 'Dinner'];

/// One editable menu line — a dish name + how many units go in the pack.
class _MenuItem {
  final TextEditingController name;
  final TextEditingController qty;
  _MenuItem({String name = '', int qty = 1})
      : name = TextEditingController(text: name),
        qty = TextEditingController(text: qty.toString());
  void dispose() {
    name.dispose();
    qty.dispose();
  }
}

class SubscriptionFoodsScreen extends StatelessWidget {
  const SubscriptionFoodsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    final isMobile = MediaQuery.of(context).size.width < 700;

    return StreamBuilder<QuerySnapshot>(
      stream: db.collection('subscription_plans').snapshots(),
      builder: (context, snap) {
        // planId -> saved data (items etc.)
        final saved = <String, Map<String, dynamic>>{};
        for (final d in snap.data?.docs ?? const <QueryDocumentSnapshot>[]) {
          saved[d.id] = (d.data() as Map<String, dynamic>?) ?? {};
        }

        return SingleChildScrollView(
          padding: EdgeInsets.all(isMobile ? 14 : 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Subscription Foods',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              'Set the daily menu for each meal-subscription plan. The dishes '
                  'you list here are what the customer and the delivery partner see '
                  'for that plan. Plan prices are fixed and managed by Bachelor Foods.',
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600, height: 1.4),
            ),
            const SizedBox(height: 20),
            ..._kMealOrder.map((meal) {
              final plans = kSubscriptionPlanCatalog
                  .where((p) => p.mealType == meal)
                  .toList();
              return _MealSection(meal: meal, plans: plans, saved: saved, isMobile: isMobile);
            }),
          ]),
        );
      },
    );
  }
}

class _MealSection extends StatelessWidget {
  final String meal;
  final List<SubscriptionPlanCatalogEntry> plans;
  final Map<String, Map<String, dynamic>> saved;
  final bool isMobile;
  const _MealSection({
    required this.meal,
    required this.plans,
    required this.saved,
    required this.isMobile,
  });

  static const _mealEmoji = {'Breakfast': '🌅', 'Lunch': '🍛', 'Dinner': '🌙'};

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)],
      ),
      child: Column(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: const BoxDecoration(
            color: kOrangeLight,
            borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
          ),
          child: Row(children: [
            Text(_mealEmoji[meal] ?? '🍽️', style: const TextStyle(fontSize: 18)),
            const SizedBox(width: 8),
            Text(meal,
                style: const TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 15, color: kOrangeDark)),
          ]),
        ),
        ...plans.map((p) {
          final data = saved[p.id] ?? const {};
          final items = (data['items'] as List?) ?? const [];
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
                border: Border(top: BorderSide(color: Colors.grey.shade100))),
            child: Row(children: [
              Text(p.emoji, style: const TextStyle(fontSize: 20)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.title,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  const SizedBox(height: 2),
                  Text(
                    items.isEmpty
                        ? 'No menu set yet'
                        : items
                        .map((e) {
                      final m = (e as Map);
                      final q = (m['quantity'] ?? 1);
                      final qn = q is num ? q : num.tryParse('$q') ?? 1;
                      return '${m['name'] ?? ''}${qn > 1 ? ' ×$qn' : ''}';
                    })
                        .where((s) => s.trim().isNotEmpty)
                        .join(', '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: items.isEmpty ? Colors.red.shade400 : Colors.grey.shade600,
                      fontWeight: items.isEmpty ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text('₹${p.weeklyPrice}/week · ₹${p.monthlyPrice}/month',
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                ]),
              ),
              const SizedBox(width: 8),
              Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                // ── NEW — named Menu Options per Weekly/Monthly (the
                // actual customer-facing structure this ticket asks for).
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) => MenuOptionsScreen(plan: p, subscriptionType: 'weekly'))),
                  icon: const Icon(Icons.calendar_view_week_rounded, size: 14),
                  label: const Text('Weekly Menus', style: TextStyle(fontSize: 11)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kOrange,
                    side: const BorderSide(color: kOrange),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    minimumSize: const Size(0, 0),
                  ),
                ),
                const SizedBox(height: 4),
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) => MenuOptionsScreen(plan: p, subscriptionType: 'monthly'))),
                  icon: const Icon(Icons.calendar_month_rounded, size: 14),
                  label: const Text('Monthly Menus', style: TextStyle(fontSize: 11)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kOrange,
                    side: const BorderSide(color: kOrange),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    minimumSize: const Size(0, 0),
                  ),
                ),
              ]),
            ]),
          );
        }),
      ]),
    );
  }

  void _openEditor(BuildContext context, SubscriptionPlanCatalogEntry plan,
      Map<String, dynamic> data) {
    showDialog(
      context: context,
      builder: (_) => _MenuEditorDialog(plan: plan, existing: data),
    );
  }
}

// ══════════════════════════════════════════════
//  Generic dish-list editor — the actual "type dish + qty" UI, decoupled
//  from WHERE it saves to. Used by both the legacy per-plan menu editor
//  below and the new Menu Options screen, so there's one dish-row/
//  duplicate-merge/validation implementation, not two.
// ══════════════════════════════════════════════
class _DishListEditor extends StatefulWidget {
  final String title;
  final String subtitle;
  final List<dynamic> initialItems; // [{name, quantity}]
  final Future<void> Function(List<Map<String, dynamic>> items) onSave;
  const _DishListEditor({
    required this.title,
    required this.subtitle,
    required this.initialItems,
    required this.onSave,
  });

  @override
  State<_DishListEditor> createState() => _DishListEditorState();
}

class _DishListEditorState extends State<_DishListEditor> {
  final List<_MenuItem> _rows = [];
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final raw in widget.initialItems) {
      final m = (raw as Map);
      final q = m['quantity'] ?? 1;
      _rows.add(_MenuItem(
        name: (m['name'] ?? '').toString(),
        qty: q is num ? q.toInt() : (int.tryParse('$q') ?? 1),
      ));
    }
    if (_rows.isEmpty) _rows.add(_MenuItem());
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  void _addRow() => setState(() => _rows.add(_MenuItem()));

  void _removeRow(int i) {
    setState(() {
      _rows[i].dispose();
      _rows.removeAt(i);
      if (_rows.isEmpty) _rows.add(_MenuItem());
    });
  }

  Future<void> _save() async {
    final items = <Map<String, dynamic>>[];
    final indexByName = <String, int>{};
    for (final r in _rows) {
      final name = r.name.text.trim();
      if (name.isEmpty) continue;
      final qty = int.tryParse(r.qty.text.trim());
      if (qty == null || qty <= 0) {
        setState(() => _error = 'Enter a quantity of 1 or more for "$name".');
        return;
      }
      final key = name.toLowerCase();
      final existingIdx = indexByName[key];
      if (existingIdx != null) {
        items[existingIdx]['quantity'] = (items[existingIdx]['quantity'] as int) + qty;
      } else {
        indexByName[key] = items.length;
        items.add({'name': name, 'quantity': qty});
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(items);
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Menu saved${items.isEmpty ? ' (cleared)' : ''}.'),
          backgroundColor: kOrange,
          behavior: SnackBarBehavior.floating,
        ));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(widget.title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(widget.subtitle,
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 320),
            child: SingleChildScrollView(
              child: Column(
                children: List.generate(_rows.length, (i) {
                  final row = _rows[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: row.name,
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'Dish (e.g. Idli / Dosa)',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 64,
                        child: TextField(
                          controller: row.qty,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'Qty',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
                        color: Colors.red.shade400,
                        onPressed: () => _removeRow(i),
                      ),
                    ]),
                  );
                }),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _addRow,
              icon: const Icon(Icons.add_rounded, size: 18, color: kOrange),
              label: const Text('Add dish', style: TextStyle(color: kOrange)),
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(_error!,
                  style: TextStyle(color: Colors.red.shade600, fontSize: 12)),
            ),
          ],
        ]),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          style: ElevatedButton.styleFrom(
              backgroundColor: kOrange, foregroundColor: Colors.white),
          child: _saving
              ? const SizedBox(
              width: 16, height: 16,
              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
              : const Text('Save Menu'),
        ),
      ],
    );
  }
}

// ══════════════════════════════════════════════
//  MENU OPTIONS — the new intermediate layer between a plan tier
//  (Basic/Moderate/Premium) and actual dishes. A Weekly Basic Breakfast
//  plan can now offer several named menus ("Fresh Morning Flavours",
//  "South Indian Morning", …), each with its own dish list, instead of one
//  flat dish list for the whole tier. Stored in `subscription_menu_options`
//  — NOT inside `subscription_plans` — scoped by planId + subscriptionType
//  (weekly/monthly are kept fully separate per Phase 10) + this
//  restaurant's own hotelId (ownership-checked in firestore.rules exactly
//  like products/addons).
// ══════════════════════════════════════════════
class MenuOptionsScreen extends StatelessWidget {
  final SubscriptionPlanCatalogEntry plan;
  final String subscriptionType; // 'weekly' | 'monthly'
  const MenuOptionsScreen({super.key, required this.plan, required this.subscriptionType});

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final label = subscriptionType == 'weekly' ? 'Weekly' : 'Monthly';
    return Scaffold(
      appBar: AppBar(
        title: Text('${plan.title} — $label Menus'),
        backgroundColor: kOrange,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: kOrange,
        onPressed: () => _addMenuOption(context, db, uid),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Menu Option'),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: db.collection('subscription_menu_options')
            .where('hotelId', isEqualTo: uid)
            .where('planId', isEqualTo: plan.id)
            .where('subscriptionType', isEqualTo: subscriptionType)
            .snapshots(),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text(
                snap.error.toString().contains('permission-denied')
                    ? "You don't have permission to manage this menu."
                    : 'Unable to load menu options. Please try again.',
                style: TextStyle(color: Colors.grey.shade500)));
          }
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: kOrange));
          }
          final docs = (snap.data?.docs ?? [])
            ..sort((a, b) => ((a.data() as Map)['sortOrder'] ?? 0)
                .compareTo((b.data() as Map)['sortOrder'] ?? 0));
          if (docs.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.restaurant_menu_rounded, size: 48, color: Colors.grey.shade300),
                  const SizedBox(height: 12),
                  Text('No $label menu options yet for ${plan.title}.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade500)),
                  const SizedBox(height: 4),
                  Text('Tap "New Menu Option" to create one — e.g. "Fresh Morning Flavours".',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade400, fontSize: 12)),
                ]),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
            itemCount: docs.length,
            itemBuilder: (_, i) {
              final doc = docs[i];
              final data = doc.data() as Map<String, dynamic>;
              final items = (data['items'] as List?) ?? const [];
              final isActive = data['isActive'] ?? true;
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
                    Expanded(
                      child: Text(data['name'] ?? '',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    ),
                    Switch(
                      value: isActive,
                      activeColor: kOrange,
                      onChanged: (v) => doc.reference.update({'isActive': v}),
                    ),
                    IconButton(icon: const Icon(Icons.delete_rounded, size: 18),
                        color: Colors.red,
                        onPressed: () => _confirmDelete(context, doc, data['name'] ?? '')),
                  ]),
                  Text(
                    items.isEmpty
                        ? 'No dishes set yet'
                        : items.map((e) {
                      final m = e as Map;
                      final q = m['quantity'] ?? 1;
                      final qn = q is num ? q : num.tryParse('$q') ?? 1;
                      return '${m['name'] ?? ''}${qn > 1 ? ' ×$qn' : ''}';
                    }).join(', '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12,
                        color: items.isEmpty ? Colors.red.shade400 : Colors.grey.shade600),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      onPressed: () => _editDishes(context, doc, data),
                      icon: const Icon(Icons.restaurant_menu_rounded, size: 16),
                      label: Text(items.isEmpty ? 'Set Dishes' : 'Edit Dishes'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kOrange,
                        side: const BorderSide(color: kOrange),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ]),
              );
            },
          );
        },
      ),
    );
  }

  void _editDishes(BuildContext context, QueryDocumentSnapshot doc, Map<String, dynamic> data) {
    showDialog(
      context: context,
      builder: (_) => _DishListEditor(
        title: '${data['name'] ?? ''} — Dishes',
        subtitle: 'Dishes served under this menu option for ${plan.title.toLowerCase()}.',
        initialItems: (data['items'] as List?) ?? const [],
        onSave: (items) => doc.reference.update({
          'items': items,
          'updatedAt': FieldValue.serverTimestamp(),
          'updatedBy': FirebaseAuth.instance.currentUser?.uid ?? '',
        }),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, QueryDocumentSnapshot doc, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete this menu option?'),
        content: Text('"$name" will no longer be selectable by customers.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete', style: TextStyle(color: Colors.red, fontWeight: FontWeight.w700))),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await doc.reference.delete();
      } catch (_) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Unable to delete. Please try again.'), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _addMenuOption(BuildContext context, FirebaseFirestore db, String uid) async {
    final nameCtrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('New Menu Option'),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'e.g. Fresh Morning Flavours',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: kOrange, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx, nameCtrl.text.trim()),
              child: const Text('Create')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    try {
      final existingCount = await db.collection('subscription_menu_options')
          .where('hotelId', isEqualTo: uid)
          .where('planId', isEqualTo: plan.id)
          .where('subscriptionType', isEqualTo: subscriptionType)
          .get();
      await db.collection('subscription_menu_options').add({
        'hotelId': uid,
        'planId': plan.id,
        'subscriptionType': subscriptionType,
        'mealType': plan.mealType,
        'name': name,
        'items': const [],
        'isActive': true,
        'sortOrder': existingCount.docs.length,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': uid,
      });
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Unable to create menu option: $e'), backgroundColor: Colors.red));
    }
  }
}

class _MenuEditorDialog extends StatefulWidget {
  final SubscriptionPlanCatalogEntry plan;
  final Map<String, dynamic> existing;
  const _MenuEditorDialog({required this.plan, required this.existing});

  @override
  State<_MenuEditorDialog> createState() => _MenuEditorDialogState();
}

class _MenuEditorDialogState extends State<_MenuEditorDialog> {
  final _db = FirebaseFirestore.instance;
  final List<_MenuItem> _rows = [];
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final items = (widget.existing['items'] as List?) ?? const [];
    for (final raw in items) {
      final m = (raw as Map);
      final q = m['quantity'] ?? 1;
      _rows.add(_MenuItem(
        name: (m['name'] ?? '').toString(),
        qty: q is num ? q.toInt() : (int.tryParse('$q') ?? 1),
      ));
    }
    if (_rows.isEmpty) _rows.add(_MenuItem());
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  void _addRow() => setState(() => _rows.add(_MenuItem()));

  void _removeRow(int i) {
    setState(() {
      _rows[i].dispose();
      _rows.removeAt(i);
      if (_rows.isEmpty) _rows.add(_MenuItem());
    });
  }

  Future<void> _save() async {
    // Build + validate the item list. Blank rows are dropped silently; a row
    // with a name but a bad quantity is a hard error so nothing silently
    // ships "0 idli". Same dish typed into more than one row (case/whitespace
    // -insensitive) is MERGED into a single entry with combined quantity —
    // previously "dosa" entered three times saved as three separate list
    // entries instead of one dosa ×3, which is what showed up duplicated
    // both here and in the customer app's menu display.
    final items = <Map<String, dynamic>>[];
    final indexByName = <String, int>{};
    for (final r in _rows) {
      final name = r.name.text.trim();
      if (name.isEmpty) continue;
      final qty = int.tryParse(r.qty.text.trim());
      if (qty == null || qty <= 0) {
        setState(() => _error = 'Enter a quantity of 1 or more for "$name".');
        return;
      }
      final key = name.toLowerCase();
      final existingIdx = indexByName[key];
      if (existingIdx != null) {
        items[existingIdx]['quantity'] = (items[existingIdx]['quantity'] as int) + qty;
      } else {
        indexByName[key] = items.length;
        items.add({'name': name, 'quantity': qty});
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _db.collection('subscription_plans').doc(widget.plan.id).set({
        'planId': widget.plan.id,
        'title': widget.plan.title,
        'emoji': widget.plan.emoji,
        'mealType': widget.plan.mealType,
        'weeklyPrice': widget.plan.weeklyPrice,
        'monthlyPrice': widget.plan.monthlyPrice,
        'items': items,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': FirebaseAuth.instance.currentUser?.uid ?? '',
      }, SetOptions(merge: true));
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'Menu saved for ${widget.plan.title}${items.isEmpty ? ' (cleared)' : ''}.'),
          backgroundColor: kOrange,
          behavior: SnackBarBehavior.floating,
        ));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(children: [
        Text(widget.plan.emoji, style: const TextStyle(fontSize: 20)),
        const SizedBox(width: 8),
        Expanded(
          child: Text('${widget.plan.title} — Daily Menu',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        ),
      ]),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'What the kitchen packs for one ${widget.plan.mealType.toLowerCase()} '
                  'delivery on this plan.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 320),
            child: SingleChildScrollView(
              child: Column(
                children: List.generate(_rows.length, (i) {
                  final row = _rows[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: row.name,
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'Dish (e.g. Idli / Dosa)',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 64,
                        child: TextField(
                          controller: row.qty,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'Qty',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
                        color: Colors.red.shade400,
                        onPressed: () => _removeRow(i),
                      ),
                    ]),
                  );
                }),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _addRow,
              icon: const Icon(Icons.add_rounded, size: 18, color: kOrange),
              label: const Text('Add dish', style: TextStyle(color: kOrange)),
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(_error!,
                  style: TextStyle(color: Colors.red.shade600, fontSize: 12)),
            ),
          ],
        ]),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          style: ElevatedButton.styleFrom(
              backgroundColor: kOrange, foregroundColor: Colors.white),
          child: _saving
              ? const SizedBox(
              width: 16, height: 16,
              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
              : const Text('Save Menu'),
        ),
      ],
    );
  }
}