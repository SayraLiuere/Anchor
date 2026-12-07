import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/schedule_block.dart';
import '../services/app_state.dart';
import '../services/schedule_service.dart';
import '../theme/anchor_theme.dart';
import '../widgets/common.dart';

const _dayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

String _hm(DateTime t) => DateFormat('HH:mm').format(t);

String _weekdaysText(Set<int> days) {
  if (days.length == 7) return 'Every day';
  if (days.length == 5 && days.containsAll({1, 2, 3, 4, 5})) return 'Weekdays';
  if (days.length == 2 && days.containsAll({6, 7})) return 'Weekends';
  final sorted = days.toList()..sort();
  return sorted.map((d) => DateFormat('E').format(DateTime(2026, 11, 15 + d))).join(', ');
}

/// Colour that marks a block type on the timeline.
Color blockColor(BlockType t) => switch (t) {
      BlockType.folder || BlockType.classBlock || BlockType.study => Sea.blockFolder,
      BlockType.work => Sea.blockWork,
      BlockType.personal || BlockType.breakBlock => Sea.blockPersonal,
      BlockType.sleep => Sea.foam,
    };

/// Today's schedule (C1, FR15–FR17, thesis 3.5.6): blocks in time order,
/// child blocks nested in their folder, and the free gaps inside a folder.
class ScheduleScreen extends StatelessWidget {
  const ScheduleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = Theme.of(context);
    final x = AnchorColors.of(context);
    final dark = t.brightness == Brightness.dark;
    final now = DateTime.now();
    final svc = s.schedule;
    final today = svc.occurrencesTouching(now);
    final gaps = svc.gapsTouching(now);
    final current = svc.currentOccurrence(now);
    final load = svc.todayLoad(now);
    // An occurrence is one block on one day; last night's and tonight's
    // sleep are different occurrences of the same block.
    bool same(BlockOccurrence? a, BlockOccurrence b) =>
        a != null && a.block.id == b.block.id && a.start == b.start;
    bool inside(BlockOccurrence f, DateTime t) => !t.isBefore(f.start) && t.isBefore(f.end);
    final folders = today.where((o) => o.block.type == BlockType.folder).toList();
    final topLevel = today.where((o) => !folders.any(
        (f) => f.block.id == o.block.parentId && inside(f, o.start)));
    final notes = s.notesOn(now);

    final header = Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          'SCHEDULE',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.6,
            color: dark ? Sea.mist : x.label,
          ),
        ),
        const SizedBox(height: 2),
        Text(DateFormat('EEEE, d MMM').format(now),
            style: t.textTheme.headlineMedium?.copyWith(fontSize: 28)),
      ]),
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: s.blocks.isEmpty && notes.isEmpty
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(padding: const EdgeInsets.fromLTRB(20, 18, 20, 0), child: header),
                const Expanded(child: _EmptySchedule()),
              ])
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                children: [
                  header,
                  if (s.blocks.isNotEmpty) ...[
                    _LoadCard(load: load, today: today),
                    const SizedBox(height: 14),
                  ],
                  // C3: notes about today; tap x to remove.
                  if (notes.isNotEmpty) ...[
                    _NotesSection(state: s, now: now),
                    const SizedBox(height: 14),
                  ],
                  if (today.isEmpty)
                    Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Text('Nothing scheduled today',
                            style: TextStyle(fontSize: 14, color: x.muted)),
                      ),
                    ),
                  for (final o in topLevel)
                    _TimeRow(
                      time: o.start,
                      child: o.block.type == BlockType.folder
                          ? _FolderCard(
                              folder: o,
                              children: today
                                  .where((c) => c.block.parentId == o.block.id && inside(o, c.start))
                                  .toList(),
                              gaps: gaps
                                  .where((g) => g.folder.id == o.block.id && inside(o, g.start))
                                  .toList(),
                              current: current,
                              now: now,
                            )
                          : _BlockCard(o, isNow: same(current, o)),
                    ),
                  if (s.blocks.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const SectionLabel('All blocks'),
                    const SizedBox(height: 10),
                    Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(children: [
                          for (final b in [...s.blocks]..sort((a, b) => a.start.compareTo(b.start)))
                            ListTile(
                              dense: true,
                              leading: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: blockColor(b.type).withValues(alpha: dark ? .2 : .3),
                                ),
                                child: Icon(b.type.icon, size: 18),
                              ),
                              title: Text(b.title,
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                              subtitle: Text(
                                  '${formatHm(b.start)}–${formatHm(b.end)} · '
                                  '${_weekdaysText(b.weekdays)}'
                                  '${b.parentId != null ? ' · in ${s.blocks.where((f) => f.id == b.parentId).firstOrNull?.title ?? 'a folder'}' : ''}'
                                  '${b.quiet ? ' · quiet' : ''}',
                                  style: TextStyle(fontSize: 12, color: x.muted)),
                              onTap: () => openBlockSheet(context, block: b),
                            ),
                        ]),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

