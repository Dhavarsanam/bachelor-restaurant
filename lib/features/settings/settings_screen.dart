import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/localization/app_strings.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import '../../main.dart';
import '../auth/login_screen.dart';
import 'map_address_picker_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;
  @override
  void initState() { super.initState(); _tab = TabController(length: 3, vsync: this); }
  @override
  void dispose() { _tab.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Column(children: [
    Container(color: Colors.white,
        child: TabBar(controller: _tab, indicatorColor: kOrange,
            labelColor: kOrange, unselectedLabelColor: Colors.grey,
            labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            tabs: const [
              Tab(text: 'Restaurant Config'),
              Tab(text: 'My Shop'),
              Tab(text: 'Profile'),
            ])),
    Expanded(child: TabBarView(controller: _tab, children: [
      const _RestaurantConfig(),
      const _MyShop(),
      const _ProfileSettings(),
    ])),
  ]);
}

// ══════════════════════════════════════════════
// Tab 1 — Restaurant Config
// ══════════════════════════════════════════════
class _RestaurantConfig extends StatefulWidget {
  const _RestaurantConfig({super.key});
  @override
  State<_RestaurantConfig> createState() => _RestaurantConfigState();
}

class _RestaurantConfigState extends State<_RestaurantConfig> {
  final _db = FirebaseFirestore.instance;
  final _nameCtrl     = TextEditingController();
  final _phoneCtrl    = TextEditingController();
  final _addressCtrl  = TextEditingController();
  final _minOrderCtrl = TextEditingController(text: '0');
  final _gstCtrl      = TextEditingController(text: '0');
  final _metaTitleCtrl = TextEditingController();
  final _metaDescCtrl  = TextEditingController();
  double? _hotelLat;
  double? _hotelLng;

  bool _isOpen = true, _gstEnabled = false, _loading = true, _saving = false;
  bool _uploadingImage = false;
  String _imageUrl = '';
  List<String> _cuisines = [];
  List<String> _characteristics = [];

  // Snapshot of every editable field right after load (and again right
  // after a successful save) — lets the "Discard changes?" prompt in
  // EditShopScreen know whether there's actually anything to lose.
  String _initialSignature = '';
  bool get hasUnsavedChanges =>
      _initialSignature.isNotEmpty && _signature() != _initialSignature;
  String _signature() => [
    _nameCtrl.text, _phoneCtrl.text, _addressCtrl.text,
    _hotelLat?.toString() ?? '', _hotelLng?.toString() ?? '',
    _minOrderCtrl.text, _gstCtrl.text,
    _metaTitleCtrl.text, _metaDescCtrl.text,
    _isOpen.toString(), _gstEnabled.toString(), _imageUrl,
    _cuisines.join(','), _characteristics.join(','),
    _schedule.entries
        .map((e) => '${e.key}:${e.value.map((s) => '${s['open']}-${s['close']}').join('|')}')
        .join(';'),
  ].join('§');

  // Opening hours: {day: [{open: '09:00', close: '21:00'}]}
  final Map<String, List<Map<String, String>>> _schedule = {
    'Monday': [], 'Tuesday': [], 'Wednesday': [], 'Thursday': [],
    'Friday': [], 'Saturday': [], 'Sunday': [],
  };

