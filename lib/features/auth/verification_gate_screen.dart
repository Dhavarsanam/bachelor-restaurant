import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import '../main/main_shell.dart';
import '../../main.dart';

// ─────────────────────────────────────────────
//  VerificationGateScreen
//  Shown right after login/signup. Blocks entry into the
//  main app (MainShell) until an admin approves this
//  restaurant's documents (FSSAI etc. — like Swiggy/Zomato/Cookr).
//
//  Data contract — written here, read/updated by the web admin dashboard:
//
//  restaurant_users/{uid} {
//    verificationStatus: "pending" | "approved" | "rejected"   // absent = not submitted yet
//    rejectionReason: string                                    // set by admin if rejected
//    documents: {
//      fssaiNumber: string
//      fssaiUrl: string        // photo of the FSSAI certificate
//      gstUrl: string          // optional — photo of GST certificate
//      submittedAt: Timestamp
//    }
//  }
//
//  Separate from 'hotels/{uid}' — that collection holds the restaurant's
//  public business/menu data (name, address, products) and is unaffected.
// ─────────────────────────────────────────────
class VerificationGateScreen extends StatelessWidget {
  const VerificationGateScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(
        child: StreamBuilder<DocumentSnapshot>(
          stream: FirebaseFirestore.instance.collection('restaurant_users').doc(uid).snapshots(),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator(color: kOrange));
            }

            final data = snap.data?.data() as Map<String, dynamic>? ?? {};
            final status = data['verificationStatus'] as String?;
            // If the web admin dashboard approves via a 'status' field
            // instead of 'verificationStatus', recognize that too.
            final legacyActive = data['status'] == 'active';

            // Approved — go straight into the app.
            if (status == 'approved' || legacyActive) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => const MainShell()));
              });
              return const Center(child: CircularProgressIndicator(color: kOrange));
            }

            if (status == 'pending') {
              return _PendingView(data: data);
            }

            if (status == 'rejected') {
              return _DocumentForm(
                uid: uid,
                rejectionReason: data['rejectionReason'] as String?,
                existing: data['documents'] as Map<String, dynamic>?,
              );
            }

            // No status yet — first-time submission.
            return _DocumentForm(uid: uid, existing: data['documents'] as Map<String, dynamic>?);
          },
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  Pending — waiting for admin review
// ─────────────────────────────────────────────
class _PendingView extends StatelessWidget {
  final Map<String, dynamic> data;
  const _PendingView({required this.data});

  @override
  Widget build(BuildContext context) {
    final docs = data['documents'] as Map<String, dynamic>? ?? {};
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 88, height: 88,
            decoration: const BoxDecoration(color: kOrangeLight, shape: BoxShape.circle),
            child: const Icon(Icons.hourglass_top_rounded, color: kOrange, size: 40),
          ),
          const SizedBox(height: 20),
          const Text('Documents Under Review',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(
            'Your FSSAI details have been submitted. Our team will verify them shortly — this usually takes 24–48 hours.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13, height: 1.5),
          ),
          const SizedBox(height: 20),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('FSSAI Number', style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
              Text(docs['fssaiNumber'] ?? '-',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            ]),
          ),
          const SizedBox(height: 20),
          TextButton.icon(
            onPressed: () => FirebaseAuth.instance.signOut(),
            icon: const Icon(Icons.logout_rounded, size: 16, color: Colors.grey),
            label: const Text('Sign Out', style: TextStyle(color: Colors.grey)),
          ),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  Document submission form
// ─────────────────────────────────────────────
class _DocumentForm extends StatefulWidget {
  final String uid;
  final String? rejectionReason;
  final Map<String, dynamic>? existing;
  const _DocumentForm({required this.uid, this.rejectionReason, this.existing});

  @override
  State<_DocumentForm> createState() => _DocumentFormState();
}

class _DocumentFormState extends State<_DocumentForm> {
  final _restaurantNameCtrl = TextEditingController();
  final _fssaiNumberCtrl = TextEditingController();
  String _fssaiUrl = '';
  String _gstUrl = '';
  bool _uploadingFssai = false, _uploadingGst = false, _submitting = false;

  @override
  void initState() {
    super.initState();
    _restaurantNameCtrl.text = widget.existing?['restaurantName'] ?? '';
    _fssaiNumberCtrl.text = widget.existing?['fssaiNumber'] ?? '';
    _fssaiUrl = widget.existing?['fssaiUrl'] ?? '';
    _gstUrl = widget.existing?['gstUrl'] ?? '';
  }

