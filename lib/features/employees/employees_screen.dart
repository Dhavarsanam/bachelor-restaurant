import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../main.dart';
import '../../core/localization/app_strings.dart';

// ══════════════════════════════════════════════
// Employee Role Screen
// ══════════════════════════════════════════════
class EmployeeRoleScreen extends StatefulWidget {
  const EmployeeRoleScreen({super.key});
  @override
  State<EmployeeRoleScreen> createState() => _EmployeeRoleScreenState();
}

class _EmployeeRoleScreenState extends State<EmployeeRoleScreen> {
  final _db = FirebaseFirestore.instance;
  final _nameCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  String _search = '';
  DocumentSnapshot? _editDoc;
  bool _saving = false;
  bool _selectAll = false;

  static const _modules = [
    'Food', 'Order', 'Restaurant setup', 'Addon', 'Wallet', 'Employee',
    'My shop', 'Chat', 'Campaign', 'Reviews', 'Pos', 'Coupon', 'Report',
  ];

  final Set<String> _selectedModules = {};

  // Roles for THIS restaurant only (employee_roles is a shared collection).
  Stream<QuerySnapshot> get _rolesStream => _db.collection('employee_roles')
      .where('restaurantId', isEqualTo: FirebaseAuth.instance.currentUser?.uid)
      .snapshots();

  void _toggleAll(bool val) {
    setState(() {
      _selectAll = val;
      if (val) _selectedModules.addAll(_modules);
      else _selectedModules.clear();
    });
  }

  void _clearForm() {
    _nameCtrl.clear();
    setState(() { _selectedModules.clear(); _selectAll = false; _editDoc = null; });
  }

  void _fillForm(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    _nameCtrl.text = data['name'] ?? '';
    final modules = List<String>.from(data['modules'] ?? []);
    setState(() {
      _selectedModules.clear();
      _selectedModules.addAll(modules);
      _selectAll = _selectedModules.length == _modules.length;
      _editDoc = doc;
    });
  }

