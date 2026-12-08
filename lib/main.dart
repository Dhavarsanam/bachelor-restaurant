import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'features/auth/splash_screen.dart';
import 'package:firebase_core/firebase_core.dart';
import 'features/auth/push_notification_service.dart';
import 'core/localization/app_strings.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: const FirebaseOptions(
      apiKey: "AIzaSyBuW_waWGKb-5wC17NB2cRmw_cuYkH_k8Y",
      appId: "1:685477622876:web:ec0b678f5e60b32ea9a299",
      messagingSenderId: "685477622876",
      projectId: "bachelor-foods",
      storageBucket: "bachelor-foods.firebasestorage.app",
    ),
  );
  await PushNotificationService.init();
  runApp(const BFRestaurantApp());
}

const kOrange = Color(0xFFFF6B2C);
const kOrangeDark = Color(0xFFE85A1A);
const kOrangeLight = Color(0xFFFFF0EB);
const kSidebar = Color(0xFF1A1A2E);
const kSidebarHover = Color(0xFF16213E);

class BFRestaurantApp extends StatelessWidget {
  const BFRestaurantApp({super.key});
  @override
  Widget build(BuildContext context) {
    return LocaleProvider(
      child: MaterialApp(
        title: 'Home Partner',
        debugShowCheckedModeBanner: false,
        navigatorKey: PushNotificationService.navigatorKey,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: kOrange),
          textTheme: GoogleFonts.poppinsTextTheme(),
          useMaterial3: true,
        ),
        home: const SplashScreen(),
      ),
    );
  }
}