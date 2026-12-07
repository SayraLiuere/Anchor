import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'models/log_entry.dart';
import 'screens/companion_screen.dart';
import 'screens/log_screen.dart';
import 'screens/home_screen.dart';
import 'screens/insights_screen.dart';
import 'screens/memory_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/review_screen.dart';
import 'screens/schedule_screen.dart';
import 'services/app_state.dart';
import 'services/firestore_store.dart';
import 'theme/anchor_theme.dart';
import 'widgets/pill_menu.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Bundled fonts' licences, shown in the app's licence page.
  LicenseRegistry.addLicense(() async* {
    for (final f in ['Fredoka', 'Nunito']) {
      yield LicenseEntryWithLineBreaks([f], await rootBundle.loadString('assets/fonts/OFL-$f.txt'));
    }
  });
  // Cloud sync only when this build has a Firebase project; else on-device.
  final cloud = await FirestoreCloudStore.init() ? FirestoreCloudStore() : null;
  runApp(ChangeNotifierProvider(
    create: (_) => AppState()
      ..cloud = cloud
      ..init(),
    child: const MiraApp(),
  ));
}

class MiraApp extends StatelessWidget {
  const MiraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Anchor',
      debugShowCheckedModeBanner: false,
      theme: anchorTheme(Brightness.light),
      darkTheme: anchorTheme(Brightness.dark),
      // The water sits behind every route; scaffolds are see-through.
      builder: (context, child) => OceanBackground(child: child!),
      home: Consumer<AppState>(
        builder: (context, s, _) {
          if (s.loading) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          return s.onboarded ? const RootShell() : const OnboardingScreen();
        },
      ),
    );
  }
}

class RootShell extends StatefulWidget {
  const RootShell({super.key});

  static const tabHome = 0, tabMira = 1, tabSchedule = 2, tabMemory = 3, tabInsights = 4;

  static void goTo(BuildContext context, int tab) =>
      context.findAncestorStateOfType<_RootShellState>()?.select(tab);

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> with WidgetsBindingObserver {
  int _index = 0;

  void select(int i) => setState(() => _index = i);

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

  /// Back from Settings (permission granted?) or from another app: refresh.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) context.read<AppState>().refreshDevice();
  }

  /// A tapped notification asks to log: "checkin", "log" (newest draft if
  /// any), `draft:<id>` (that detected session) or "review" (D5).
  void _handlePendingAction(AppState s) {
    if (s.pendingAction == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final action = s.takePendingAction();
      if (action == null || !mounted) return;
      select(0);
      // D1 heads-up: just open the app on Home.
      if (action == 'open') return;
      if (action == 'review') {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReviewScreen()));
        return;
      }
      if (action == 'checkin') {
        openLogSheet(context, EntryKind.checkIn);
        return;
      }
      // Usage data may not be loaded yet on a cold start.
      if (s.drafts.isEmpty) await s.refreshDevice();
      if (!mounted) return;
      final draft = action.startsWith('draft:')
          ? s.draftById(action.substring(6))
          : s.drafts.firstOrNull;
      openLogSheet(context, EntryKind.episode, draft: draft);
    });
  }

  @override
  Widget build(BuildContext context) {
    _handlePendingAction(context.watch<AppState>());
    // The gold "+" sits beside the menu on Home (log) and Schedule (add block).
    final VoidCallback? plus = switch (_index) {
      RootShell.tabHome => () => openLogSheet(context, EntryKind.episode),
      RootShell.tabSchedule => () => openBlockSheet(context),
      _ => null,
    };
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const [
          HomeScreen(),
          CompanionScreen(),
          ScheduleScreen(),
          MemoryScreen(),
          InsightsScreen(),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
          child: Row(children: [
            Expanded(child: PillMenu(index: _index, onSelect: select)),
            if (plus != null) ...[
              const SizedBox(width: 12),
              GoldPlusButton(
                onPressed: plus,
                tooltip: _index == RootShell.tabHome ? 'Log episode' : 'Add block',
              ),
            ],
          ]),
        ),
      ),
    );
  }
}