  Future<void> _submit() async {
    if (_nameCtrl.text.isEmpty) return;
    setState(() => _saving = true);
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final data = {
      'name': _nameCtrl.text,
      'modules': _selectedModules.toList(),
      'restaurantId': uid,
    };
    if (_editDoc == null) {
      await _db.collection('employee_roles').add({...data, 'createdAt': FieldValue.serverTimestamp()});
    } else {
      await _editDoc!.reference.update(data);
    }
    _clearForm();
    setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

        // ── Role Form ──
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icon(Icons.assignment_rounded, color: kOrange, size: 20),
              SizedBox(width: 8),
              Text('Role Form', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 20),
            const Text('Role name (default)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            const SizedBox(height: 6),
            TextField(controller: _nameCtrl,
                decoration: InputDecoration(hintText: 'Role name example',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: Colors.grey.shade300)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: kOrange, width: 1.5)))),
            const SizedBox(height: 20),
            Row(children: [
              const Text('Module Permission :', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(width: 12),
              Checkbox(value: _selectAll, activeColor: kOrange,
                  onChanged: (v) => _toggleAll(v ?? false)),
              const Text('Select All', style: TextStyle(fontSize: 13)),
            ]),
            const SizedBox(height: 12),
            // Permissions grid
            LayoutBuilder(builder: (ctx, constraints) {
              final crossAxisCount = constraints.maxWidth < 500
                  ? 2 : (constraints.maxWidth < 800 ? 3 : 4);
              return GridView.count(
                  shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: crossAxisCount, childAspectRatio: 3.2,
                  crossAxisSpacing: 8, mainAxisSpacing: 4,
                  children: _modules.map((m) => GestureDetector(
                      onTap: () => setState(() {
                        if (_selectedModules.contains(m)) _selectedModules.remove(m);
                        else _selectedModules.add(m);
                        _selectAll = _selectedModules.length == _modules.length;
                      }),
                      child: Row(children: [
                        Checkbox(value: _selectedModules.contains(m), activeColor: kOrange,
                            onChanged: (v) => setState(() {
                              if (v == true) _selectedModules.add(m);
                              else _selectedModules.remove(m);
                              _selectAll = _selectedModules.length == _modules.length;
                            })),
                        Expanded(child: Text(m, style: const TextStyle(fontSize: 13),
                            overflow: TextOverflow.ellipsis)),
                      ]))).toList());
            }),
            const SizedBox(height: 20),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              OutlinedButton(onPressed: _clearForm,
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.grey,
                      side: BorderSide(color: Colors.grey.shade300),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
                  child: Text(AppStrings.of(context, 'reset'))),
              const SizedBox(width: 12),
              ElevatedButton(onPressed: _saving ? null : _submit,
                  style: ElevatedButton.styleFrom(backgroundColor: kOrange,
                      foregroundColor: Colors.white, elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12)),
                  child: _saving
                      ? const SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : Text(_editDoc == null ? 'Submit' : 'Update',
                      style: const TextStyle(fontWeight: FontWeight.w700))),
            ]),
          ]),
        ),

        const SizedBox(height: 24),

        // ── Roles Table ──
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)]),
          child: Column(children: [
            Padding(padding: const EdgeInsets.all(16),
                child: LayoutBuilder(builder: (ctx, constraints) {
                  final isNarrow = constraints.maxWidth < 500;
                  final title = StreamBuilder<QuerySnapshot>(
                      stream: _rolesStream,
                      builder: (_, snap) => Text('${AppStrings.of(context, 'roles_table')}   ${snap.data?.docs.length ?? 0}',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)));
                  final search = TextField(
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _search = v),
                      decoration: InputDecoration(hintText: AppStrings.of(context, 'search_by_role_name'),
                          prefixIcon: const Icon(Icons.search_rounded, size: 18),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: Colors.grey.shade300))));
                  if (isNarrow) {
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      title, const SizedBox(height: 12), search,
                    ]);
                  }
                  return Row(children: [
                    title, const Spacer(), SizedBox(width: 220, child: search),
                  ]);
                })),
            LayoutBuilder(builder: (ctx, constraints) {
              final isNarrow = constraints.maxWidth < 600;
              if (!isNarrow) {
                return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    decoration: BoxDecoration(color: Colors.grey.shade50,
                        border: Border(top: BorderSide(color: Colors.grey.shade100))),
                    child: Row(children: [
                      const SizedBox(width: 60, child: Text('SI', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                      Expanded(flex: 2, child: Text(AppStrings.of(context, 'role_name'), style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                      Expanded(flex: 4, child: Text(AppStrings.of(context, 'modules'), style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                      Expanded(flex: 2, child: Text(AppStrings.of(context, 'created_at'), style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                      SizedBox(width: 90, child: Text(AppStrings.of(context, 'action'), style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                    ]));
              }
              return const SizedBox.shrink();
            }),
            StreamBuilder<QuerySnapshot>(
                stream: _rolesStream,
                builder: (_, snap) {
                  var docs = (snap.data?.docs ?? []).toList()
                    ..sort((a, b) {
                      final at = (a.data() as Map)['createdAt'];
                      final bt = (b.data() as Map)['createdAt'];
                      final am = at is Timestamp ? at.millisecondsSinceEpoch : 0;
                      final bm = bt is Timestamp ? bt.millisecondsSinceEpoch : 0;
                      return bm.compareTo(am);
                    });
                  if (_search.isNotEmpty) docs = docs.where((d) =>
                      (d.data() as Map)['name'].toString().toLowerCase()
                          .contains(_search.toLowerCase())).toList();
                  if (docs.isEmpty) return Padding(
                      padding: const EdgeInsets.all(32),
                      child: Center(child: Text(AppStrings.of(context, 'no_roles_yet'),
                          style: TextStyle(color: Colors.grey.shade500))));
                  return LayoutBuilder(builder: (ctx, constraints) {
                    final isNarrow = constraints.maxWidth < 600;
                    return Column(children: docs.asMap().entries.map((e) {
                      final data = e.value.data() as Map<String, dynamic>;
                      final modules = List<String>.from(data['modules'] ?? []);
                      DateTime? dt;
                      if (data['createdAt'] is Timestamp) dt = (data['createdAt'] as Timestamp).toDate();
                      if (isNarrow) {
                        return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.grey.shade100))),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Expanded(child: Text(data['name'] ?? '',
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
                                IconButton(icon: const Icon(Icons.edit_rounded, size: 18),
                                    color: kOrange, onPressed: () => _fillForm(e.value)),
                                IconButton(icon: const Icon(Icons.delete_rounded, size: 18),
                                    color: Colors.red, onPressed: () => e.value.reference.delete()),
                              ]),
                              Text(modules.join(', '),
                                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                              const SizedBox(height: 4),
                              Text(dt != null ? DateFormat('dd MMM yyyy').format(dt) : '-',
                                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                            ]));
                      }
                      return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.grey.shade100))),
                          child: Row(children: [
                            SizedBox(width: 60, child: Text('${e.key + 1}',
                                style: TextStyle(color: Colors.grey.shade500))),
                            Expanded(flex: 2, child: Text(data['name'] ?? '',
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                            Expanded(flex: 4, child: Text(modules.join(', '),
                                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                maxLines: 2, overflow: TextOverflow.ellipsis)),
                            Expanded(flex: 2, child: Text(
                                dt != null ? DateFormat('dd MMM yyyy').format(dt) : '-',
                                style: TextStyle(fontSize: 12, color: Colors.grey.shade600))),
                            SizedBox(width: 90, child: Row(children: [
                              IconButton(icon: const Icon(Icons.edit_rounded, size: 18),
                                  color: kOrange, onPressed: () => _fillForm(e.value)),
                              IconButton(icon: const Icon(Icons.delete_rounded, size: 18),
                                  color: Colors.red, onPressed: () => e.value.reference.delete()),
                            ])),
                          ]));
                    }).toList());
                  });
                }),
          ]),
        ),
      ]),
    );
  }
}