/// A start time on the left and the block beside it.
class _TimeRow extends StatelessWidget {
  const _TimeRow({required this.time, required this.child});

  final DateTime time;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 46,
          child: Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(_hm(time),
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: dark ? Sea.foam : AnchorColors.of(context).muted)),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: child),
      ]),
    );
  }
}

/// "Today's load": busy hours by kind as one bar, and the day label.
class _LoadCard extends StatelessWidget {
  const _LoadCard({required this.load, required this.today});

  final TodayLoad load;
  final List<BlockOccurrence> today;

  @override
  Widget build(BuildContext context) {
    final x = AnchorColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final h = load.hoursByType;
    final classes = (h[BlockType.classBlock] ?? 0) + (h[BlockType.study] ?? 0);
    final work = h[BlockType.work] ?? 0;
    // Measured against a 16-hour waking day.
    final span = (classes + work) > 16 ? classes + work : 16.0;
    String hrs(double v) => v == v.roundToDouble() ? '${v.round()}h' : '${v.toStringAsFixed(1)}h';
    final parts = [
      if ((h[BlockType.classBlock] ?? 0) > 0) 'Class ${hrs(h[BlockType.classBlock]!)}',
      if ((h[BlockType.study] ?? 0) > 0) 'Study ${hrs(h[BlockType.study]!)}',
      if (work > 0) 'Work ${hrs(work)}',
    ];
    final busyEnds = today
        .where((o) => o.block.type.isLoad)
        .map((o) => o.end)
        .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    final (pillBg, pillInk) = switch (load.label) {
      DayLoad.light => (Sea.low.withValues(alpha: .22), dark ? const Color(0xFFD6F5E8) : const Color(0xFF1C6B4C)),
      DayLoad.normal => (Sea.gold.withValues(alpha: .25), dark ? const Color(0xFFF6E2BF) : const Color(0xFF7A5418)),
      DayLoad.packed => (Sea.blockPersonal.withValues(alpha: .25), dark ? const Color(0xFFFBE3DD) : const Color(0xFF9A3B2C)),
    };
    final track = dark ? const Color(0x66061A24) : x.inset;
    Widget seg(double hours, Color c) => Expanded(
          flex: (hours / span * 1000).round().clamp(1, 1000),
          child: Container(color: c),
        );
    final free = span - classes - work;
    return WaterCard(gap: 10, children: [
      SectionLabel(
        "Today's load",
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: pillBg, borderRadius: BorderRadius.circular(12)),
          child: Text(load.label.label,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: pillInk)),
        ),
      ),
      Semantics(
        label: '${parts.isEmpty ? 'Nothing busy' : parts.join(', ')} today',
        excludeSemantics: true,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 12,
            child: Row(children: [
              if (classes > 0) seg(classes, Sea.surface),
              if (classes > 0 && work > 0) const SizedBox(width: 3),
              if (work > 0) seg(work, Sea.gold),
              if (free > 0 && classes + work > 0) const SizedBox(width: 3),
              if (free > 0) seg(free, track),
            ]),
          ),
        ),
      ),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        runSpacing: 2,
        children: [
          Text(parts.isEmpty ? 'No classes, study or work' : parts.join(' · '),
              style: TextStyle(fontSize: 12, color: dark ? Sea.mist : x.muted)),
          if (busyEnds != null)
            Text('Free after ${_hm(busyEnds)}',
                style: TextStyle(fontSize: 12, color: dark ? Sea.mist : x.muted)),
        ],
      ),
    ]);
  }
}

