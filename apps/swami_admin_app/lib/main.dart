import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/admin_splash_screen.dart';
import 'services/admin_api_service.dart';
import 'services/admin_notification_service.dart';
import 'theme/admin_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
    ),
  );
  await AdminApiService.init();
  await AdminNotificationService.init();
  runApp(const SwamiAdminApp());
}

class SwamiAdminApp extends StatelessWidget {
  const SwamiAdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Swami Admin & Guru',
      debugShowCheckedModeBanner: false,
      theme: AdminTheme.build(),
      builder: (context, child) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        child: child ?? const SizedBox.shrink(),
      ),
      home: const AdminSplashScreen(),
    );
  }
}