// ══════════════════════════════════════════════
// Employees Screen
// ══════════════════════════════════════════════
class EmployeesScreen extends StatefulWidget {
  const EmployeesScreen({super.key});
  @override
  State<EmployeesScreen> createState() => _EmployeesScreenState();
}

class _EmployeesScreenState extends State<EmployeesScreen>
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
            tabs: const [Tab(text: 'Add New Employee'), Tab(text: 'Employee List')])),
    Expanded(child: TabBarView(controller: _tab, children: [
      const _AddEmployeeForm(),
      const _EmployeeList(),
    ])),
  ]);
}

class _AddEmployeeForm extends StatefulWidget {
  const _AddEmployeeForm();
  @override
  State<_AddEmployeeForm> createState() => _AddEmployeeFormState();
}

class _AddEmployeeFormState extends State<_AddEmployeeForm> {
  final _db = FirebaseFirestore.instance;
  final _firstCtrl   = TextEditingController();
  final _lastCtrl    = TextEditingController();
  final _phoneCtrl   = TextEditingController();
  final _emailCtrl   = TextEditingController();
  final _passCtrl    = TextEditingController();
  final _confirmCtrl = TextEditingController();
  String _roleId = '';
  String _imageUrl = '';
  bool _saving = false, _obscure1 = true, _obscure2 = true, _uploadingImage = false;

  void _clear() {
    _firstCtrl.clear(); _lastCtrl.clear(); _phoneCtrl.clear();
    _emailCtrl.clear(); _passCtrl.clear(); _confirmCtrl.clear();
    setState(() { _roleId = ''; _imageUrl = ''; });
  }

