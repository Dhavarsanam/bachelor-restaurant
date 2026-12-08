import 'package:flutter/material.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// ─────────────────────────────────────────────
//  PushNotificationService — restaurant app
//
//  Saves this device's FCM token to restaurant_users/{uid} so the
//  server-side notifyBroadcast Cloud Function can deliver admin
//  announcements (from the web admin dashboard) to this device.
// ─────────────────────────────────────────────
class PushNotificationService {
  static final _messaging = FirebaseMessaging.instance;
  static final _navigatorKey = GlobalKey<NavigatorState>();
  static GlobalKey<NavigatorState> get navigatorKey => _navigatorKey;

  static Future<void> init() async {
    await _messaging.requestPermission(alert: true, badge: true, sound: true);
    await saveToken();
    _messaging.onTokenRefresh.listen((_) => saveToken());

    FirebaseMessaging.onMessage.listen((message) {
      final ctx = _navigatorKey.currentContext;
      final notif = message.notification;
      if (ctx == null || notif == null) return;
      ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
        content: Text('${notif.title ?? ''}\n${notif.body ?? ''}'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
      ));
    });
  }

  static Future<void> saveToken() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final token = await _messaging.getToken();
      if (token == null) return;
      await FirebaseFirestore.instance.collection('restaurant_users').doc(uid).set(
          {'fcmToken': token}, SetOptions(merge: true));
    } catch (e) {
      debugPrint('⚠️ Could not save FCM token: $e');
    }
  }
}