// Opens every screen with demo data on a small phone, with the app's real
// fonts, and fails on any "overflowed by N pixels" error.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:psu_second_brain/main.dart';
import 'package:psu_second_brain/models/context_note.dart';
import 'package:psu_second_brain/models/log_entry.dart';
import 'package:psu_second_brain/models/schedule_block.dart';
import 'package:psu_second_brain/screens/cloud_screen.dart';
import 'package:psu_second_brain/screens/log_screen.dart';
import 'package:psu_second_brain/screens/onboarding_screen.dart';
import 'package:psu_second_brain/screens/plans_screen.dart';
import 'package:psu_second_brain/screens/remembered_screen.dart';
import 'package:psu_second_brain/screens/review_screen.dart';
import 'package:psu_second_brain/screens/schedule_screen.dart';
import 'package:psu_second_brain/screens/screen_time_screen.dart';
import 'package:psu_second_brain/screens/settings_screen.dart';
import 'package:psu_second_brain/services/app_state.dart';
import 'package:psu_second_brain/widgets/pill_menu.dart';

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(
      Future.value(
        ByteData.sublistView(File('assets/fonts/$f').readAsBytesSync()),
      ),
    );
  }
  await l.load();
}

Map<String, Object?> _usage(int dayStart, double scale) => {
  'totalMinutes': 312 * scale,
  'socialMinutes': 125 * scale,
  'videoMinutes': 87 * scale,
  'gamesMinutes': 48 * scale,
  'chatMinutes': 30 * scale,
  'audioMinutes': 12 * scale,
  'unlocks': 64,
  'opens': 120,
  'lateNightMinutes': 41 * scale,
  'longestSessionMinutes': 58,
  'longestSessionApp': 'A very long application name here',
  'dayStart': dayStart,
  'apps': [
    {
      'package': 'com.example.social',
      'label': 'A very long social app name',
      'group': 'social',
      'minutes': 125 * scale,
      'opens': 40,
    },
    {
      'package': 'com.example.video',
      'label': 'Video',
      'group': 'video',
      'minutes': 87 * scale,
      'opens': 12,
    },
    {
      'package': 'com.example.game',
      'label': 'Game',
      'group': 'games',
      'minutes': 48 * scale,
      'opens': 5,
    },
  ],
};

