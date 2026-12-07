import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../main.dart';
import '../models/log_entry.dart';
import '../services/app_state.dart';
import '../services/screen_time.dart';
import '../theme/anchor_theme.dart';
import '../widgets/common.dart';

Future<void> openLogSheet(BuildContext context, EntryKind kind,
    {DetectedSession? draft}) {
  return showWaterSheet<bool>(
    context,
    (_) => LogSheet(initialKind: kind, draft: draft),
  ).then((saved) {
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('Saved to your memory. Mira is replying…'),
        action: SnackBarAction(
            label: 'View', onPressed: () => RootShell.goTo(context, RootShell.tabMemory)),
      ));
    }
  });
}

/// Episode / check-in form (FR1, FR2). Kept short: everything is tap-based,
/// only the note is typed.
class LogSheet extends StatefulWidget {
  const LogSheet({super.key, required this.initialKind, this.draft});

  final EntryKind initialKind;

  /// An auto-detected session to confirm; time and duration come from it.
  final DetectedSession? draft;

  @override
  State<LogSheet> createState() => _LogSheetState();
}

class _LogSheetState extends State<LogSheet> {
  late EntryKind _kind = widget.initialKind;
  DateTime _at = DateTime.now();
  int _mood = 3, _stress = 3, _craving = 3;
  double _duration = 15;
  bool _resisted = false;
  final Set<Trigger> _triggers = {};
  final _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    final d = widget.draft;
    if (d != null) {
      _kind = EntryKind.episode;
      _at = d.start;
      // Real measured length; the slider (min 5) is hidden for drafts.
      _duration = d.minutes.round().clamp(1, 24 * 60).toDouble();
    }
    final h = _at.hour;
    if (h >= 23 || h < 5) _triggers.add(Trigger.lateNight);
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(_at));
    if (t == null) return;
    final now = DateTime.now();
    var at = DateTime(now.year, now.month, now.day, t.hour, t.minute);
    if (at.isAfter(now)) at = at.subtract(const Duration(days: 1));
    setState(() => _at = at);
  }

  void _save() {
    final s = context.read<AppState>();
    final e = s.addLog(
      kind: _kind,
      at: _at,
      mood: _mood,
      stress: _stress,
      craving: _craving,
      triggers: _triggers.toList(),
      durationMinutes: _kind == EntryKind.episode && !_resisted ? _duration.round() : 0,
      resisted: _kind == EntryKind.episode && _resisted,
      note: _note.text.trim(),
      draft: widget.draft,
    );
    s.reactToLog(e);
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final x = AnchorColors.of(context);
    final dark = t.brightness == Brightness.dark;
    final isEpisode = _kind == EntryKind.episode;
    const rowLabel = TextStyle(fontSize: 14, fontWeight: FontWeight.w800);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        children: [
          if (widget.draft != null)
            _DetectedHeader(draft: widget.draft!)
          else ...[
            PillToggle<EntryKind>(
              options: const [(EntryKind.episode, 'Phone episode'), (EntryKind.checkIn, 'Check-in')],
              value: _kind,
              onChanged: (v) => setState(() => _kind = v),
            ),
            const SizedBox(height: 14),
            WaterCard(children: [
              Row(children: [
                Expanded(child: Text(isEpisode ? 'When did it start?' : 'Time', style: rowLabel)),
                ActionChip(
                  label: Text(DateFormat('EEE, h:mm a').format(_at)),
                  onPressed: _pickTime,
                ),
              ]),
              if (isEpisode) ...[
                Row(children: [
                  const Expanded(child: Text('I felt the urge but resisted', style: rowLabel)),
                  Switch(value: _resisted, onChanged: (v) => setState(() => _resisted = v)),
                ]),
                if (!_resisted) ...[
                  Row(children: [
                    const Expanded(child: Text('How long, roughly?', style: rowLabel)),
                    Text('${_duration.round()} min',
                        style: t.textTheme.titleLarge?.copyWith(
                            fontSize: 18, color: dark ? Sea.gold : Sea.reef)),
                  ]),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: dark ? Sea.surface : Sea.shallows,
                      thumbColor: dark ? Sea.sand : Sea.reef,
                      trackHeight: 6,
                    ),
                    child: Slider(
                      value: _duration,
                      min: 5,
                      max: 180,
                      divisions: 35,
                      label: '${_duration.round()} min',
                      onChanged: (v) => setState(() => _duration = v),
                    ),
                  ),
                ],
              ],
            ]),
          ],
          const SizedBox(height: 14),
          WaterCard(gap: 12, children: [
            SectionLabel(isEpisode ? 'What pulled you in?' : "What's on your mind?"),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final tr in Trigger.values)
                  FilterChip(
                    label: Text(tr.label),
                    showCheckmark: false,
                    selected: _triggers.contains(tr),
                    onSelected: (v) => setState(() => v ? _triggers.add(tr) : _triggers.remove(tr)),
                  ),
              ],
            ),
          ]),
          const SizedBox(height: 14),
          WaterCard(gap: 16, children: [
            ScalePicker(label: 'Mood', value: _mood, onChanged: (v) => setState(() => _mood = v)),
            ScalePicker(label: 'Stress', value: _stress, onChanged: (v) => setState(() => _stress = v)),
            ScalePicker(
                label: 'Urge to check your phone',
                value: _craving,
                onChanged: (v) => setState(() => _craving = v)),
          ]),
          const SizedBox(height: 14),
          TextField(
            controller: _note,
            minLines: 2,
            maxLines: 4,
            decoration: InputDecoration(
              hintText: 'Anything else? (optional) e.g. "avoiding my assignment"',
              fillColor: dark ? const Color(0x66061A24) : x.inset,
            ),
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
              label: const Text('Save to memory'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                textStyle: const TextStyle(fontFamily: 'Nunito', fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Summary of an auto-detected session shown instead of the manual time and
/// duration controls, so the user only has to say why.
class _DetectedHeader extends StatelessWidget {
  const _DetectedHeader({required this.draft});

  final DetectedSession draft;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          Icon(groupIcon(draft.group), color: AnchorColors.of(context).label),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${formatMinutes(draft.minutes)} on ${draft.label}',
                  style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              Text(
                '${DateFormat('EEE h:mm a').format(draft.start)} – '
                '${DateFormat('h:mm a').format(draft.end)} · detected automatically',
                style: t.textTheme.bodySmall,
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