  static const _cuisineOptions = ['South Indian', 'North Indian', 'Chinese',
    'Italian', 'Continental', 'Fast Food', 'Bakery', 'Beverages', 'Desserts'];
  static const _charOptions = ['Breakfast', 'Lunch', 'Dinner', 'Snacks',
    'Pizza', 'Biryani', 'Thali', 'Rolls', 'Pasta'];

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final snap = await _db.collection('hotels').doc(uid).get();
    if (snap.exists) {
      final d = snap.data()!;
      _nameCtrl.text     = d['name'] ?? '';
      _phoneCtrl.text    = d['phone'] ?? '';
      _addressCtrl.text  = d['address'] ?? '';
      _hotelLat = (d['hotelLat'] as num?)?.toDouble();
      _hotelLng = (d['hotelLng'] as num?)?.toDouble();
      _minOrderCtrl.text = d['minOrder']?.toString() ?? '0';
      _gstCtrl.text      = d['gst']?.toString() ?? '0';
      _metaTitleCtrl.text = d['metaTitle'] ?? '';
      _metaDescCtrl.text  = d['metaDescription'] ?? '';
      _gstEnabled        = d['gstEnabled'] ?? false;
      _imageUrl          = d['imageUrl'] ?? '';
      _cuisines          = List<String>.from(d['cuisines'] ?? []);
      _characteristics   = List<String>.from(d['characteristics'] ?? []);

      // Load schedule
      final scheduleData = d['schedule'] as Map<String, dynamic>? ?? {};
      for (final day in _schedule.keys) {
        final slots = (scheduleData[day] as List?) ?? [];
        _schedule[day] = slots.map((s) =>
        {'open': s['open']?.toString() ?? '', 'close': s['close']?.toString() ?? ''}).toList();
      }
      setState(() { _isOpen = d['isOpen'] ?? true; _loading = false; });
      _initialSignature = _signature();
    } else setState(() => _loading = false);
  }

  Future<void> _pickAndUploadImage() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (picked == null) return;
    setState(() => _uploadingImage = true);
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      final bytes = await picked.readAsBytes();
      final ref = FirebaseStorage.instance.ref('hotels/$uid/profile.jpg');
      final task = await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
      if (task.state != TaskState.success) {
        throw Exception('Upload did not complete (state: ${task.state})');
      }
      final url = await task.ref.getDownloadURL();
      setState(() { _imageUrl = url; _uploadingImage = false; });
      // Persist immediately so the photo shows up even if the user
      // navigates away before tapping Save.
      await _db.collection('hotels').doc(uid).set(
          {'imageUrl': url}, SetOptions(merge: true));
    } catch (e) {
      setState(() => _uploadingImage = false);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Image upload failed: $e'), backgroundColor: Colors.red));
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    // The customer app's HotelModel reads 'location'/'open'/'category'/'description'
    // (not 'address'/'isOpen') — write both so this restaurant-app screen keeps
    // working as before *and* the customer app can actually display the hotel.
    await _db.collection('hotels').doc(uid).set({
      'name': _nameCtrl.text, 'phone': _phoneCtrl.text,
      'address': _addressCtrl.text, 'location': _addressCtrl.text,
      'hotelLat': _hotelLat, 'hotelLng': _hotelLng,
      'isOpen': _isOpen, 'open': _isOpen,
      'imageUrl': _imageUrl,
      'category': _cuisines.isNotEmpty ? _cuisines.first : '',
      'description': _metaDescCtrl.text,
      'minOrder': double.tryParse(_minOrderCtrl.text) ?? 0,
      'gst': double.tryParse(_gstCtrl.text) ?? 0,
      'gstEnabled': _gstEnabled,
      'cuisines': _cuisines,
      'characteristics': _characteristics,
      'metaTitle': _metaTitleCtrl.text,
      'metaDescription': _metaDescCtrl.text,
      'schedule': _schedule,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    setState(() => _saving = false);
    _initialSignature = _signature(); // just saved — nothing left to discard
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Shop details updated successfully.'),
            backgroundColor: Color(0xFF27AE60), behavior: SnackBarBehavior.floating));
  }

  Future<void> _pickTime(String day, int idx, bool isOpen) async {
    final current = isOpen
        ? _schedule[day]![idx]['open']!
        : _schedule[day]![idx]['close']!;
    final parts = current.split(':');
    final initial = TimeOfDay(
        hour: int.tryParse(parts.isNotEmpty ? parts[0] : '9') ?? 9,
        minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0);
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null) {
      setState(() {
        final time = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
        if (isOpen) _schedule[day]![idx]['open'] = time;
        else _schedule[day]![idx]['close'] = time;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator(color: kOrange));
    final wide = MediaQuery.of(context).size.width >= 800;
    return SingleChildScrollView(
        padding: EdgeInsets.all(wide ? 24 : 14),
        child: Center(child: SizedBox(
          width: wide ? 750 : double.infinity,
          child: Column(children: [

            // ── Basic Info ──
            _card('Basic Information', [
              Center(child: GestureDetector(
                onTap: _uploadingImage ? null : _pickAndUploadImage,
                child: Container(
                  width: 96, height: 96,
                  decoration: BoxDecoration(
                    color: kOrangeLight,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _uploadingImage
                      ? const Center(child: CircularProgressIndicator(color: kOrange, strokeWidth: 2))
                      : Stack(fit: StackFit.expand, children: [
                    if (_imageUrl.isNotEmpty)
                      Image.network(
                        _imageUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Center(
                            child: Icon(Icons.broken_image_rounded, color: kOrange, size: 28)),
                        loadingBuilder: (_, child, progress) => progress == null
                            ? child
                            : const Center(child: CircularProgressIndicator(color: kOrange, strokeWidth: 2)),
                      )
                    else
                      const Center(child: Icon(Icons.storefront_rounded, color: kOrange, size: 32)),
                    Align(
                      alignment: Alignment.bottomRight,
                      child: Container(
                        margin: const EdgeInsets.all(4),
                        padding: const EdgeInsets.all(5),
                        decoration: const BoxDecoration(color: kOrange, shape: BoxShape.circle),
                        child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 14),
                      ),
                    ),
                  ]),
                ),
              )),
              const SizedBox(height: 6),
              Center(child: Text('Shop photo — shown to customers',
                  style: TextStyle(color: Colors.grey.shade500, fontSize: 11))),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: _labeled('Restaurant Name', _nameCtrl, 'Enter name', Icons.restaurant_rounded)),
                const SizedBox(width: 16),
                Expanded(child: _labeled('Phone', _phoneCtrl, 'Enter phone', Icons.phone_rounded)),
              ]),
              const SizedBox(height: 14),
              _labeled('Address', _addressCtrl, 'Enter address', Icons.location_on_rounded, maxLines: 2),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await Navigator.push<PickedAddress>(
                      context,
                      MaterialPageRoute(builder: (_) => MapAddressPickerScreen(
                          initialLat: _hotelLat, initialLng: _hotelLng)),
                    );
                    if (picked != null && mounted) {
                      setState(() {
                        _addressCtrl.text = picked.address;
                        _hotelLat = picked.lat;
                        _hotelLng = picked.lng;
                      });
                    }
                  },
                  icon: Icon(_hotelLat != null ? Icons.edit_location_alt_rounded : Icons.add_location_alt_rounded,
                      color: kOrange, size: 18),
                  label: Text(_hotelLat != null ? 'Update Shop Location on Map' : 'Set Shop Location on Map',
                      style: const TextStyle(color: kOrange, fontWeight: FontWeight.w700, fontSize: 13)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: kOrange, width: 1.2),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 16),

            // ── Order Settings ──
            _card('Order Settings', [
              Row(children: [
                Expanded(child: _labeled('Minimum Order Amount', _minOrderCtrl, '0', Icons.currency_rupee_rounded)),
                const SizedBox(width: 16),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('GST', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  const SizedBox(height: 6),
                  Row(children: [
                    Switch(value: _gstEnabled, thumbColor: WidgetStateProperty.all(kOrange),
                        onChanged: (v) => setState(() => _gstEnabled = v)),
                    if (_gstEnabled) Expanded(child: TextField(controller: _gstCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(hintText: 'GST %', suffixText: '%',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(color: Colors.grey.shade300))))),
                  ]),
                ])),
              ]),
              const SizedBox(height: 14),
              // Open/Close toggle
              Container(padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                      color: _isOpen ? const Color(0xFFE8F5E9) : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    Icon(_isOpen ? Icons.store_rounded : Icons.store_mall_directory_outlined,
                        color: _isOpen ? const Color(0xFF27AE60) : Colors.grey, size: 22),
                    const SizedBox(width: 10),
                    Text(_isOpen ? 'Restaurant is Open' : 'Restaurant is Closed',
                        style: TextStyle(fontWeight: FontWeight.w700,
                            color: _isOpen ? const Color(0xFF27AE60) : Colors.grey)),
                    const Spacer(),
                    Switch(value: _isOpen, thumbColor: WidgetStateProperty.all(const Color(0xFF27AE60)),
                        onChanged: (v) => setState(() => _isOpen = v)),
                  ])),
            ]),
            const SizedBox(height: 16),

            // ── Cuisine & Characteristics ──
            _card('Cuisine & Characteristics', [
              const Text('Cuisine Types', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                ..._cuisines.map((c) => Chip(
                    label: Text(c), deleteIcon: const Icon(Icons.close, size: 14),
                    onDeleted: () => setState(() => _cuisines.remove(c)),
                    backgroundColor: kOrangeLight,
                    labelStyle: const TextStyle(color: kOrange, fontWeight: FontWeight.w600),
                    side: const BorderSide(color: kOrange))),
                ActionChip(label: const Text('+ Add'), backgroundColor: Colors.grey.shade100,
                    onPressed: () => _showPicker('Cuisine', _cuisineOptions, _cuisines,
                            (v) => setState(() { if (!_cuisines.contains(v)) _cuisines.add(v); }))),
              ]),
              const SizedBox(height: 16),
              const Text('Restaurant Characteristics', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(height: 4),
              Text('Select type that best represents your establishment',
                  style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
              const SizedBox(height: 8),
              Container(padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(10)),
                  child: Wrap(spacing: 8, runSpacing: 8, children: [
                    ..._characteristics.map((c) => Chip(
                        label: Text(c), deleteIcon: const Icon(Icons.close, size: 14),
                        onDeleted: () => setState(() => _characteristics.remove(c)),
                        backgroundColor: const Color(0xFFE3F2FD),
                        labelStyle: const TextStyle(color: Color(0xFF1976D2), fontWeight: FontWeight.w600),
                        side: const BorderSide(color: Color(0xFF1976D2)))),
                    ActionChip(label: const Text('+ Add Type'), backgroundColor: Colors.grey.shade100,
                        onPressed: () => _showPicker('Characteristic', _charOptions, _characteristics,
                                (v) => setState(() { if (!_characteristics.contains(v)) _characteristics.add(v); }))),
                  ])),
            ]),
            const SizedBox(height: 16),

            // ── Opening & Closing Schedule ──
            _card('Restaurant Opening & Closing Schedules', [
              ..._schedule.keys.map((day) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                    SizedBox(width: 90, child: Text(day,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                    Expanded(child: Wrap(spacing: 8, runSpacing: 8, children: [
                      ..._schedule[day]!.asMap().entries.map((e) => Row(mainAxisSize: MainAxisSize.min, children: [
                        _timeBtn(_schedule[day]![e.key]['open'] ?? '09:00', 'Opening Time',
                                () => _pickTime(day, e.key, true)),
                        const SizedBox(width: 4),
                        _timeBtn(_schedule[day]![e.key]['close'] ?? '21:00', 'Closing Time',
                                () => _pickTime(day, e.key, false)),
                        IconButton(icon: const Icon(Icons.cancel_rounded, color: Colors.red, size: 20),
                            onPressed: () => setState(() => _schedule[day]!.removeAt(e.key))),
                      ])),
                      IconButton(
                          icon: Container(width: 28, height: 28,
                              decoration: BoxDecoration(color: kOrange, borderRadius: BorderRadius.circular(6)),
                              child: const Icon(Icons.add_rounded, color: Colors.white, size: 18)),
                          onPressed: () => setState(() =>
                              _schedule[day]!.add({'open': '09:00', 'close': '21:00'}))),
                    ])),
                  ])))
            ]),
            const SizedBox(height: 16),

            // ── Restaurant Meta Data ──
            _card('Restaurant Meta Data', [
              _labeled('Meta Title', _metaTitleCtrl, 'Enter meta title', Icons.title_rounded),
              const SizedBox(height: 14),
              _labeled('Meta Description', _metaDescCtrl, 'Enter meta description',
                  Icons.description_rounded, maxLines: 4),
            ]),
            const SizedBox(height: 24),

            // ── Save ──
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              OutlinedButton(onPressed: _load,
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.grey,
                      side: BorderSide(color: Colors.grey.shade300),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14)),
                  child: const Text('Reset')),
              const SizedBox(width: 12),
              ElevatedButton(onPressed: _saving ? null : _save,
                  style: ElevatedButton.styleFrom(backgroundColor: kOrange,
                      foregroundColor: Colors.white, elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14)),
                  child: _saving
                      ? const SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Text('Update', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
            ]),
          ]),
        )));
  }

  Widget _timeBtn(String time, String label, VoidCallback onTap) =>
      GestureDetector(onTap: onTap,
          child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(8), color: Colors.white),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.access_time_rounded, size: 14, color: Colors.grey.shade600),
                const SizedBox(width: 6),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: TextStyle(fontSize: 9, color: Colors.grey.shade500)),
                  Text(time, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                ]),
              ])));

  Widget _card(String title, List<Widget> children) => Container(
      width: double.infinity, padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        const SizedBox(height: 16),
        ...children,
      ]));

  void _showPicker(String title, List<String> options, List<String> selected, Function(String) onAdd) {
    showDialog(context: context, builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text('Add $title', style: const TextStyle(fontWeight: FontWeight.w800)),
      content: Wrap(spacing: 8, runSpacing: 8, children: options.map((o) =>
          GestureDetector(onTap: () { onAdd(o); Navigator.pop(ctx); },
              child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                      color: selected.contains(o) ? kOrangeLight : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: selected.contains(o) ? kOrange : Colors.grey.shade300)),
                  child: Text(o, style: TextStyle(
                      color: selected.contains(o) ? kOrange : Colors.grey.shade700,
                      fontWeight: FontWeight.w600, fontSize: 13))))).toList()),
    ));
  }

  Widget _labeled(String label, TextEditingController ctrl, String hint, IconData icon, {int maxLines = 1}) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        const SizedBox(height: 6),
        TextField(controller: ctrl, maxLines: maxLines,
            decoration: InputDecoration(hintText: hint,
                prefixIcon: Padding(padding: EdgeInsets.only(bottom: maxLines > 1 ? 40 : 0),
                    child: Icon(icon, size: 18)),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: Colors.grey.shade300)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: kOrange, width: 1.5)))),
      ]);
}

