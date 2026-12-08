import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../main.dart';

class AddonsScreen extends StatefulWidget {
  const AddonsScreen({super.key});
  @override
  State<AddonsScreen> createState() => _AddonsScreenState();
}

class _AddonsScreenState extends State<AddonsScreen> {
  final _db = FirebaseFirestore.instance;
  final _nameCtrl  = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _stockCtrl = TextEditingController();
  String _stockType = 'Unlimited';
  String _search = '';
  DocumentSnapshot? _editDoc;
  bool _saving = false;

  void _fillForm(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    _nameCtrl.text  = data['name'] ?? '';
    _priceCtrl.text = data['price']?.toString() ?? '';
    _stockType      = data['stockType'] ?? 'Unlimited';
    _stockCtrl.text = data['stock']?.toString() ?? '';
    setState(() => _editDoc = doc);
  }

  void _clearForm() {
    _nameCtrl.clear(); _priceCtrl.clear(); _stockCtrl.clear();
    setState(() { _editDoc = null; _stockType = 'Unlimited'; _formError = null; });
  }

  Future<void> _confirmDelete(DocumentReference ref, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete this addon?'),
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
          content: Text('Unable to delete addon. Please try again.'), backgroundColor: Colors.red));
    }
  }

  String? _formError;

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final priceText = _priceCtrl.text.trim();

    if (name.isEmpty) {
      setState(() => _formError = 'Please enter a name.');
      return;
    }
    final price = double.tryParse(priceText);
    if (priceText.isEmpty || price == null || price < 0) {
      setState(() => _formError = 'Please enter a valid price.');
      return;
    }
    if (_stockType == 'Limited' &&
        (int.tryParse(_stockCtrl.text.trim()) == null ||
            int.parse(_stockCtrl.text.trim()) < 0)) {
      setState(() => _formError = 'Please enter a valid stock quantity.');
      return;
    }

    setState(() {
      _saving = true;
      _formError = null;
    });
    final data = {
      'name': name,
      'price': price,
      'stockType': _stockType,
      'stock': _stockType == 'Unlimited' ? 'Unlimited' : (int.tryParse(_stockCtrl.text.trim()) ?? 0),
    };
    try {
      if (_editDoc == null) {
        // ✅ FIX — hotelId was never stamped on new addons, so every
        // restaurant's addon list showed every OTHER restaurant's addons
        // too (same data-leak pattern found in Orders/Wallet/Payments/POS),
        // and any restaurant could edit/delete any other restaurant's addon.
        final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
        await _db.collection('addons').add({...data, 'hotelId': uid, 'createdAt': FieldValue.serverTimestamp()});
      } else {
        await _editDoc!.reference.update(data);
      }
      _clearForm();
    } catch (e) {
      // ✅ FIX — this call had no try/catch at all: any exception (a
      // permission-denied, a dropped connection, anything) left `_saving`
      // stuck at true forever with no way to recover except restarting the
      // app — exactly the permanently-spinning Add button in the report.
      if (mounted) {
        final msg = e.toString().contains('permission-denied')
            ? "You don't have permission to manage addons."
            : 'Unable to save addon. Please try again.';
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(msg), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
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
    final isMobile = MediaQuery.of(context).size.width < 700;
    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 16 : 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // ── Add/Edit Form ──
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.add_circle_outline_rounded, color: kOrange, size: 20),
              const SizedBox(width: 8),
              Text(_editDoc == null ? 'Add New Addon' : 'Edit Addon',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 20),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Name', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                const SizedBox(height: 6),
                TextField(controller: _nameCtrl, decoration: InputDecoration(
                    hintText: 'Ex: Water',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: Colors.grey.shade300)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: kOrange, width: 1.5)))),
              ])),
              const SizedBox(width: 16),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Price', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                const SizedBox(height: 6),
                TextField(controller: _priceCtrl, keyboardType: TextInputType.number,
                    decoration: InputDecoration(hintText: 'Ex: 100.00',
                        prefixText: '₹ ',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: Colors.grey.shade300)),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: kOrange, width: 1.5)))),
              ])),
            ]),
            const SizedBox(height: 16),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Stock Type', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                    value: _stockType,
                    decoration: InputDecoration(
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: Colors.grey.shade300))),
                    items: ['Unlimited', 'Limited'].map((s) =>
                        DropdownMenuItem(value: s, child: Text(s))).toList(),
                    onChanged: (v) => setState(() => _stockType = v ?? 'Unlimited')),
              ])),
              if (_stockType == 'Limited') ...[
                const SizedBox(width: 16),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Stock Quantity', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  const SizedBox(height: 6),
                  TextField(controller: _stockCtrl, keyboardType: TextInputType.number,
                      decoration: InputDecoration(hintText: 'Enter quantity',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: Colors.grey.shade300)))),
                ])),
              ] else
                const Expanded(child: SizedBox()),
            ]),
            const SizedBox(height: 20),
            if (_formError != null) ...[
              Text(_formError!, style: const TextStyle(color: Colors.red, fontSize: 12.5, fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
            ],
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              OutlinedButton(onPressed: _clearForm,
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.grey,
                      side: BorderSide(color: Colors.grey.shade300),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                  child: const Text('Reset')),
              const SizedBox(width: 12),
              ElevatedButton(onPressed: _saving ? null : _submit,
                  style: ElevatedButton.styleFrom(backgroundColor: kOrange,
                      foregroundColor: Colors.white, elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                  child: _saving
                      ? const SizedBox(width: 16, height: 16,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : Text(_editDoc == null ? 'Submit' : 'Update')),
            ]),
          ]),
        ),

        const SizedBox(height: 24),

        // ── Addon List ──
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)]),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: StreamBuilder<QuerySnapshot>(
                stream: _db.collection('addons').where('hotelId', isEqualTo: FirebaseAuth.instance.currentUser?.uid).snapshots(),
                builder: (_, snap) {
                  final countText = 'Addon List   ${snap.data?.docs.length ?? 0}';
                  final searchField = TextField(
                    onChanged: (v) => setState(() => _search = v),
                    decoration: InputDecoration(
                        hintText: 'Search by Addon Name...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: Colors.grey.shade300))),
                  );
                  if (isMobile) {
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(countText, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 10),
                      searchField,
                    ]);
                  }
                  return Row(children: [
                    Text(countText, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    const Spacer(),
                    SizedBox(width: 250, child: searchField),
                  ]);
                },
              ),
            ),
            if (!isMobile)
              Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  decoration: BoxDecoration(color: Colors.grey.shade50,
                      border: Border(top: BorderSide(color: Colors.grey.shade100))),
                  child: const Row(children: [
                    SizedBox(width: 60, child: Text('SI', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                    Expanded(flex: 3, child: Text('Name', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                    Expanded(flex: 2, child: Text('Price', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                    Expanded(flex: 2, child: Text('Stock Type', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                    Expanded(flex: 2, child: Text('Stock', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                    SizedBox(width: 90, child: Text('Action', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                  ])),
            StreamBuilder<QuerySnapshot>(
                stream: _db.collection('addons').where('hotelId', isEqualTo: FirebaseAuth.instance.currentUser?.uid).snapshots(),
                builder: (_, snap) {
                  if (snap.hasError) {
                    final isPermissionDenied = snap.error.toString().contains('permission-denied');
                    return Padding(
                        padding: const EdgeInsets.all(32),
                        child: Center(child: Text(
                            isPermissionDenied
                                ? "You don't have permission to manage addons."
                                : 'Unable to load addons. Please try again.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey.shade500))));
                  }
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: CircularProgressIndicator(color: kOrange)));
                  }
                  var docs = snap.data?.docs ?? [];
                  if (_search.isNotEmpty) docs = docs.where((d) =>
                      (d.data() as Map)['name'].toString().toLowerCase()
                          .contains(_search.toLowerCase())).toList();
                  if (docs.isEmpty) return Padding(
                      padding: const EdgeInsets.all(32),
                      child: Center(child: Text('No addons yet',
                          style: TextStyle(color: Colors.grey.shade500))));

                  // ── Mobile: card list (no cramped table columns) ──
                  if (isMobile) {
                    return Column(children: docs.asMap().entries.map((e) {
                      final data = e.value.data() as Map<String, dynamic>;
                      return Container(
                        margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(child: Text(data['name'] ?? '',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
                            Text('₹${data['price'] ?? 0}',
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: kOrange)),
                          ]),
                          const SizedBox(height: 6),
                          Row(children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: Colors.grey.shade300)),
                              child: Text(data['stockType'] ?? 'Unlimited',
                                  style: TextStyle(fontSize: 11, color: Colors.grey.shade700)),
                            ),
                            const SizedBox(width: 8),
                            Text('Stock: ${data['stock']?.toString() ?? 'Unlimited'}',
                                style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                            const Spacer(),
                            IconButton(icon: const Icon(Icons.edit_rounded, size: 18),
                                color: kOrange, padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                onPressed: () => _fillForm(e.value)),
                            IconButton(icon: const Icon(Icons.delete_rounded, size: 18),
                                color: Colors.red, padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                onPressed: () => _confirmDelete(e.value.reference, data['name'] ?? 'this addon')),
                          ]),
                        ]),
                      );
                    }).toList());
                  }

                  // ── Desktop: table rows ──
                  return Column(children: docs.asMap().entries.map((e) {
                    final data = e.value.data() as Map<String, dynamic>;
                    return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.grey.shade100))),
                        child: Row(children: [
                          SizedBox(width: 60, child: Text('${e.key + 1}',
                              style: TextStyle(color: Colors.grey.shade500))),
                          Expanded(flex: 3, child: Text(data['name'] ?? '',
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                          Expanded(flex: 2, child: Text('₹${data['price'] ?? 0}',
                              style: const TextStyle(fontSize: 13))),
                          Expanded(flex: 2, child: Text(data['stockType'] ?? 'Unlimited',
                              style: TextStyle(fontSize: 13, color: Colors.grey.shade600))),
                          Expanded(flex: 2, child: Text(data['stock']?.toString() ?? 'Unlimited',
                              style: TextStyle(fontSize: 13, color: Colors.grey.shade600))),
                          SizedBox(width: 90, child: Row(children: [
                            IconButton(icon: const Icon(Icons.edit_rounded, size: 18),
                                color: kOrange, onPressed: () => _fillForm(e.value)),
                            IconButton(icon: const Icon(Icons.delete_rounded, size: 18),
                                color: Colors.red, onPressed: () => _confirmDelete(e.value.reference, data['name'] ?? 'this addon')),
                          ])),
                        ]));
                  }).toList());
                }),
            if (isMobile) const SizedBox(height: 6),
          ]),
        ),
      ]),
    );
  }
}