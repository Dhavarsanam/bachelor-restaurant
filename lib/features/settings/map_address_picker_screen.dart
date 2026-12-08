import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import '../../main.dart';

class PickedAddress {
  final String address;
  final double lat;
  final double lng;
  const PickedAddress({required this.address, required this.lat, required this.lng});
}

// ─────────────────────────────────────────────
//  MapAddressPickerScreen — restaurant app
//  Tap the map to drop the shop pin, optionally reverse-geocode to an
//  address, and edit the address text before confirming.
//
//  Uses flutter_map + OpenStreetMap tiles (free, no API key) so it works
//  identically on Android and on the web — the same library the customer
//  and delivery apps already use. Reverse geocoding via the `geocoding`
//  plugin only runs on mobile (it has no web implementation); on the web
//  the restaurant just types/adjusts the address by hand.
// ─────────────────────────────────────────────
class MapAddressPickerScreen extends StatefulWidget {
  final double? initialLat;
  final double? initialLng;
  const MapAddressPickerScreen({super.key, this.initialLat, this.initialLng});

  @override
  State<MapAddressPickerScreen> createState() => _MapAddressPickerScreenState();
}

class _MapAddressPickerScreenState extends State<MapAddressPickerScreen> {
  final _mapController = MapController();
  final _addressCtrl = TextEditingController();

  LatLng _center = const LatLng(13.0827, 80.2707); // Chennai fallback
  bool _loadingAddress = false;
  bool _loadingLocation = true;

  @override
  void initState() {
    super.initState();
    if (widget.initialLat != null && widget.initialLng != null) {
      _center = LatLng(widget.initialLat!, widget.initialLng!);
      _loadingLocation = false;
      _reverseGeocode(_center);
    } else {
      _detectCurrentLocation();
    }
  }

  @override
  void dispose() {
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _detectCurrentLocation() async {
    // Geolocator has no web support in this setup — skip straight to the
    // fallback so the map still opens somewhere sensible.
    if (kIsWeb) {
      setState(() => _loadingLocation = false);
      _reverseGeocode(_center);
      return;
    }
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) setState(() => _loadingLocation = false);
        _reverseGeocode(_center);
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) setState(() => _loadingLocation = false);
        _reverseGeocode(_center);
        return;
      }
      final pos = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      setState(() {
        _center = LatLng(pos.latitude, pos.longitude);
        _loadingLocation = false;
      });
      _mapController.move(_center, 16);
      _reverseGeocode(_center);
    } catch (_) {
      if (mounted) setState(() => _loadingLocation = false);
      _reverseGeocode(_center);
    }
  }

  Future<void> _reverseGeocode(LatLng pos) async {
    if (kIsWeb) return; // no web geocoding — keep whatever's in the field
    setState(() => _loadingAddress = true);
    try {
      final placemarks = await placemarkFromCoordinates(pos.latitude, pos.longitude);
      if (placemarks.isNotEmpty) {
        final p = placemarks.first;
        final parts = <String>[];
        for (final s in [p.name, p.street, p.subLocality, p.locality, p.postalCode]) {
          if (s != null && s.trim().isNotEmpty && !parts.contains(s)) parts.add(s);
        }
        if (mounted && parts.isNotEmpty) _addressCtrl.text = parts.join(', ');
      }
    } catch (_) {
      // Leave the field as-is — the restaurant can type it in.
    } finally {
      if (mounted) setState(() => _loadingAddress = false);
    }
  }

  void _confirm() {
    final text = _addressCtrl.text.trim();
    Navigator.pop(
      context,
      PickedAddress(
        address: text.isNotEmpty
            ? text
            : '${_center.latitude.toStringAsFixed(5)}, ${_center.longitude.toStringAsFixed(5)}',
        lat: _center.latitude,
        lng: _center.longitude,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: kOrange,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('Shop Location',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
        actions: [
          if (!kIsWeb)
            IconButton(
              tooltip: 'Use my current location',
              icon: _loadingLocation
                  ? const SizedBox(
                  width: 18, height: 18,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.my_location_rounded),
              onPressed: _loadingLocation ? null : _detectCurrentLocation,
            ),
        ],
      ),
      body: Column(children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          color: kOrangeLight,
          child: const Row(children: [
            Icon(Icons.info_outline_rounded, color: kOrange, size: 18),
            SizedBox(width: 8),
            Expanded(child: Text(
              'Tap anywhere on the map to place your shop pin, then check the address below.',
              style: TextStyle(fontSize: 12.5, color: kOrange, fontWeight: FontWeight.w600),
            )),
          ]),
        ),
        Expanded(
          child: Stack(children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _center,
                initialZoom: 16,
                onTap: (tapPos, point) {
                  setState(() => _center = point);
                  _reverseGeocode(point);
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.bachelorfoods.restaurant',
                ),
                MarkerLayer(markers: [
                  Marker(
                    point: _center,
                    width: 44,
                    height: 44,
                    alignment: Alignment.topCenter,
                    child: const Icon(Icons.storefront_rounded, color: kOrange, size: 40),
                  ),
                ]),
                const RichAttributionWidget(
                  alignment: AttributionAlignment.bottomLeft,
                  attributions: [TextSourceAttribution('OpenStreetMap contributors')],
                ),
              ],
            ),
          ]),
        ),
        Container(
          padding: EdgeInsets.fromLTRB(
              20, 14, 20, MediaQuery.of(context).padding.bottom + 16),
          decoration: const BoxDecoration(
            color: Colors.white,
            boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 16, offset: Offset(0, -4))],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Text('Address', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
              const SizedBox(width: 8),
              if (_loadingAddress)
                const SizedBox(width: 14, height: 14,
                    child: CircularProgressIndicator(color: kOrange, strokeWidth: 2)),
            ]),
            const SizedBox(height: 8),
            TextField(
              controller: _addressCtrl,
              minLines: 1,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'Shop address',
                prefixIcon: const Icon(Icons.location_on_rounded, color: kOrange, size: 20),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.grey.shade300)),
              ),
            ),
            const SizedBox(height: 6),
            Text('Pin: ${_center.latitude.toStringAsFixed(5)}, ${_center.longitude.toStringAsFixed(5)}',
                style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _confirm,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kOrange, foregroundColor: Colors.white, elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('Confirm Location',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}