// ══════════════════════════════════════════════
// EditShopScreen — a real, standalone "Edit Shop" page (proper AppBar, back
// button, Save Changes) that the My Shop tab's "Edit Shop" button pushes.
// It's just this exact same _RestaurantConfig form in a Scaffold of its
// own — same fields, same hotels/{uid} document, same save logic — so
// there's no second implementation of shop-editing to keep in sync.
// ══════════════════════════════════════════════
class EditShopScreen extends StatefulWidget {
  const EditShopScreen({super.key});
  @override
  State<EditShopScreen> createState() => _EditShopScreenState();
}

class _EditShopScreenState extends State<EditShopScreen> {
  final _formKey = GlobalKey<_RestaurantConfigState>();

  Future<bool> _confirmDiscardIfNeeded() async {
    final state = _formKey.currentState;
    if (state == null || !state.hasUnsavedChanges) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('You have unsaved changes to your shop details.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Discard', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    return discard ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final shouldPop = await _confirmDiscardIfNeeded();
        if (shouldPop && mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F7F9),
        appBar: AppBar(
          title: const Text('Edit Shop'),
          backgroundColor: kOrange,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        body: _RestaurantConfig(key: _formKey),
      ),
    );
  }
}

// ══════════════════════════════════════════════
// Tab 2 — My Shop
// ══════════════════════════════════════════════
class _MyShop extends StatefulWidget {
  const _MyShop();
  @override
  State<_MyShop> createState() => _MyShopState();
}