void main() {
  late Directory dir;

  setUpAll(() async {
    await _font('Fredoka', ['Fredoka-Medium.ttf', 'Fredoka-SemiBold.ttf']);
    await _font('Nunito', [
      'Nunito-Regular.ttf',
      'Nunito-SemiBold.ttf',
      'Nunito-Bold.ttf',
      'Nunito-ExtraBold.ttf',
    ]);
    dir = await Directory.systemTemp.createTemp('anchor_layout');
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (c) async => dir.path,
    );
    m.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (c) async => null,
    );
    m.setMockMethodCallHandler(const MethodChannel('mira/native'), (c) async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      switch (c.method) {
        case 'hasUsagePermission':
        case 'hasNotificationPermission':
          return true;
        case 'getUsage':
          return _usage((c.arguments as Map)['start'] as int, 1);
        case 'getDailyUsage':
          final days = (c.arguments as Map)['days'] as int;
          return [
            for (var i = days - 1; i >= 0; i--)
              _usage(
                today.subtract(Duration(days: i)).millisecondsSinceEpoch,
                0.6 + (i % 3) * 0.3,
              ),
          ];
        case 'getSessions':
          return {'sessions': [], 'unlocks': []};
        case 'getEpisodes':
          return [
            {
              'id':
                  'com.example.social@${today.add(const Duration(hours: 9)).millisecondsSinceEpoch}',
              'package': 'com.example.social',
              'label': 'A very long social app name',
              'group': 'social',
              'start':
                  today.add(const Duration(hours: 9)).millisecondsSinceEpoch,
              'end':
                  today
                      .add(const Duration(hours: 10, minutes: 12))
                      .millisecondsSinceEpoch,
              'minutes': 72,
            },
          ];
        case 'appVersion':
          return '1.0.0+1';
      }
      return null;
    });
  });

  for (final (w, scale) in [
    (320.0, 1.0),
    (360.0, 1.0),
    (360.0, 1.15),
    (411.0, 1.3),
    (411.0, 1.6),
  ]) {
    testWidgets('no overflow at ${w.toInt()} dp, text ×$scale', (t) async {
      final problems = <String>{};
      final old = FlutterError.onError;
      FlutterError.onError = (d) {
        final s = d.toString();
        if (s.contains('overflowed')) {
          final what =
              RegExp(
                r'overflowed by [\d.]+ pixels on the \w+',
              ).firstMatch(s)?.group(0) ??
              'overflow';
          final where =
              RegExp(
                r'created by:? ?\n?\s*(.*?)(\n|$)',
              ).firstMatch(s)?.group(1) ??
              RegExp(r'file:///[^\s)]+').firstMatch(s)?.group(0) ??
              '';
          problems.add('[$_screen] $what · $where');
        } else {
          old?.call(d);
        }
      };
      addTearDown(() => FlutterError.onError = old);

      t.view.physicalSize = Size(w * 3, 780 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);

      final s = AppState();
      // AppState.init needs the phone's file system; start from demo data.
      s.loading = false;
      s.completeOnboarding('Sayra Liuere-Rahman');
      s.seedDemoData();
      final all = {1, 2, 3, 4, 5, 6, 7};
      s.saveBlock(
        ScheduleBlock(
          id: 'f',
          title: 'University of a very long name',
          type: BlockType.folder,
          start: 8 * 60,
          end: 17 * 60,
          weekdays: all,
        ),
      );
      s.saveBlock(
        ScheduleBlock(
          id: 'c',
          title: 'Software Engineering Principles lecture',
          type: BlockType.classBlock,
          start: 9 * 60,
          end: 11 * 60,
          weekdays: all,
          parentId: 'f',
          quiet: true,
        ),
      );
      s.saveBlock(
        ScheduleBlock(
          id: 'w',
          title: 'Part-time job',
          type: BlockType.work,
          start: 18 * 60,
          end: 22 * 60,
          weekdays: all,
        ),
      );
      s.addNotes([
        SuggestedNote('Period · day 3', NoteType.values.first),
        SuggestedNote('Exam week, feeling stressed', NoteType.values.last),
      ]);
      await t.runAsync(
        () => s.refreshDevice().timeout(const Duration(seconds: 20)),
      );
      await t.pumpWidget(
        ChangeNotifierProvider.value(
          value: s,
          child: MediaQuery(
            data: MediaQueryData(
              size: Size(w, 780),
              textScaler: TextScaler.linear(scale),
              devicePixelRatio: 3,
            ),
            child: const MiraApp(),
          ),
        ),
      );
      await t.pump(const Duration(seconds: 1));

      Future<void> show(String name) async {
        _screen = name;
        for (var i = 0; i < 6; i++) {
          await t.pump(const Duration(milliseconds: 300));
        }
      }

      // Tabs.
      for (var i = 0; i < PillMenu.tabs.length; i++) {
        await t.tap(
          find
              .byWidgetPredicate(
                (w) =>
                    w is Icon &&
                    (w.icon == PillMenu.tabs[i].$1 ||
                        w.icon == PillMenu.tabs[i].$2),
              )
              .first,
          warnIfMissed: false,
        );
        await show(PillMenu.tabs[i].$3);
        // Scroll to the bottom so lazily built rows are laid out too.
        final list = find.byType(Scrollable);
        if (list.evaluate().isNotEmpty) {
          await t.drag(list.first, const Offset(0, -3000), warnIfMissed: false);
          await show('${PillMenu.tabs[i].$3} (scrolled)');
        }
      }

      final ctx = t.element(find.byType(RootShell));
      final nav = Navigator.of(ctx);
      for (final (name, page) in [
        ('Settings', const SettingsScreen()),
        ('Screen time', const ScreenTimeScreen()),
        ('Plans', const PlansScreen()),
        ('Remembered', const RememberedScreen()),
        ('Review', const ReviewScreen()),
        ('Cloud', const CloudScreen()),
        ('Onboarding', const OnboardingScreen()),
      ]) {
        nav.push(MaterialPageRoute(builder: (_) => page));
        await show(name);
        final list = find.byType(Scrollable);
        if (list.evaluate().isNotEmpty) {
          await t.drag(list.last, const Offset(0, -3000), warnIfMissed: false);
          await show('$name (scrolled)');
        }
        nav.pop();
        await show('back');
      }

      openLogSheet(ctx, EntryKind.episode);
      await show('Log sheet');
      nav.pop();
      await show('back');
      openBlockSheet(ctx);
      await show('Block sheet');
      nav.pop();
      await show('back');

      FlutterError.onError = old;
      for (final p in problems) {
        debugPrint('OVERFLOW $p');
      }
      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  }
}

String _screen = 'start';