  Future<void> _pickImage() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (picked == null) return;
    setState(() => _uploadingImage = true);
    try {
      final bytes = await picked.readAsBytes();
      final ref = FirebaseStorage.instance.ref(
          'employees/${DateTime.now().millisecondsSinceEpoch}_${picked.name}');
      final task = await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
      if (task.state != TaskState.success) throw Exception('Upload failed (${task.state})');
      final url = await task.ref.getDownloadURL();
      if (mounted) setState(() { _imageUrl = url; _uploadingImage = false; });
    } catch (e) {
      if (mounted) {
        setState(() => _uploadingImage = false);
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Image upload failed: $e'), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _submit() async {
    if (_firstCtrl.text.isEmpty || _emailCtrl.text.isEmpty || _passCtrl.text.isEmpty) return;
    if (_passCtrl.text != _confirmCtrl.text) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(AppStrings.of(context, 'passwords_not_match')), backgroundColor: Colors.red));
      return;
    }
    setState(() => _saving = true);
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      await _db.collection('employees').add({
        'firstName': _firstCtrl.text,
        'lastName': _lastCtrl.text,
        'phone': _phoneCtrl.text,
        'email': _emailCtrl.text,
        'roleId': _roleId,
        'imageUrl': _imageUrl,
        'restaurantId': uid,
        'status': 'active',
        'createdAt': FieldValue.serverTimestamp(),
      });
      _clear();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(AppStrings.of(context, 'employee_added_success')),
          backgroundColor: const Color(0xFF27AE60), behavior: SnackBarBehavior.floating));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 700;

    final formCard = Container(
        padding: EdgeInsets.all(isMobile ? 16 : 24),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            Icon(Icons.person_add_rounded, color: kOrange, size: 20),
            SizedBox(width: 8),
            Text('General Information', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 20),
          isMobile
              ? Column(children: [
            _field('First name', _firstCtrl, 'Ex: Sakeef Ameer'),
            const SizedBox(height: 14),
            _field('Last name', _lastCtrl, 'Ex: Prodhan'),
          ])
              : Row(children: [
            Expanded(child: _field('First name', _firstCtrl, 'Ex: Sakeef Ameer')),
            const SizedBox(width: 16),
            Expanded(child: _field('Last name', _lastCtrl, 'Ex: Prodhan')),
          ]),
          const SizedBox(height: 14),
          _field('Phone', _phoneCtrl, 'Enter phone number',
              keyboardType: TextInputType.phone,
              prefix: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                  child: const Text('+91', style: TextStyle(fontWeight: FontWeight.w600)))),
          const SizedBox(height: 14),
          StreamBuilder<QuerySnapshot>(
              stream: _db.collection('employee_roles')
                  .where('restaurantId', isEqualTo: FirebaseAuth.instance.currentUser?.uid)
                  .snapshots(),
              builder: (_, snap) {
                final roles = snap.data?.docs ?? [];
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(AppStrings.of(context, 'role'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                      value: _roleId.isEmpty ? null : _roleId,
                      decoration: InputDecoration(hintText: 'Select Role',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: Colors.grey.shade300))),
                      items: roles.map((r) => DropdownMenuItem(
                          value: r.id,
                          child: Text((r.data() as Map)['name'] ?? ''))).toList(),
                      onChanged: (v) => setState(() => _roleId = v ?? '')),
                ]);
              }),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 16),
          const Row(children: [
            Icon(Icons.account_circle_rounded, color: kOrange, size: 20),
            SizedBox(width: 8),
            Text('Account Info', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 16),
          _field('Email', _emailCtrl, 'Ex: ex@gmail.com',
              keyboardType: TextInputType.emailAddress),
          const SizedBox(height: 14),
          isMobile
              ? Column(children: [
            _passField(_passCtrl, 'Password', _obscure1,
                    () => setState(() => _obscure1 = !_obscure1)),
            const SizedBox(height: 14),
            _passField(_confirmCtrl, 'Confirm Password', _obscure2,
                    () => setState(() => _obscure2 = !_obscure2)),
          ])
              : Row(children: [
            Expanded(child: _passField(_passCtrl, 'Password', _obscure1,
                    () => setState(() => _obscure1 = !_obscure1))),
            const SizedBox(width: 16),
            Expanded(child: _passField(_confirmCtrl, 'Confirm Password', _obscure2,
                    () => setState(() => _obscure2 = !_obscure2))),
          ]),
          const SizedBox(height: 24),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            OutlinedButton(onPressed: _clear,
                style: OutlinedButton.styleFrom(foregroundColor: Colors.grey,
                    side: BorderSide(color: Colors.grey.shade300),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
                child: Text(AppStrings.of(context, 'reset'))),
            const SizedBox(width: 12),
            ElevatedButton(onPressed: _saving ? null : _submit,
                style: ElevatedButton.styleFrom(backgroundColor: kOrange,
                    foregroundColor: Colors.white, elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12)),
                child: _saving
                    ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text('Submit', style: TextStyle(fontWeight: FontWeight.w700))),
          ]),
        ]));

    final imageCard = Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Employee image', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        Text('Ratio (1:1)', style: TextStyle(color: Colors.orange.shade400, fontSize: 12)),
        const SizedBox(height: 12),
        Container(height: 140, width: double.infinity,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade300)),
            child: _uploadingImage
                ? const Center(child: CircularProgressIndicator(color: kOrange, strokeWidth: 2))
                : _imageUrl.isNotEmpty
                    ? Image.network(_imageUrl, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Center(
                            child: Icon(Icons.broken_image_rounded, size: 40, color: Colors.grey.shade400)))
                    : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.person_rounded, size: 48, color: Colors.grey.shade400),
                      ])),
        const SizedBox(height: 12),
        Text(AppStrings.of(context, 'employee_image_size'),
            style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
        const SizedBox(height: 8),
        SizedBox(width: double.infinity,
            child: OutlinedButton.icon(
                onPressed: _uploadingImage ? null : _pickImage,
                icon: const Icon(Icons.upload_rounded, size: 16),
                label: Text(AppStrings.of(context, 'browse')),
                style: OutlinedButton.styleFrom(foregroundColor: kOrange,
                    side: const BorderSide(color: kOrange),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))))),
      ]),
    );

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 16 : 24),
      child: isMobile
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        formCard,
        const SizedBox(height: 20),
        imageCard,
      ])
          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: 3, child: formCard),
        const SizedBox(width: 20),
        SizedBox(width: 220, child: imageCard),
      ]),
    );
  }

  Widget _field(String label, TextEditingController ctrl, String hint,
      {TextInputType? keyboardType, Widget? prefix}) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        const SizedBox(height: 6),
        TextField(controller: ctrl, keyboardType: keyboardType,
            decoration: InputDecoration(hintText: hint, prefix: prefix,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: Colors.grey.shade300)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: kOrange, width: 1.5)))),
      ]);

  Widget _passField(TextEditingController ctrl, String label, bool obscure, VoidCallback toggle) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        const SizedBox(height: 6),
        TextField(controller: ctrl, obscureText: obscure,
            decoration: InputDecoration(hintText: 'Ex: 8+ Character',
                suffixIcon: IconButton(icon: Icon(obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18),
                    onPressed: toggle),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: Colors.grey.shade300)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: kOrange, width: 1.5)))),
      ]);
}