class _MyShopState extends State<_MyShop> {
  final _db = FirebaseFirestore.instance;
  Map<String, dynamic>? _shopData;
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final snap = await _db.collection('hotels').doc(uid).get();
    setState(() { _shopData = snap.data(); _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator(color: kOrange));
    if (_shopData == null) return Center(child: Column(
        mainAxisAlignment: MainAxisAlignment.center, children: [
      const Text('🏪', style: TextStyle(fontSize: 48)),
      const SizedBox(height: 12),
      Text('No shop data yet', style: TextStyle(color: Colors.grey.shade500)),
      const SizedBox(height: 12),
      ElevatedButton(onPressed: _load, style: ElevatedButton.styleFrom(
          backgroundColor: kOrange, foregroundColor: Colors.white),
          child: const Text('Refresh')),
    ]));

    final d = _shopData!;
    final wide = MediaQuery.of(context).size.width >= 560;
    return SingleChildScrollView(
      padding: EdgeInsets.all(wide ? 24 : 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Shop Details', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            Text('Last updated: ${_formatDate(d['updatedAt'])}',
                style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
          ])),
          const SizedBox(width: 8),
          ElevatedButton.icon(
              onPressed: () async {
                await Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const EditShopScreen()));
                // Reload so "Last updated" and every field reflect what was
                // just saved the moment we're back — no stale cached values.
                _load();
              },
              icon: const Icon(Icons.edit_rounded, size: 16),
              label: const Text('Edit Shop'),
              style: ElevatedButton.styleFrom(backgroundColor: kOrange,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)))),
        ]),
        const SizedBox(height: 20),

        // Cover image placeholder
        Container(
          height: 200, width: double.infinity,
          decoration: BoxDecoration(
              gradient: LinearGradient(colors: [kOrange, kOrangeDark],
                  begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(16)),
          child: Stack(children: [
            Center(child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.restaurant_menu_rounded, color: Colors.white54, size: 48),
                const SizedBox(height: 8),
                Text(d['name'] ?? 'Restaurant',
                    textAlign: TextAlign.center,
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 26,
                        fontWeight: FontWeight.w900, letterSpacing: 1)),
              ]),
            )),
            Positioned(left: 20, bottom: 20, child: Container(
                width: 72, height: 72,
                decoration: BoxDecoration(color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 8)]),
                child: const Center(child: Icon(Icons.store_rounded, color: kOrange, size: 36)))),
          ]),
        ),
        const SizedBox(height: 20),

        // Info cards
        Wrap(spacing: 14, runSpacing: 14, children: [
          _infoCard(Icons.business_center_rounded, 'Business Model', 'Commission Base', const Color(0xFF27AE60)),
          _infoCard(Icons.percent_rounded, 'VAT/TAX', '${d['gst'] ?? 0}%', const Color(0xFFFF9800)),
          _infoCard(Icons.phone_rounded, 'Phone', d['phone'] ?? 'N/A', const Color(0xFF2196F3)),
          _infoCard(Icons.location_on_rounded, 'Address', d['address'] ?? 'N/A', const Color(0xFF9C27B0)),
        ]),
        const SizedBox(height: 20),

        // Announcement
        Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8)]),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.campaign_rounded, color: kOrange, size: 20),
                const SizedBox(width: 8),
                const Text('Announcement', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const Spacer(),
                Switch(value: d['announcementEnabled'] ?? false, thumbColor: WidgetStateProperty.all(kOrange),
                    onChanged: (v) async {
                      final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
                      await _db.collection('hotels').doc(uid).update({'announcementEnabled': v});
                      _load();
                    }),
              ]),
              if (d['announcement'] != null && d['announcement'].toString().isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(d['announcement'], style: TextStyle(color: Colors.grey.shade700, fontSize: 13, height: 1.5)),
              ] else ...[
                const SizedBox(height: 8),
                Text('No announcement set', style: TextStyle(color: Colors.grey.shade400, fontSize: 13)),
              ],
            ])),

        const SizedBox(height: 16),

        // Schedule summary
        Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8)]),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Row(children: [
                Icon(Icons.schedule_rounded, color: kOrange, size: 20),
                SizedBox(width: 8),
                Text('Opening Hours', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ]),
              const SizedBox(height: 12),
              ...(d['schedule'] as Map<String, dynamic>? ?? {}).entries.map((e) {
                final slots = (e.value as List?) ?? [];
                return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(children: [
                      SizedBox(width: 90, child: Text(e.key,
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                      if (slots.isEmpty)
                        Text('Closed', style: TextStyle(color: Colors.red.shade400, fontSize: 12))
                      else
                        Wrap(spacing: 8, children: slots.map((s) =>
                            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(color: kOrangeLight, borderRadius: BorderRadius.circular(6)),
                                child: Text('${s['open']} - ${s['close']}',
                                    style: const TextStyle(color: kOrange, fontSize: 11,
                                        fontWeight: FontWeight.w600)))).toList()),
                    ]));
              }),
            ])),
      ]),
    );
  }

  Widget _infoCard(IconData icon, String label, String value, Color color) =>
      Container(width: 200, padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8)]),
          child: Row(children: [
            Container(width: 40, height: 40,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
                child: Icon(icon, color: color, size: 20)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(color: Colors.grey.shade600, fontSize: 11)),
              Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  maxLines: 2, overflow: TextOverflow.ellipsis),
            ])),
          ]));

  String _formatDate(dynamic ts) {
    if (ts is Timestamp) {
      final d = ts.toDate();
      return '${d.day}/${d.month}/${d.year}';
    }
    return 'N/A';
  }
}

