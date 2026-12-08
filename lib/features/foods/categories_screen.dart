import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../main.dart';

// Fixed meal-time slots. Restaurant adds categories/menus under these;
// the customer app uses this same 'mealType' field to filter the menu by time of day.
const List<String> kMealTimes = ['Breakfast', 'Lunch', 'Dinner', 'Snacks/Bakery'];
const Map<String, String> kMealTimeIcons = {
  'Breakfast': '🌅', 'Lunch': '🍛', 'Dinner': '🌙', 'Snacks/Bakery': '🥐',
};

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});
  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;
  @override
  void initState() { super.initState(); _tab = TabController(length: 2, vsync: this); }
  @override
  void dispose() { _tab.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Column(children: [
    Container(color: Colors.white,
        child: TabBar(controller: _tab, indicatorColor: kOrange,
            labelColor: kOrange, unselectedLabelColor: Colors.grey,
            labelStyle: const TextStyle(fontWeight: FontWeight.w700),
            tabs: const [Tab(text: 'Categories'), Tab(text: 'Sub Categories')])),
    const Divider(height: 1, thickness: 1),
    Expanded(child: TabBarView(controller: _tab, children: [
      const _CategoryList(),
      const _SubCategoryList(),
    ])),
  ]);
}

// ── Category List ──
class _CategoryList extends StatefulWidget {
  const _CategoryList();
  @override
  State<_CategoryList> createState() => _CategoryListState();
}

class _CategoryListState extends State<_CategoryList> {
  final _db = FirebaseFirestore.instance;
  String _search = '';