class _NotesSection extends StatelessWidget {
  const _NotesSection({required this.state, required this.now});

  final AppState state;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final x = AnchorColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? const Color(0xFFFBE3DD) : const Color(0xFF8A3426);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('NOTED FOR TODAY',
          style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.6,
              color: dark ? Sea.mist : x.label)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final n in s.notesOn(now))
          Container(
            padding: const EdgeInsets.fromLTRB(12, 2, 2, 2),
            decoration: BoxDecoration(
              color: Sea.blockPersonal.withValues(alpha: .22),
              border: Border.all(color: Sea.blockPersonal.withValues(alpha: .45)),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(n.private ? Icons.lock_outline : n.type.icon, size: 15, color: ink),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  n.label +
                      (n.blockId == null
                          ? ''
                          : ' · ${s.blocks.where((b) => b.id == n.blockId).firstOrNull?.title ?? 'a block'}'),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ink),
                ),
              ),
              IconButton(
                tooltip: 'Remove note',
                onPressed: () => s.deleteNote(n.id),
                icon: Icon(Icons.close_rounded, size: 16, color: ink),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: EdgeInsets.zero,
                style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
              ),
            ]),
          ),
      ]),
      const SizedBox(height: 6),
      Text('From your chat with Mira · private, saved on this phone',
          style: TextStyle(fontSize: 11, color: dark ? Sea.mist : x.muted)),
    ]);
  }
}

class _EmptySchedule extends StatelessWidget {
  const _EmptySchedule();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const MiraAvatar(size: 72, mood: PetMood.excited),
          const SizedBox(height: 12),
          Text('Tell Mira your week', style: t.textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(
            'Add classes, study time, work and sleep. A folder like "On campus" can hold '
            'your classes; the time between them shows as free. Mira uses this to '
            'understand when your phone pulls you in.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AnchorColors.of(context).muted),
          ),
        ]),
      ),
    );
  }
}

class _FolderCard extends StatelessWidget {
  const _FolderCard({
    required this.folder,
    required this.children,
    required this.gaps,
    required this.current,
    required this.now,
  });

  final BlockOccurrence folder;
  final List<BlockOccurrence> children;
  final List<FreeGap> gaps;
  final BlockOccurrence? current;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final x = AnchorColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = blockColor(BlockType.folder);
    final rows = <(DateTime, Widget)>[
      for (final ch in children)
        (
          ch.start,
          _BlockCard(ch,
              nested: true,
              isNow: current != null && current!.block.id == ch.block.id && current!.start == ch.start),
        ),
      for (final g in gaps)
        (
          g.start,
          _GapTile(
            label: '${folder.block.title} · free',
            start: g.start,
            end: g.end,
            isNow: !now.isBefore(g.start) && now.isBefore(g.end),
          ),
        ),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: c.withValues(alpha: dark ? .14 : .18),
        border: Border.all(color: dark ? c : Sea.shallows, width: 1.5),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => openBlockSheet(context, block: folder.block),
          child: Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Row(children: [
              // The time moves under the name only when both do not fit.
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Text(folder.block.title,
                        style: const TextStyle(
                            fontFamily: 'Fredoka', fontSize: 17, fontWeight: FontWeight.w600)),
                    Text('${_hm(folder.start)}–${_hm(folder.end)} · folder',
                        style: TextStyle(fontSize: 12, color: dark ? Sea.mist : x.muted)),
                  ],
                ),
              ),
              _BlockMenu(o: folder),
            ]),
          ),
        ),
        for (final r in rows) ...[const SizedBox(height: 8), r.$2],
      ]),
    );
  }
}

/// Free time inside a folder, drawn with a dashed edge.
class _GapTile extends StatelessWidget {
  const _GapTile({required this.label, required this.start, required this.end, required this.isNow});

  final String label;
  final DateTime start, end;
  final bool isNow;

