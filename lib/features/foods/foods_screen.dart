import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import '../../main.dart';
import '../../core/localization/app_strings.dart';

class FoodsScreen extends StatefulWidget {
  const FoodsScreen({super.key});
  @override
  State<FoodsScreen> createState() => _FoodsScreenState();
}

class _FoodsScreenState extends State<FoodsScreen> {
  final _db = FirebaseFirestore.instance;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _ensureDefaultCategories();
  }

  // Guarantees Breakfast/Lunch/Snacks/Dinner always exist as selectable
  // categories — a brand-new restaurant with zero categories would
  // otherwise see a completely empty "Add Food" category dropdown. Checks
  // before creating (by name+mealType) so this never duplicates on repeat
  // app opens; only fills in whichever of the four are genuinely missing.
  Future<void> _ensureDefaultCategories() async {
    const defaults = [
      {'name': 'Breakfast', 'mealType': 'Breakfast', 'emoji': '🍳'},
      {'name': 'Lunch', 'mealType': 'Lunch', 'emoji': '🍛'},
      {'name': 'Snacks', 'mealType': 'Snacks', 'emoji': '🍟'},
      {'name': 'Dinner', 'mealType': 'Dinner', 'emoji': '🍽️'},
    ];
    try {
      final existing = await _db.collection('categories').get();
      final haveMealTypes = existing.docs
          .map((d) => (d.data()['mealType'] ?? '').toString())
          .toSet();
      for (final d in defaults) {
        if (haveMealTypes.contains(d['mealType'])) continue;
        await _db.collection('categories').add({
          ...d,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (_) {
      // Non-critical — the dropdown just stays as whatever categories
      // already exist if this couldn't run (e.g. no network yet).
    }
  }

  void _showDialog({DocumentSnapshot? doc}) {
    final nameCtrl = TextEditingController(text: doc?.get('name') ?? '');
    final priceCtrl = TextEditingController(text: doc?.get('price')?.toString() ?? '');
    final descCtrl = TextEditingController(text: doc?.get('description') ?? '');
    String categoryId = (doc?.data() as Map<String, dynamic>?)?['categoryId'] ?? '';
    bool isAvailable = doc?.get('isAvailable') ?? true;
    String imageUrl = (doc?.data() as Map<String, dynamic>?)?['imageUrl'] ?? '';
    bool uploadingImage = false;

    showDialog(context: context, builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(doc == null ? 'Add Food Item' : 'Edit Food Item',
              style: const TextStyle(fontWeight: FontWeight.w800)),
          content: SizedBox(width: 400, child: Column(mainAxisSize: MainAxisSize.min, children: [
            // ── Food photo ──
            Center(child: GestureDetector(
              onTap: uploadingImage ? null : () async {
                final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80);
                if (picked == null) return;
                set(() => uploadingImage = true);
                try {
                  final bytes = await picked.readAsBytes();
                  final ref = FirebaseStorage.instance.ref(
                      'products/${DateTime.now().millisecondsSinceEpoch}_${picked.name}');
                  final task = await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
                  if (task.state != TaskState.success) {
                    throw Exception('Upload did not complete (state: ${task.state})');
                  }
                  final url = await task.ref.getDownloadURL();
                  set(() { imageUrl = url; uploadingImage = false; });
                } catch (e) {
                  set(() => uploadingImage = false);
                  if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(content: Text('Image upload failed: $e')));
                }
              },
              child: Container(
                width: 90, height: 90,
                decoration: BoxDecoration(
                  color: kOrangeLight,
                  borderRadius: BorderRadius.circular(14),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(fit: StackFit.expand, children: [
                  if (imageUrl.isNotEmpty)
                    Image.network(
                      imageUrl,
                      fit: BoxFit.cover,
                      loadingBuilder: (_, child, progress) => progress == null
                          ? child
                          : const Center(child: CircularProgressIndicator(color: kOrange, strokeWidth: 2)),
                      // Image failed to load (CORS on web, bad/expired URL, etc.) —
                      // show a clear broken-image icon instead of a blank box.
                      errorBuilder: (_, __, ___) => const Center(
                          child: Icon(Icons.broken_image_rounded, color: kOrange, size: 24)),
                    )
                  else if (!uploadingImage)
                    const Center(child: Icon(Icons.add_a_photo_rounded, color: kOrange, size: 26)),
                  if (uploadingImage)
                    const Center(child: CircularProgressIndicator(color: kOrange, strokeWidth: 2)),
                  if (imageUrl.isNotEmpty && !uploadingImage)
                    Align(
                      alignment: Alignment.bottomRight,
                      child: Container(
                        margin: const EdgeInsets.all(4),
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                        child: const Icon(Icons.edit_rounded, color: Colors.white, size: 14),
                      ),
                    ),
                ]),
              ),
            )),
            const SizedBox(height: 14),
            TextField(controller: nameCtrl, decoration: InputDecoration(
                labelText: AppStrings.of(context, 'food_name'),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)))),
            const SizedBox(height: 12),
            TextField(controller: priceCtrl, keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: AppStrings.of(context, 'price'),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)))),
            const SizedBox(height: 12),
            TextField(controller: descCtrl, maxLines: 2,
                decoration: InputDecoration(labelText: AppStrings.of(context, 'description'),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)))),
            const SizedBox(height: 12),
            StreamBuilder<QuerySnapshot>(
                stream: _db.collection('categories').snapshots(),
                builder: (_, snap) {
                  final cats = snap.data?.docs ?? [];
                  // ✅ FIX — the dropdown previously listed every category as
                  // one flat list ("Biryani", "Snacks", "Breakfast", …) with
                  // no indication of which meal time each belongs under, so
                  // named categories looked like they were competing with
                  // meal times instead of nesting under them. Grouped by
                  // mealType, in the canonical Breakfast → Lunch → Snacks →
                  // Dinner order, with a labelled "Other" bucket for any
                  // legacy category saved without a mealType at all.
                  const order = ['Breakfast', 'Lunch', 'Snacks', 'Dinner'];
                  final byMeal = <String, List<QueryDocumentSnapshot>>{};
                  for (final c in cats) {
                    final mt = ((c.data() as Map)['mealType'] ?? '').toString().trim();
                    byMeal.putIfAbsent(mt.isEmpty ? 'Other' : mt, () => []).add(c);
                  }
                  final groupOrder = [
                    ...order.where(byMeal.containsKey),
                    ...byMeal.keys.where((k) => !order.contains(k) && k != 'Other'),
                    if (byMeal.containsKey('Other')) 'Other',
                  ];

                  final items = <DropdownMenuItem<String>>[];
                  for (final group in groupOrder) {
                    items.add(DropdownMenuItem(
                      enabled: false,
                      value: '__header_$group',
                      child: Text(group.toUpperCase(),
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800,
                              color: Colors.grey.shade500, letterSpacing: 0.5)),
                    ));
                    for (final c in byMeal[group]!) {
                      final cd = c.data() as Map<String, dynamic>;
                      items.add(DropdownMenuItem(
                        value: c.id,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Text('${cd['emoji'] ?? '🍽️'}  ${cd['name'] ?? ''}'),
                        ),
                      ));
                    }
                  }

                  return DropdownButtonFormField<String>(
                      value: categoryId.isEmpty ? null : categoryId,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: AppStrings.of(context, 'category_meal_time'),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
                      items: items,
                      selectedItemBuilder: (ctx) => items.map((it) {
                        final c = cats.where((c) => c.id == it.value).toList();
                        if (c.isEmpty) return const SizedBox.shrink();
                        final cd = c.first.data() as Map<String, dynamic>;
                        return Align(alignment: Alignment.centerLeft,
                            child: Text('${cd['emoji'] ?? '🍽️'} ${cd['name'] ?? ''}'));
                      }).toList(),
                      onChanged: (v) {
                        if (v == null || v.startsWith('__header_')) return;
                        set(() => categoryId = v);
                      });
                }),
            const SizedBox(height: 12),
            Row(children: [
              const Text('Available:', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(width: 8),
              Switch(value: isAvailable, activeColor: kOrange,
                  onChanged: (v) => set(() => isAvailable = v)),
            ]),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
            ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: kOrange, foregroundColor: Colors.white),
                onPressed: () async {
                  if (categoryId.isEmpty) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(content: Text(AppStrings.of(context, 'select_category'))));
                    return;
                  }
                  // Pull category name + fixed meal time so the customer app can
                  // filter/group this item without an extra lookup.
                  final catSnap = await _db.collection('categories').doc(categoryId).get();
                  final catData = catSnap.data() as Map<String, dynamic>? ?? {};
                  final categoryName = catData['name'] ?? '';
                  final mealType = catData['mealType'] ?? '';

                  // The name this restaurant is listed under in the 'hotels' collection —
                  // must match exactly, since the customer app queries products by hotelName.
                  final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
                  final hotelSnap = await _db.collection('hotels').doc(uid).get();
                  final hotelName = (hotelSnap.data() as Map<String, dynamic>?)?['name'] ?? '';
                  if (hotelName.toString().trim().isEmpty) {
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                          content: Text(AppStrings.of(context, 'set_shop_name_first')),
                          backgroundColor: Colors.redAccent));
                    }
                    return;
                  }

                  final data = {
                    'name': nameCtrl.text, 'price': double.tryParse(priceCtrl.text) ?? 0,
                    'description': descCtrl.text, 'imageUrl': imageUrl,
                    'categoryId': categoryId, 'category': categoryName, 'mealType': mealType,
                    'hotelName': hotelName,
                    // The Firestore rule for 'products' checks ownership via
                    // this exact field — without it, create/update gets
                    // silently rejected as permission-denied.
                    'hotelId': uid,
                    // customer app's Firestore query filters on 'available' (not 'isAvailable') —
                    // keep both in sync so this restaurant's admin toggle still works too.
                    'isAvailable': isAvailable, 'available': isAvailable};
                  if (doc == null) await _db.collection('products').add({...data, 'createdAt': FieldValue.serverTimestamp()});
                  else await doc.reference.update(data);
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Text(doc == null ? 'Add' : 'Update')),
          ],
        )));
  }

  Widget _searchField() => TextField(
      onChanged: (v) => setState(() => _search = v),
      decoration: InputDecoration(
          hintText: AppStrings.of(context, 'search_foods'), hintStyle: const TextStyle(fontSize: 13),
          prefixIcon: const Icon(Icons.search_rounded, size: 18),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: Colors.grey.shade300))));

  Widget _addButton() => ElevatedButton.icon(
      onPressed: () => _showDialog(),
      icon: const Icon(Icons.add_rounded, size: 18),
      label: Text(AppStrings.of(context, 'add_food')),
      style: ElevatedButton.styleFrom(backgroundColor: kOrange,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))));

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 700;
    return Padding(
      padding: EdgeInsets.all(isMobile ? 16 : 24),
      child: Column(children: [
        if (isMobile)
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Foods', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            _searchField(),
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: _addButton()),
          ])
        else
          Row(children: [
            const Text('Foods', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(width: 16),
            SizedBox(width: 250, child: _searchField()),
            const Spacer(),
            _addButton(),
          ]),
        const SizedBox(height: 20),
        Expanded(child: StreamBuilder<QuerySnapshot>(
          stream: _db.collection('products').snapshots(),
          builder: (ctx, snap) {
            final uid = FirebaseAuth.instance.currentUser?.uid;
            var docs = snap.data?.docs ?? [];
            // Only THIS restaurant's own menu — the products collection is
            // shared by every restaurant, so without this the list showed
            // everyone's food items.
            docs = docs.where((d) => (d.data() as Map)['hotelId'] == uid).toList();
            if (_search.isNotEmpty) {
              docs = docs.where((d) => (d.data() as Map)['name']
                  .toString().toLowerCase().contains(_search.toLowerCase())).toList();
            }
            if (docs.isEmpty) return Center(child: Text(AppStrings.of(context, 'no_foods_found'),
                style: TextStyle(color: Colors.grey.shade500)));

            if (isMobile) {
              return ListView.builder(
                  itemCount: docs.length,
                  itemBuilder: (_, i) {
                    final data = docs[i].data() as Map<String, dynamic>;
                    final isAvailable = data['isAvailable'] ?? true;
                    return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8)]),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Container(
                              width: 40, height: 40,
                              margin: const EdgeInsets.only(right: 10),
                              decoration: BoxDecoration(
                                color: kOrangeLight,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: (data['imageUrl'] ?? '').toString().isNotEmpty
                                  ? Image.network(
                                data['imageUrl'],
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_rounded, color: kOrange, size: 16),
                                loadingBuilder: (_, child, progress) => progress == null
                                    ? child
                                    : const Center(child: CircularProgressIndicator(color: kOrange, strokeWidth: 1.5)),
                              )
                                  : const Icon(Icons.restaurant_rounded, color: kOrange, size: 18),
                            ),
                            Expanded(child: Text(data['name'] ?? '',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
                            Switch(value: isAvailable, activeColor: kOrange,
                                onChanged: (v) => docs[i].reference.update({'isAvailable': v, 'available': v})),
                          ]),
                          const SizedBox(height: 4),
                          Row(children: [
                            Text(
                              (data['category'] ?? '').toString().isNotEmpty
                                  ? data['category']
                                  : '⚠️ No category — won\'t show to customers',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: (data['category'] ?? '').toString().isEmpty ? FontWeight.w700 : FontWeight.normal,
                                  color: (data['category'] ?? '').toString().isEmpty ? Colors.red : Colors.grey.shade600),
                            ),
                            const SizedBox(width: 12),
                            Text('₹${data['price'] ?? 0}',
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: kOrange)),
                          ]),
                          const SizedBox(height: 4),
                          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                            IconButton(icon: const Icon(Icons.edit_rounded, size: 18),
                                color: kOrange, onPressed: () => _showDialog(doc: docs[i])),
                            IconButton(icon: const Icon(Icons.delete_rounded, size: 18),
                                color: Colors.red, onPressed: () => docs[i].reference.delete()),
                          ]),
                        ]));
                  });
            }

            return Container(
                decoration: BoxDecoration(color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)]),
                child: Column(children: [
                  Container(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      decoration: BoxDecoration(color: Colors.grey.shade50,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(16))),
                      child: Row(children: [
                        const SizedBox(width: 36, child: Text('#', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280), fontSize: 13))),
                        const Expanded(flex: 3, child: Text('Name', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280), fontSize: 13))),
                        Expanded(flex: 2, child: Text(AppStrings.of(context, 'category'), style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280), fontSize: 13))),
                        Expanded(flex: 1, child: Text(AppStrings.of(context, 'price_label'), style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280), fontSize: 13))),
                        Expanded(flex: 1, child: Text(AppStrings.of(context, 'available'), style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280), fontSize: 13))),
                        const SizedBox(width: 80, child: Text('Actions', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280), fontSize: 13))),
                      ])),
                  Expanded(child: ListView.builder(
                      itemCount: docs.length,
                      itemBuilder: (_, i) {
                        final data = docs[i].data() as Map<String, dynamic>;
                        final isAvailable = data['isAvailable'] ?? true;
                        return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                            decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.grey.shade100))),
                            child: Row(children: [
                              SizedBox(width: 36, child: Text('${i + 1}',
                                  style: TextStyle(color: Colors.grey.shade500, fontSize: 13))),
                              Expanded(flex: 3, child: Row(children: [
                                Container(
                                  width: 32, height: 32,
                                  margin: const EdgeInsets.only(right: 8),
                                  decoration: BoxDecoration(
                                    color: kOrangeLight,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: (data['imageUrl'] ?? '').toString().isNotEmpty
                                      ? Image.network(
                                    data['imageUrl'],
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_rounded, color: kOrange, size: 12),
                                    loadingBuilder: (_, child, progress) => progress == null
                                        ? child
                                        : const Center(child: CircularProgressIndicator(color: kOrange, strokeWidth: 1.5)),
                                  )
                                      : const Icon(Icons.restaurant_rounded, color: kOrange, size: 14),
                                ),
                                Expanded(child: Text(data['name'] ?? '',
                                    maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                              ])),
                              Expanded(flex: 2, child: Text(
                                  (data['category'] ?? '').toString().isNotEmpty ? data['category'] : '⚠️ No category',
                                  style: TextStyle(fontSize: 12,
                                      fontWeight: (data['category'] ?? '').toString().isEmpty ? FontWeight.w700 : FontWeight.normal,
                                      color: (data['category'] ?? '').toString().isEmpty ? Colors.red : Colors.grey.shade600))),
                              Expanded(flex: 1, child: Text('₹${data['price'] ?? 0}',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                              Expanded(flex: 1, child: Switch(value: isAvailable, activeColor: kOrange,
                                  onChanged: (v) => docs[i].reference.update({'isAvailable': v, 'available': v}))),
                              SizedBox(width: 80, child: Row(children: [
                                IconButton(icon: const Icon(Icons.edit_rounded, size: 18),
                                    color: kOrange, onPressed: () => _showDialog(doc: docs[i])),
                                IconButton(icon: const Icon(Icons.delete_rounded, size: 18),
                                    color: Colors.red, onPressed: () => docs[i].reference.delete()),
                              ])),
                            ]));
                      })),
                ]));
          },
        )),
      ]),
    );
  }
}