// ══════════════════════════════════════════════
// Tab 3 — Profile
// ══════════════════════════════════════════════
class _ProfileSettings extends StatefulWidget {
  const _ProfileSettings();
  @override
  State<_ProfileSettings> createState() => _ProfileSettingsState();
}

class _ProfileSettingsState extends State<_ProfileSettings> {
  final _currentPassCtrl = TextEditingController();
  final _passCtrl    = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _saving = false, _obscure0 = true, _obscure1 = true, _obscure2 = true;

  @override
  void dispose() {
    _currentPassCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  // Firebase's own password-change API requires a "recent" sign-in and
  // throws requires-recent-login otherwise — and since this app correctly
  // never stores the user's password anywhere to silently reauth with, the
  // only secure way to guarantee this always works is to ask for the
  // current password right here and reauthenticate with it first, every
  // time. It's read into memory only for that one SDK call and cleared
  // immediately after, on both success and failure.
  Future<void> _updatePassword(User user) async {
    final currentPassword = _currentPassCtrl.text;
    final newPassword = _passCtrl.text;
    final confirmPassword = _confirmCtrl.text;

    if (currentPassword.isEmpty) {
      _showSnack('Please enter your current password.', error: true);
      return;
    }
    if (newPassword.isEmpty) {
      _showSnack('Please enter a new password.', error: true);
      return;
    }
    if (newPassword.length < 6) {
      _showSnack('Password must be at least 6 characters.', error: true);
      return;
    }
    if (newPassword != confirmPassword) {
      _showSnack('Passwords do not match.', error: true);
      return;
    }

    final email = user.email;
    if (email == null || email.isEmpty) {
      // This account didn't sign in with email/password (e.g. an OAuth
      // provider) — there is no Firebase password to change here.
      _showSnack('Password change is not available for this sign-in method.', error: true);
      return;
    }

    setState(() => _saving = true);
    try {
      final credential = EmailAuthProvider.credential(email: email, password: currentPassword);
      await user.reauthenticateWithCredential(credential);
      await user.updatePassword(newPassword);
      if (!mounted) return;
      _showSnack('Password updated successfully.', error: false);
      _currentPassCtrl.clear();
      _passCtrl.clear();
      _confirmCtrl.clear();
    } on FirebaseAuthException catch (e) {
      _showSnack(_messageForAuthError(e.code), error: true);
    } catch (_) {
      _showSnack('Unable to update password. Please try again.', error: true);
    } finally {
      // Never keep the current password in memory longer than this call.
      _currentPassCtrl.clear();
      if (mounted) setState(() => _saving = false);
    }
  }

  String _messageForAuthError(String code) {
    switch (code) {
      case 'wrong-password':
      case 'invalid-credential':
      case 'user-mismatch':
        return 'Current password is incorrect.';
      case 'requires-recent-login':
        return 'For security, please verify your current password and try again.';
      case 'weak-password':
        return 'Password is too weak.';
      case 'network-request-failed':
        return 'Network error. Please check your connection and try again.';
      case 'user-not-found':
      case 'user-disabled':
        return 'Your session has expired. Please log in again.';
      case 'too-many-requests':
        return 'Too many attempts. Please try again later.';
      default:
        return 'Unable to update password. Please try again.';
    }
  }

  void _showSnack(String text, {required bool error}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? Colors.red : const Color(0xFF27AE60),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      // No crash, no dead-end button — send them back to sign in.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
              (route) => false,
        );
      });
      return const Center(child: CircularProgressIndicator(color: kOrange));
    }
    final wide = MediaQuery.of(context).size.width >= 560;
    return SingleChildScrollView(padding: EdgeInsets.all(wide ? 24 : 12),
        child: Center(child: Container(
            width: wide ? 500 : double.infinity, padding: EdgeInsets.all(wide ? 28 : 18),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)]),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Profile', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 20),
              Container(padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: kOrangeLight, borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    Container(width: 48, height: 48,
                        decoration: const BoxDecoration(color: kOrange, shape: BoxShape.circle),
                        child: const Icon(Icons.person_rounded, color: Colors.white, size: 24)),
                    const SizedBox(width: 14),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(user?.email?.split('@').first ?? 'Restaurant',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      Text(user?.email ?? '', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                    ]),
                  ])),
              const SizedBox(height: 24),
              // ✅ NEW — Language
              Text(AppStrings.of(context, 'language'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              ValueListenableBuilder<String>(
                valueListenable: languageNotifier,
                builder: (context, currentLang, _) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(10)),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: currentLang,
                      isExpanded: true,
                      items: AppStrings.supportedLanguages.map((lang) => DropdownMenuItem(value: lang, child: Text(lang))).toList(),
                      onChanged: (v) { if (v != null) languageNotifier.value = v; },
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              const Text('Change Password', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              _passField(_currentPassCtrl, 'Current Password', _obscure0, () => setState(() => _obscure0 = !_obscure0)),
              const SizedBox(height: 12),
              _passField(_passCtrl, 'New Password', _obscure1, () => setState(() => _obscure1 = !_obscure1)),
              const SizedBox(height: 12),
              _passField(_confirmCtrl, 'Confirm Password', _obscure2, () => setState(() => _obscure2 = !_obscure2)),
              const SizedBox(height: 20),
              SizedBox(width: double.infinity, child: ElevatedButton(
                  onPressed: _saving ? null : () => _updatePassword(user),
                  style: ElevatedButton.styleFrom(backgroundColor: kOrange,
                      foregroundColor: Colors.white, elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                  child: _saving
                      ? const SizedBox(
                    height: 18, width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                      : const Text('Update Password', style: TextStyle(fontWeight: FontWeight.w700)))),
              const SizedBox(height: 24),
              const _AppVersionTile(),
            ]))));
  }

  Widget _passField(TextEditingController ctrl, String label, bool obscure, VoidCallback toggle) =>
      TextField(controller: ctrl, obscureText: obscure,
          decoration: InputDecoration(labelText: label,
              prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
              suffixIcon: IconButton(icon: Icon(obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18),
                  onPressed: toggle),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: Colors.grey.shade300))));
}