  @override
  Widget build(BuildContext context) {
    final x = AnchorColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Sea.mist : x.muted;
    return CustomPaint(
      painter: _DashedRRect(
        color: isNow ? Sea.gold : (dark ? const Color(0x738CC7D1) : const Color(0x732E8A99)),
        radius: 14,
        solid: isNow,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(children: [
          Expanded(
            child: Text(isNow ? '$label · now' : label,
                style: TextStyle(fontSize: 12, color: ink, fontWeight: isNow ? FontWeight.w800 : null)),
          ),
          const SizedBox(width: 8),
          Text('${_hm(start)}–${_hm(end)}', style: TextStyle(fontSize: 12, color: ink)),
        ]),
      ),
    );
  }
}

class _DashedRRect extends CustomPainter {
  _DashedRRect({required this.color, required this.radius, this.solid = false});

  final Color color;
  final double radius;
  final bool solid;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(.75), Radius.circular(radius)));
    if (solid) {
      canvas.drawPath(path, p);
      return;
    }
    for (final PathMetric m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, d + 5), p);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRRect old) =>
      old.color != color || old.solid != solid || old.radius != radius;
}

/// One block: a tinted card on the timeline, or a dark tile inside a folder.
class _BlockCard extends StatelessWidget {
  const _BlockCard(this.o, {required this.isNow, this.nested = false});

  final BlockOccurrence o;
  final bool isNow;
  final bool nested;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final x = AnchorColors.of(context);
    final dark = t.brightness == Brightness.dark;
    final b = o.block;
    final now = DateTime.now();
    final fromLastNight = o.start.isBefore(DateTime(now.year, now.month, now.day));
    final c = blockColor(b.type);
    final sub = dark ? (nested ? Sea.foam : Color.lerp(c, Sea.sand, .55)!) : x.muted;
    final subtitle = '${fromLastNight ? 'From last night · ' : ''}'
        '${b.type.label}${b.quiet ? ' · quiet mode' : ''}';
    final content = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(b.title,
              style: nested
                  ? const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)
                  : const TextStyle(fontFamily: 'Fredoka', fontSize: 17, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(subtitle, style: TextStyle(fontSize: 12, color: sub)),
          if (isNow) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: Sea.gold, borderRadius: BorderRadius.circular(10)),
              child: const Text('Now',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Sea.abyss)),
            ),
          ],
        ]),
      ),
      const SizedBox(width: 8),
      Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text('${_hm(o.start)}–${_hm(o.end)}',
            style: TextStyle(fontSize: 12, color: dark ? (nested ? Sea.mist : sub) : x.muted)),
      ),
      _BlockMenu(o: o),
    ]);
    final decoration = nested
        ? BoxDecoration(
            color: dark ? const Color(0x73061A24) : x.card,
            borderRadius: BorderRadius.circular(16),
            border: isNow ? Border.all(color: Sea.gold, width: 1.5) : null,
          )
        : BoxDecoration(
            color: c.withValues(alpha: dark ? .16 : .22),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
                color: isNow ? Sea.gold : (dark ? c : Color.lerp(c, Sea.deep, .35)!), width: 1.5),
          );
    return Material(
      type: MaterialType.transparency,
      child: Ink(
        decoration: decoration,
        child: InkWell(
          borderRadius: BorderRadius.circular(nested ? 16 : 22),
          onTap: () => openBlockSheet(context, block: b),
          child: Padding(
            padding: nested
                ? const EdgeInsets.fromLTRB(14, 12, 0, 12)
                : const EdgeInsets.fromLTRB(16, 14, 2, 14),
            child: content,
          ),
        ),
      ),
    );
  }
}

/// Edit, or skip just this occurrence.
class _BlockMenu extends StatelessWidget {
  const _BlockMenu({required this.o});

  final BlockOccurrence o;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    return SizedBox(
      width: 32,
      height: 24,
      child: PopupMenuButton<String>(
        tooltip: 'More for ${o.block.title}',
        padding: EdgeInsets.zero,
        iconSize: 18,
        icon: const Icon(Icons.more_vert_rounded),
        onSelected: (v) {
          if (v == 'edit') openBlockSheet(context, block: o.block);
          if (v == 'skip') s.cancelBlockOn(o.block.id, o.start);
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'edit', child: Text('Edit')),
          PopupMenuItem(value: 'skip', child: Text('Not today')),
        ],
      ),
    );
  }
}

