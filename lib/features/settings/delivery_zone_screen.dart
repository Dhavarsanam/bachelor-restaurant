import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../main.dart'; // kOrange / kOrangeLight

// ══════════════════════════════════════════════
//  Delivery Zone Screen
//  Lets the restaurant set their shop's location (tap the map to move
//  the pin) and a delivery radius (slider), shown as a circle around
//  the pin. Saved to hotels/{uid}: deliveryZoneLat, deliveryZoneLng,
//  deliveryRadiusMeters.
//
//  Uses flutter_map + OpenStreetMap tiles — free, no API key, same
//  library already used in the customer/delivery apps.
// ══════════════════════════════════════════════
class DeliveryZoneScreen extends StatefulWidget {
  /// When shown inside the main app shell (which already renders a title
  /// bar) pass true to drop this screen's own AppBar.
  final bool embedded;
  const DeliveryZoneScreen({super.key, this.embedded = false});
  @override
  State<DeliveryZoneScreen> createState() => _DeliveryZoneScreenState();
}

class _DeliveryZoneScreenState extends State<DeliveryZoneScreen> {
  final _db = FirebaseFirestore.instance;
  final _mapController = MapController();

  bool _loading = true;
  bool _saving = false;

  // Default center (Erode, TN) — used only if the restaurant has never
  // set a location before, so the map opens somewhere sensible instead
  // of the middle of the ocean at (0,0).
  LatLng _center = const LatLng(11.3424, 77.7282);
  double _radiusMeters = 3000; // 3 km default delivery radius

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      final snap = await _db.collection('hotels').doc(uid).get();
      final d = snap.data();
      if (d != null) {
        final lat = (d['deliveryZoneLat'] ?? d['lat'] ?? d['latitude'])?.toDouble();
        final lng = (d['deliveryZoneLng'] ?? d['lng'] ?? d['longitude'])?.toDouble();
        if (lat != null && lng != null) _center = LatLng(lat, lng);
        _radiusMeters = (d['deliveryRadiusMeters'] ?? 3000).toDouble();
      }
    } catch (_) {
      // fall back to defaults set above
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      await _db.collection('hotels').doc(uid).set({
        'deliveryZoneLat': _center.latitude,
        'deliveryZoneLng': _center.longitude,
        'deliveryRadiusMeters': _radiusMeters,
      }, SetOptions(merge: true));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Delivery zone saved!'),
          backgroundColor: kOrange,
          behavior: SnackBarBehavior.floating,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Failed to save: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _fmtRadius(double m) =>
      m >= 1000 ? '${(m / 1000).toStringAsFixed(1)} km' : '${m.toStringAsFixed(0)} m';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: widget.embedded
          ? null
          : AppBar(
              backgroundColor: kOrange,
              foregroundColor: Colors.white,
              elevation: 0,
              title: const Text('Delivery Zone', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kOrange))
          : Column(children: [
        // ── Instruction banner ──
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          color: kOrangeLight,
          child: const Row(children: [
            Icon(Icons.info_outline_rounded, color: kOrange, size: 18),
            SizedBox(width: 10),
            Expanded(child: Text(
              'Tap anywhere on the map to set your shop location. Use the slider below to set how far you deliver.',
              style: TextStyle(fontSize: 12.5, color: kOrange, fontWeight: FontWeight.w600),
            )),
          ]),
        ),

        // ── Map ──
        Expanded(
          child: FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: 14.0,
              // ✅ Tap-to-move: tapping the map re-centers the shop
              // pin + zone circle at that point.
              onTap: (tapPos, point) => setState(() => _center = point),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.bachelorfoods.restaurant',
              ),
              // Delivery zone circle
              CircleLayer(circles: [
                CircleMarker(
                  point: _center,
                  color: kOrange.withValues(alpha: 0.15),
                  borderColor: kOrange,
                  borderStrokeWidth: 2.0,
                  useRadiusInMeter: true,
                  radius: _radiusMeters,
                ),
              ]),
              // Shop location pin
              MarkerLayer(markers: [
                Marker(
                  point: _center,
                  width: 40,
                  height: 40,
                  child: const Icon(Icons.storefront_rounded, size: 36, color: kOrange),
                ),
              ]),
            ],
          ),
        ),

        // ── Radius slider + save button ──
        Container(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 10, offset: const Offset(0, -3))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Text('Delivery Radius', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: kOrangeLight, borderRadius: BorderRadius.circular(20)),
                child: Text(_fmtRadius(_radiusMeters),
                    style: const TextStyle(color: kOrange, fontWeight: FontWeight.w800, fontSize: 13)),
              ),
            ]),
            Slider(
              value: _radiusMeters,
              min: 500,
              max: 15000,
              divisions: 29, // 500 m steps
              activeColor: kOrange,
              label: _fmtRadius(_radiusMeters),
              onChanged: (v) => setState(() => _radiusMeters = v),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kOrange,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: _saving
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('Save Delivery Zone', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}