class _EmployeeList extends StatelessWidget {
  const _EmployeeList();
  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    return StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection('employees')
            .where('restaurantId', isEqualTo: uid).snapshots(),
        builder: (ctx, snap) {
          final docs = snap.data?.docs ?? [];
          if (docs.isEmpty) return Center(child: Column(
              mainAxisAlignment: MainAxisAlignment.center, children: [
            const Text('👥', style: TextStyle(fontSize: 48)),
            const SizedBox(height: 12),
            Text('No employees yet', style: TextStyle(color: Colors.grey.shade500, fontSize: 16)),
          ]));
          final isMobile = MediaQuery.of(context).size.width < 700;
          if (isMobile) {
            return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: docs.length,
                itemBuilder: (_, i) {
                  final data = docs[i].data() as Map<String, dynamic>;
                  final isActive = data['status'] == 'active';
                  return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8)]),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text('${data['firstName']} ${data['lastName']}',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
                          Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                  color: isActive ? const Color(0xFFE8F5E9) : Colors.grey.shade100,
                                  borderRadius: BorderRadius.circular(8)),
                              child: Text(isActive ? 'ACTIVE' : 'INACTIVE',
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700,
                                      color: isActive ? const Color(0xFF27AE60) : Colors.grey))),
                          IconButton(icon: const Icon(Icons.delete_rounded, size: 18),
                              color: Colors.red, onPressed: () => docs[i].reference.delete()),
                        ]),
                        Text(data['email'] ?? '',
                            style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                        Text(data['phone'] ?? '-', style: const TextStyle(fontSize: 13)),
                      ]));
                });
          }
          return Padding(
              padding: const EdgeInsets.all(20),
              child: Container(
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)]),
                  child: Column(children: [
                    Container(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        decoration: BoxDecoration(color: Colors.grey.shade50,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(14))),
                        child: const Row(children: [
                          SizedBox(width: 40, child: Text('#', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                          Expanded(flex: 2, child: Text('Name', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                          Expanded(flex: 2, child: Text('Email', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                          Expanded(child: Text('Phone', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                          Expanded(child: Text('Status', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                          SizedBox(width: 80, child: Text('Action', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B7280)))),
                        ])),
                    ...docs.asMap().entries.map((e) {
                      final data = e.value.data() as Map<String, dynamic>;
                      final isActive = data['status'] == 'active';
                      return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.grey.shade100))),
                          child: Row(children: [
                            SizedBox(width: 40, child: Text('${e.key + 1}',
                                style: TextStyle(color: Colors.grey.shade500))),
                            Expanded(flex: 2, child: Text('${data['firstName']} ${data['lastName']}',
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                            Expanded(flex: 2, child: Text(data['email'] ?? '',
                                style: TextStyle(fontSize: 12, color: Colors.grey.shade600))),
                            Expanded(child: Text(data['phone'] ?? '-',
                                style: const TextStyle(fontSize: 13))),
                            Expanded(child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                    color: isActive ? const Color(0xFFE8F5E9) : Colors.grey.shade100,
                                    borderRadius: BorderRadius.circular(8)),
                                child: Text(isActive ? 'ACTIVE' : 'INACTIVE',
                                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700,
                                        color: isActive ? const Color(0xFF27AE60) : Colors.grey)))),
                            SizedBox(width: 80, child: Row(children: [
                              IconButton(icon: const Icon(Icons.delete_rounded, size: 18),
                                  color: Colors.red, onPressed: () => e.value.reference.delete()),
                            ])),
                          ]));
                    }),
                  ])));
        });
  }
}