/// Add or edit a block: title, type, times, weekdays, folder, quiet.
Future<void> openBlockSheet(BuildContext context, {ScheduleBlock? block}) =>
    showWaterSheet<void>(context, (_) => BlockForm(block: block));

class BlockForm extends StatefulWidget {
  const BlockForm({super.key, this.block});

  final ScheduleBlock? block;

  @override
  State<BlockForm> createState() => _BlockFormState();
}

class _BlockFormState extends State<BlockForm> {
  late final s = context.read<AppState>();
  late final _title = TextEditingController(text: widget.block?.title ?? '');
  late BlockType _type = widget.block?.type ?? BlockType.classBlock;
  late int _start = widget.block?.start ?? 9 * 60;
  late int _end = widget.block?.end ?? 10 * 60;
  late final Set<int> _days = {...(widget.block?.weekdays ?? const {1, 2, 3, 4, 5})};
  late String? _parent = widget.block?.parentId;
  late bool _quiet = widget.block?.quiet ?? false;
  String? _error;

  static const _dayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  List<ScheduleBlock> get _folders => s.blocks
      .where((b) => b.type == BlockType.folder && b.id != widget.block?.id)
      .toList();

  Future<void> _pick(bool start) async {
    final m = start ? _start : _end;
    final picked = await showTimePicker(
        context: context, initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60));
    if (picked == null) return;
    setState(() {
      final v = picked.hour * 60 + picked.minute;
      start ? _start = v : _end = v;
    });
  }

  /// Returns an error message, or null when the block can be saved.
  String? _validate() {
    if (_title.text.trim().isEmpty) return 'Give it a name';
    if (_start == _end) return 'Start and end must differ';
    if (_days.isEmpty) return 'Pick at least one day';
    final folder = _folders.where((f) => f.id == _parent).firstOrNull;
    if (folder != null && !folder.crossesMidnight) {
      final crosses = _end <= _start;
      if (crosses || _start < folder.start || _end > folder.end) {
        return 'Must fit inside ${folder.title} (${formatHm(folder.start)}–${formatHm(folder.end)})';
      }
    }
    return null;
  }

  void _save() {
    final err = _validate();
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    final isFolder = _type == BlockType.folder;
    s.saveBlock(ScheduleBlock(
      id: widget.block?.id ?? s.newBlockId(),
      title: _title.text.trim(),
      type: _type,
      start: _start,
      end: _end,
      weekdays: _days,
      parentId: isFolder ? null : _parent,
      quiet: _quiet,
      cancelledDates: widget.block?.cancelledDates,
    ));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final x = AnchorColors.of(context);
    final dark = t.brightness == Brightness.dark;
    final editing = widget.block != null;
    final folders = _folders;
    final labelStyle =
        TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: dark ? Sea.mist : x.label);
    final well = dark ? const Color(0x66061A24) : x.inset;
    final wellBorder = dark ? const Color(0x408CC7D1) : x.cardBorder;
    final errorInk = dark ? Sea.high : t.colorScheme.error;
    InputDecoration wellDecoration({String? hint, double vertical = 16}) => InputDecoration(
          hintText: hint,
          filled: true,
          fillColor: well,
          contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: vertical),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: wellBorder)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: BorderSide(color: dark ? Sea.gold : Sea.reef, width: 1.5)),
        );
    Widget field(String label, Widget child) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [Text(label, style: labelStyle), const SizedBox(height: 6), child],
        );
    Widget timeBox(String label, int m, bool start) => field(
          label,
          Material(
            color: well,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18), side: BorderSide(color: wellBorder)),
            child: InkWell(
              customBorder:
                  RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              onTap: () => _pick(start),
              child: Container(
                constraints: const BoxConstraints(minHeight: 52),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.centerLeft,
                child: Row(children: [
                  Expanded(child: Text(formatHm(m), style: const TextStyle(fontSize: 15))),
                  Icon(Icons.schedule_rounded, size: 18, color: x.muted),
                ]),
              ),
            ),
          ),
        );
    final folder = folders.where((f) => f.id == _parent).firstOrNull;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Text(editing ? 'Edit block' : 'New block',
                  style: t.textTheme.headlineSmall?.copyWith(fontSize: 24)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              style: TextButton.styleFrom(foregroundColor: dark ? Sea.mist : Sea.reef),
              child: const Text('Cancel',
                  style: TextStyle(fontFamily: 'Nunito', fontSize: 14, fontWeight: FontWeight.w800)),
            ),
          ]),
          const SizedBox(height: 16),
          field(
            'Title',
            TextField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontSize: 15),
              decoration: wellDecoration(hint: 'e.g. Data Structures lecture'),
            ),
          ),
          const SizedBox(height: 16),
          field(
            'Type',
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final ty in BlockType.values)
                ChoiceChip(
                  label: Text(ty.label),
                  showCheckmark: false,
                  selected: _type == ty,
                  onSelected: (_) => setState(() => _type = ty),
                ),
            ]),
          ),
          if (_type != BlockType.folder && folders.isNotEmpty) ...[
            const SizedBox(height: 16),
            field(
              'Inside folder',
              DropdownButtonFormField<String?>(
                isExpanded: true,
                value: folder?.id,
                style: TextStyle(fontFamily: 'Nunito', fontSize: 15, color: t.colorScheme.onSurface),
                decoration: wellDecoration(vertical: 14),
                items: [
                  const DropdownMenuItem(value: null, child: Text('None')),
                  for (final f in folders)
                    DropdownMenuItem(
                        value: f.id,
                        child: Text('${f.title} (${formatHm(f.start)}–${formatHm(f.end)})',
                            overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _parent = v),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Time inside the folder but outside a class counts as '
              '"${folder?.title ?? 'folder'}, free".',
              style: TextStyle(fontSize: 12, color: dark ? Sea.mist : x.muted),
            ),
          ],
          const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: timeBox('Start', _start, true)),
            const SizedBox(width: 12),
            Expanded(child: timeBox('End', _end, false)),
          ]),
          if (_end <= _start && _start != _end)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Ends the next morning',
                  style: TextStyle(fontSize: 12, color: dark ? Sea.mist : x.muted)),
            ),
          const SizedBox(height: 16),
          field(
            'Repeats',
            Row(children: [
              for (var d = 1; d <= 7; d++) ...[
                if (d > 1) const SizedBox(width: 6),
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: _days.contains(d),
                    label: _dayNames[d - 1],
                    excludeSemantics: true,
                    child: Material(
                      color: _days.contains(d) ? Sea.gold : (dark ? const Color(0x59061A24) : x.card),
                      shape: StadiumBorder(
                        side: _days.contains(d) ? BorderSide.none : BorderSide(color: wellBorder),
                      ),
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () =>
                            setState(() => _days.contains(d) ? _days.remove(d) : _days.add(d)),
                        child: SizedBox(
                          height: 44,
                          child: Center(
                            child: Text(_dayLetters[d - 1],
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: _days.contains(d)
                                        ? Sea.abyss
                                        : (dark ? Sea.sand : Sea.reef))),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ]),
          ),
          const SizedBox(height: 16),
          WaterCard(gap: 2, children: [
            const SectionLabel('During this block'),
            Row(children: [
              const Expanded(
                child: Text('Quiet mode (no Mira nudges)',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              ),
              Switch(value: _quiet, onChanged: (v) => setState(() => _quiet = v)),
            ]),
          ]),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: TextStyle(color: errorInk, fontWeight: FontWeight.w700)),
            ),
          const SizedBox(height: 18),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              boxShadow: const [BoxShadow(color: Color(0x29E9B872), spreadRadius: 6)],
            ),
            child: FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.check_rounded),
              label: Text(editing ? 'Save block' : 'Add block'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                textStyle:
                    const TextStyle(fontFamily: 'Nunito', fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ),
          if (editing) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () {
                s.deleteBlock(widget.block!.id);
                Navigator.pop(context);
              },
              icon: Icon(Icons.delete_outline, color: errorInk),
              label: Text('Delete block',
                  style: TextStyle(fontFamily: 'Nunito', fontWeight: FontWeight.w800, color: errorInk)),
            ),
          ],
        ]),
      ),
    );
  }
}