// ✅ NEW — tap the App Version row 7 times to reveal the developer credit
// (same pattern as Android's hidden "Developer options" unlock).
class _AppVersionTile extends StatefulWidget {
  const _AppVersionTile();
  @override
  State<_AppVersionTile> createState() => _AppVersionTileState();
}

class _AppVersionTileState extends State<_AppVersionTile> {
  int _taps = 0;
  DateTime? _lastTap;

  void _onTap() {
    final now = DateTime.now();
    if (_lastTap != null && now.difference(_lastTap!) > const Duration(seconds: 2)) {
      _taps = 0;
    }
    _lastTap = now;
    _taps++;

    if (_taps >= 7) {
      _taps = 0;
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('👨‍💻', style: TextStyle(fontSize: 48)),
            const SizedBox(height: 16),
            const Text('Developed by', style: TextStyle(fontSize: 13, color: Colors.grey)),
            const SizedBox(height: 4),
            const Text('Dhavarsanam Murugesh', textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kOrange)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK')),
          ],
        ),
      );
    } else if (_taps >= 4) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${7 - _taps} more taps...'),
        duration: const Duration(milliseconds: 600),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: _onTap,
    behavior: HitTestBehavior.opaque,
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: kOrangeLight, borderRadius: BorderRadius.circular(10)),
          child: const Icon(Icons.info_outline_rounded, color: kOrange, size: 20),
        ),
        const SizedBox(width: 14),
        const Text('App Version', style: TextStyle(fontSize: 13, color: Colors.grey)),
        const Spacer(),
        const Text('1.0.0', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      ]),
    ),
  );
}