  void _showDialog({DocumentSnapshot? doc, String? presetMealType}) {
    final nameCtrl = TextEditingController(text: doc?.get('name') ?? '');
    final emojiCtrl = TextEditingController(text: doc?.get('emoji') ?? '🍽️');
    String mealType = (doc?.data() as Map<String, dynamic>?)?['mealType'] ?? presetMealType ?? kMealTimes.first;
    bool saving = false;
    String? error;
    showDialog(context: context, builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(doc == null ? 'Add Category' : 'Edit Category',
              style: const TextStyle(fontWeight: FontWeight.w800)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
                value: mealType,
                decoration: InputDecoration(labelText: 'Meal Time',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
                items: kMealTimes.map((m) => DropdownMenuItem(
                    value: m, child: Text('${kMealTimeIcons[m]}  $m'))).toList(),
                onChanged: (v) => setDialogState(() => mealType = v ?? mealType)),
            const SizedBox(height: 12),
            TextField(controller: emojiCtrl, decoration: InputDecoration(
                labelText: 'Emoji Icon', hintText: '🍽️',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)))),
            const SizedBox(height: 12),
            TextField(controller: nameCtrl, decoration: InputDecoration(
                labelText: 'Category Name',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)))),
            if (error != null) ...[
              const SizedBox(height: 10),
              Text(error!, style: const TextStyle(color: Colors.red, fontSize: 12.5)),
            ],
          ]),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
            ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: kOrange, foregroundColor: Colors.white),
                onPressed: saving ? null : () async {
                  final name = nameCtrl.text.trim();
                  if (name.isEmpty) {
                    setDialogState(() => error = 'Please enter a category name.');
                    return;
                  }
                  setDialogState(() { saving = true; error = null; });
                  try {
                    // Duplicate check is scoped to the same meal time — the
                    // same name is fine under a different meal slot.
                    final existing = await _db.collection('categories')
                        .where('mealType', isEqualTo: mealType).get();
                    final isDuplicate = existing.docs.any((d) =>
                    d.id != doc?.id &&
                        (d.data()['name'] ?? '').toString().trim().toLowerCase() == name.toLowerCase());
                    if (isDuplicate) {
                      setDialogState(() { saving = false; error = 'This category already exists for $mealType.'; });
                      return;
                    }
                    if (doc == null) {
                      await _db.collection('categories').add({
                        'name': name, 'emoji': emojiCtrl.text.trim().isEmpty ? '🍽️' : emojiCtrl.text.trim(),
                        'mealType': mealType,
                        'createdAt': FieldValue.serverTimestamp()});
                    } else {
                      await doc.reference.update({'name': name,
                        'emoji': emojiCtrl.text.trim().isEmpty ? '🍽️' : emojiCtrl.text.trim(), 'mealType': mealType});
                    }
                    if (ctx.mounted) Navigator.pop(ctx);
                  } catch (e) {
                    // ✅ FIX — this write had NO try/catch at all: any exception
                    // (permission-denied, network drop, anything) left the
                    // dialog just silently sitting there with no feedback and
                    // no way to know what happened — exactly "Add Category
                    // doesn't work". Now it always resolves to either success
                    // (dialog closes) or a visible retry-able error.
                    final msg = e.toString().contains('permission-denied')
                        ? "You don't have permission to manage categories."
                        : 'Unable to save category. Please try again.';
                    setDialogState(() { saving = false; error = msg; });
                  }
                },
                child: saving
                    ? const SizedBox(width: 16, height: 16,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : Text(doc == null ? 'Add' : 'Update')),
          ],
        )));
  }

  Future<void> _confirmDeleteCategory(DocumentSnapshot doc) async {
    final name = (doc.data() as Map)['name'] ?? 'this category';
    // Don't silently orphan subcategories that still point at this category.
    final dependents = await _db.collection('sub_categories')
        .where('categoryId', isEqualTo: doc.id).get();
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete this category?'),
        content: Text(dependents.docs.isEmpty
            ? '"$name" will be removed permanently.'
            : '"$name" has ${dependents.docs.length} sub-categor${dependents.docs.length == 1 ? 'y' : 'ies'} under it. Deleting it will leave ${dependents.docs.length == 1 ? 'that one' : 'those'} without a parent category.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete', style: TextStyle(color: Colors.red, fontWeight: FontWeight.w700))),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await doc.reference.delete();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Unable to delete category. Please try again.'), backgroundColor: Colors.red));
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
              StreamBuilder<QuerySnapshot>(
                  stream: _db.collection('categories').snapshots(),
                  builder: (_, snap) => Text('Category List   ${snap.data?.docs.length ?? 0}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
              const SizedBox(height: 12),
              TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: InputDecoration(
                      hintText: 'Search by category name...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.grey.shade300)))),
              const SizedBox(height: 12),
              SizedBox(width: double.infinity, child: ElevatedButton.icon(
                  onPressed: () => _showDialog(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add Category'),
                  style: ElevatedButton.styleFrom(backgroundColor: kOrange,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))))),
            ])
          else
            Row(children: [
              StreamBuilder<QuerySnapshot>(
                  stream: _db.collection('categories').snapshots(),
                  builder: (_, snap) => Text('Category List   ${snap.data?.docs.length ?? 0}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
              const Spacer(),
              SizedBox(width: 220, child: TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: InputDecoration(
                      hintText: 'Search by category name...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.grey.shade300))))),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                  onPressed: () => _showDialog(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add Category'),
                  style: ElevatedButton.styleFrom(backgroundColor: kOrange,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)))),
            ]),
          const SizedBox(height: 16),
          Expanded(child: StreamBuilder<QuerySnapshot>(
              stream: _db.collection('categories').snapshots(),
              builder: (_, snap) {
                if (snap.hasError) {
                  final isPermissionDenied = snap.error.toString().contains('permission-denied');
                  return Center(child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                          isPermissionDenied
                              ? "You don't have permission to manage categories."
                              : 'Unable to load categories. Please try again.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey.shade500))));
                }
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator(color: kOrange));
                }
                var docs = snap.data?.docs ?? [];
                if (_search.isNotEmpty) docs = docs.where((d) =>
                    (d.data() as Map)['name'].toString().toLowerCase()
                        .contains(_search.toLowerCase())).toList();
                return ListView(children: kMealTimes.map((mealTime) {
                  final group = docs.where((d) =>
                  ((d.data() as Map)['mealType'] ?? kMealTimes.first) == mealTime).toList();
                  return _mealTimeSection(mealTime, group, isMobile);
                }).toList());
              })),
        ]));
  }

  Widget _mealTimeSection(String mealTime, List<QueryDocumentSnapshot> docs, bool isMobile) =>
      Container(
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)]),
          child: Column(children: [
            Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(color: kOrangeLight,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(14))),
                child: Row(children: [
                  Text(kMealTimeIcons[mealTime] ?? '🍽️', style: const TextStyle(fontSize: 18)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(mealTime,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: kOrangeDark))),
                  Text('${docs.length}', style: TextStyle(color: Colors.grey.shade600,
                      fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(width: 10),
                  GestureDetector(
                      onTap: () => _showDialog(presetMealType: mealTime),
                      child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(color: kOrange, borderRadius: BorderRadius.circular(8)),
                          child: const Icon(Icons.add_rounded, size: 16, color: Colors.white))),
                ])),
            if (docs.isEmpty)
              Padding(padding: const EdgeInsets.all(16),
                  child: Text('No categories added yet',
                      style: TextStyle(color: Colors.grey.shade400, fontSize: 13)))
            else
              ...docs.map((d) {
                final data = d.data() as Map<String, dynamic>;
                return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.grey.shade100))),
                    child: Row(children: [
                      Text(data['emoji'] ?? '🍽️', style: const TextStyle(fontSize: 22)),
                      const SizedBox(width: 10),
                      Expanded(child: Text(data['name'] ?? '',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14))),
                      IconButton(icon: const Icon(Icons.edit_rounded, size: 18),
                          color: kOrange, onPressed: () => _showDialog(doc: d)),
                      IconButton(icon: const Icon(Icons.delete_rounded, size: 18),
                          color: Colors.red, onPressed: () => _confirmDeleteCategory(d)),
                    ]));
              }),
          ]));
}