  Future<void> _pickAndUpload(String storagePath, void Function(String url) onDone,
      void Function(bool v) setUploading) async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked == null) return;
    setUploading(true);
    try {
      final bytes = await picked.readAsBytes();
      final ref = FirebaseStorage.instance.ref(storagePath);
      final task = await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
      if (task.state != TaskState.success) {
        throw Exception('Upload did not complete (state: ${task.state})');
      }
      final url = await task.ref.getDownloadURL();
      onDone(url);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Upload failed: $e'), backgroundColor: Colors.red));
    } finally {
      setUploading(false);
    }
  }

  Future<void> _submit() async {
    if (_restaurantNameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter your restaurant name')));
      return;
    }
    if (_fssaiNumberCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter your FSSAI license number')));
      return;
    }
    if (_fssaiUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Upload a photo of your FSSAI certificate')));
      return;
    }
    setState(() => _submitting = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      await FirebaseFirestore.instance.collection('restaurant_users').doc(widget.uid).set({
        // Top-level fields — so the web admin dashboard's approvals list
        // shows the real restaurant name/email instead of "Unknown".
        'name': _restaurantNameCtrl.text.trim(),
        'email': user?.email ?? '',
        'phone': user?.phoneNumber ?? '',
        'verificationStatus': 'pending',
        'rejectionReason': FieldValue.delete(),
        'documents': {
          'restaurantName': _restaurantNameCtrl.text.trim(),
          'fssaiNumber': _fssaiNumberCtrl.text.trim(),
          'fssaiUrl': _fssaiUrl,
          'gstUrl': _gstUrl,
          'submittedAt': FieldValue.serverTimestamp(),
        },
      }, SetOptions(merge: true));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Submit failed: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Widget _uploadBox(String label, String url, bool uploading, VoidCallback onTap, {bool required = true}) {
    return GestureDetector(
      onTap: uploading ? null : onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: url.isNotEmpty ? const Color(0xFF27AE60) : Colors.grey.shade300),
        ),
        child: Row(children: [
          if (url.isNotEmpty)
            ClipRRect(borderRadius: BorderRadius.circular(8),
                child: Image.network(url, width: 44, height: 44, fit: BoxFit.cover,
                    // Preview may fail on web (CORS) even though the upload
                    // itself succeeded — show a checkmark instead of a
                    // broken-image error so the flow doesn't look stuck.
                    errorBuilder: (_, __, ___) => Container(
                        width: 44, height: 44, color: const Color(0xFFE8F5E9),
                        child: const Icon(Icons.check_rounded, color: Color(0xFF27AE60), size: 22))))
          else
            Container(width: 44, height: 44,
                decoration: BoxDecoration(color: kOrangeLight, borderRadius: BorderRadius.circular(8)),
                child: uploading
                    ? const Center(child: CircularProgressIndicator(color: kOrange, strokeWidth: 2))
                    : const Icon(Icons.upload_file_rounded, color: kOrange, size: 20)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              Text(url.isNotEmpty ? 'Uploaded — tap to change' : (required ? 'Required' : 'Optional'),
                  style: TextStyle(fontSize: 11,
                      color: url.isNotEmpty ? const Color(0xFF27AE60) : Colors.grey.shade500)),
            ]),
          ),
          if (url.isNotEmpty) const Icon(Icons.check_circle_rounded, color: Color(0xFF27AE60), size: 20),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 10),
        const Icon(Icons.verified_user_rounded, color: kOrange, size: 36),
        const SizedBox(height: 12),
        const Text('Verify Your Restaurant',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text('Submit your FSSAI license to start receiving orders — same as Swiggy/Zomato onboarding.',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13, height: 1.4)),

        if (widget.rejectionReason != null) ...[
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFFCEBEB), borderRadius: BorderRadius.circular(10)),
            child: Row(children: [
              const Icon(Icons.error_outline_rounded, color: Colors.red, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text('Rejected: ${widget.rejectionReason}',
                  style: const TextStyle(color: Colors.red, fontSize: 12, fontWeight: FontWeight.w600))),
            ]),
          ),
        ],

        const SizedBox(height: 24),
        const Text('Restaurant Name', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 8),
        TextField(
          controller: _restaurantNameCtrl,
          decoration: InputDecoration(
            hintText: 'e.g. Bachelor Foods Kitchen',
            filled: true, fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),

        const SizedBox(height: 20),
        const Text('FSSAI License Number', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 8),
        TextField(
          controller: _fssaiNumberCtrl,
          decoration: InputDecoration(
            hintText: 'e.g. 12345678901234',
            filled: true, fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 16),

        _uploadBox('FSSAI Certificate Photo', _fssaiUrl, _uploadingFssai,
                () => _pickAndUpload('verification/${widget.uid}/fssai.jpg',
                    (url) => setState(() => _fssaiUrl = url), (v) => setState(() => _uploadingFssai = v))),
        const SizedBox(height: 12),
        _uploadBox('GST Certificate Photo', _gstUrl, _uploadingGst,
                () => _pickAndUpload('verification/${widget.uid}/gst.jpg',
                    (url) => setState(() => _gstUrl = url), (v) => setState(() => _uploadingGst = v)),
            required: false),

        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _submitting ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: kOrange, foregroundColor: Colors.white, elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: _submitting
                ? const SizedBox(width: 20, height: 20,
                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Text('Submit for Verification', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: TextButton.icon(
            onPressed: () => FirebaseAuth.instance.signOut(),
            icon: const Icon(Icons.logout_rounded, size: 16, color: Colors.grey),
            label: const Text('Sign Out', style: TextStyle(color: Colors.grey)),
          ),
        ),
      ]),
    );
  }
}