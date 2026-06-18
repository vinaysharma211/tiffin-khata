import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'services/notification_service.dart';
import 'store/tiffin_store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Set up notifications before loading data — load() schedules reminders.
  await NotificationService.instance.init();
  // Kick off loading persisted data; the UI shows a spinner until ready.
  TiffinStore.instance.load();
  runApp(const TiffinApp());
}

class TiffinApp extends StatefulWidget {
  const TiffinApp({super.key});

  @override
  State<TiffinApp> createState() => _TiffinAppState();
}

class _TiffinAppState extends State<TiffinApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Re-mark missed cutoffs and refresh reminder counts on resume.
    if (state == AppLifecycleState.resumed && TiffinStore.instance.loaded) {
      TiffinStore.instance.ensureAutoMarks(DateTime.now());
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = TiffinStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => MaterialApp(
        title: 'Tiffin Khaata',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: store.themeMode,
        home: const HomeScreen(),
      ),
    );
  }
}