// ── Sub Category List ──
class _SubCategoryList extends StatefulWidget {
  const _SubCategoryList();
  @override
  State<_SubCategoryList> createState() => _SubCategoryListState();
}

class _SubCategoryListState extends State<_SubCategoryList> {
  final _db = FirebaseFirestore.instance;
  String _search = '';

  void _showDialog({DocumentSnapshot? doc}) {
    final nameCtrl = TextEditingController(text: doc?.get('name') ?? '');
    String categoryId = doc?.get('categoryId') ?? '';
    bool saving = false;
    String? error;
    showDialog(context: context, builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(doc == null ? 'Add Sub Category' : 'Edit Sub Category',
              style: const TextStyle(fontWeight: FontWeight.w800)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            StreamBuilder<QuerySnapshot>(
                stream: _db.collection('categories').snapshots(),
                builder: (_, snap) {
                  final cats = snap.data?.docs ?? [];
                  return DropdownButtonFormField<String>(
                      value: categoryId.isEmpty ? null : categoryId,
                      decoration: InputDecoration(labelText: 'Parent Category',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
                      items: cats.map((c) => DropdownMenuItem(
                          value: c.id, child: Text((c.data() as Map)['name'] ?? ''))).toList(),
                      onChanged: (v) => set(() => categoryId = v ?? ''));
                }),
            const SizedBox(height: 12),
            TextField(controller: nameCtrl, decoration: InputDecoration(
                labelText: 'Sub Category Name',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)))),
            if (error != null) ...[
              const SizedBox(height: 10),
              Text(error!, style: const TextStyle(color: Colors.red, fontSize: 12.5)),
            ],
          ]),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
            ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: kOrange, foregroundColor: Colors.white),
                onPressed: saving ? null : () async {
                  final name = nameCtrl.text.trim();
                  if (categoryId.isEmpty) {
                    set(() => error = 'Please choose a parent category.');
                    return;
                  }
                  if (name.isEmpty) {
                    set(() => error = 'Please enter a sub-category name.');
                    return;
                  }
                  set(() { saving = true; error = null; });
                  try {
                    final existing = await _db.collection('sub_categories')
                        .where('categoryId', isEqualTo: categoryId).get();
                    final isDuplicate = existing.docs.any((d) =>
                    d.id != doc?.id &&
                        (d.data()['name'] ?? '').toString().trim().toLowerCase() == name.toLowerCase());
                    if (isDuplicate) {
                      set(() { saving = false; error = 'This sub-category already exists under the selected category.'; });
                      return;
                    }
                    final catSnap = await _db.collection('categories').doc(categoryId).get();
                    final catName = (catSnap.data() as Map?)?['name'] ?? '';
                    final data = {'name': name, 'categoryId': categoryId, 'categoryName': catName};
                    if (doc == null) await _db.collection('sub_categories').add({...data, 'createdAt': FieldValue.serverTimestamp()});
                    else await doc.reference.update(data);
                    if (ctx.mounted) Navigator.pop(ctx);
                  } catch (e) {
                    // ✅ FIX — same missing try/catch bug as the Categories
                    // dialog: this could fail silently with no feedback at all.
                    final msg = e.toString().contains('permission-denied')
                        ? "You don't have permission to manage sub-categories."
                        : 'Unable to save sub-category. Please try again.';
                    set(() { saving = false; error = msg; });
                  }
                },
                child: saving
                    ? const SizedBox(width: 16, height: 16,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : Text(doc == null ? 'Add' : 'Update')),
          ],
        )));
  }

  Future<void> _confirmDeleteSubCategory(DocumentReference ref, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete this sub-category?'),
        content: Text('"$name" will be removed permanently.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete', style: TextStyle(color: Colors.red, fontWeight: FontWeight.w700))),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.delete();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Unable to delete sub-category. Please try again.'), backgroundColor: Colors.red));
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
              StreamBuilder<QuerySnapshot>(
                  stream: _db.collection('sub_categories').snapshots(),
                  builder: (_, snap) => Text('Sub Category List   ${snap.data?.docs.length ?? 0}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
              const SizedBox(height: 12),
              TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: InputDecoration(hintText: 'Search sub categories...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.grey.shade300)))),
              const SizedBox(height: 12),
              SizedBox(width: double.infinity, child: ElevatedButton.icon(
                  onPressed: () => _showDialog(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add Sub Category'),
                  style: ElevatedButton.styleFrom(backgroundColor: kOrange,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))))),
            ])
          else
            Row(children: [
              StreamBuilder<QuerySnapshot>(
                  stream: _db.collection('sub_categories').snapshots(),
                  builder: (_, snap) => Text('Sub Category List   ${snap.data?.docs.length ?? 0}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
              const Spacer(),
              SizedBox(width: 220, child: TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: InputDecoration(hintText: 'Search sub categories...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.grey.shade300))))),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                  onPressed: () => _showDialog(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add Sub Category'),
                  style: ElevatedButton.styleFrom(backgroundColor: kOrange,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)))),
            ]),
          const SizedBox(height: 16),
          Expanded(child: StreamBuilder<QuerySnapshot>(
              stream: _db.collection('sub_categories').snapshots(),
              builder: (_, snap) {
                if (snap.hasError) {
                  final isPermissionDenied = snap.error.toString().contains('permission-denied');
                  return Center(child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                          isPermissionDenied
                              ? "You don't have permission to manage sub-categories."
                              : 'Unable to load sub-categories. Please try again.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey.shade500))));
                }
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator(color: kOrange));
                }
                var docs = snap.data?.docs ?? [];
                if (_search.isNotEmpty) docs = docs.where((d) =>
                    (d.data() as Map)['name'].toString().toLowerCase()
                        .contains(_search.toLowerCase())).toList();
                if (docs.isEmpty) return Center(child: Text('No sub categories',
                    style: TextStyle(color: Colors.grey.shade500)));
                if (isMobile) {
                  return ListView.builder(
                      itemCount: docs.length,
                      itemBuilder: (_, i) {
                        final data = docs[i].data() as Map<String, dynamic>;
                        return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8)]),
                            child: Row(children: [
                              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(data['name'] ?? '',
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                                Text(data['categoryName'] ?? '',
                                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                              ])),
                              IconButton(icon: const Icon(Icons.edit_rounded, size: 18),
                                  color: kOrange, onPressed: () => _showDialog(doc: docs[i])),
                              IconButton(icon: const Icon(Icons.delete_rounded, size: 18),
                                  color: Colors.red, onPressed: () => _confirmDeleteSubCategory(docs[i].reference, data['name'] ?? 'this sub-category')),
                            ]));
                      });
                }
                return Container(
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)]),
                    child: Column(children: [
                      Container(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          decoration: BoxDecoration(color: Colors.grey.shade50,
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(14))),
                          child: const Row(children: [
                            SizedBox(width: 60, child: Text('SI', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                            Expanded(child: Text('Category', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                            Expanded(child: Text('Sub Category', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                            SizedBox(width: 100, child: Text('Actions', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                          ])),
                      Expanded(child: ListView.builder(
                          itemCount: docs.length,
                          itemBuilder: (_, i) {
                            final data = docs[i].data() as Map<String, dynamic>;
                            return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                                decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.grey.shade100))),
                                child: Row(children: [
                                  SizedBox(width: 60, child: Text('${i + 1}',
                                      style: TextStyle(color: Colors.grey.shade500))),
                                  Expanded(child: Text(data['categoryName'] ?? '',
                                      style: const TextStyle(fontSize: 13))),
                                  Expanded(child: Text(data['name'] ?? '',
                                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                                  Row(children: [
                                    IconButton(icon: const Icon(Icons.edit_rounded, size: 18),
                                        color: kOrange, onPressed: () => _showDialog(doc: docs[i])),
                                    IconButton(icon: const Icon(Icons.delete_rounded, size: 18),
                                        color: Colors.red, onPressed: () => _confirmDeleteSubCategory(docs[i].reference, data['name'] ?? 'this sub-category')),
                                  ]),
                                ]));
                          })),
                    ]));
              })),
        ]));
  }
}