import 'package:flutter/material.dart';
import 'package:intl/intl.dart' as intl;

import '../app/shell.dart';
import '../data/program_templates.dart';
import '../models/app_models.dart';
import '../state/app_state.dart';
import '../state/progression.dart';
import '../strings.dart';
import '../theme/app_theme.dart';
import '../widgets/af_widgets.dart';

/// The three views of the Programs tab.
enum _ProgramsSection { mine, preExisting, progression }

/// What the progression graph charts.
enum _ProgressionMode { exercise, program }

/// Programs: **My programs**, **Pre-existing programs** and **Progression**,
/// chosen with a segmented control at the top of the screen. The bottom
/// navigation stays on Programs for all three.
///
/// **My programs** is `state.programs` (no filter chips): "Current" is
/// whichever program has `active == true`. The editor works on a local draft
/// and only writes through `updateProgram` / `createProgram` on save, so
/// Cancel never changes data. Rows can be dragged by their handle — the order
/// is persisted with the program and is the order the Active workout
/// pre-fills.
///
/// **Pre-existing programs** lists `kPreExistingPrograms` (empty for now).
///
/// **Progression** charts the volume (Σ weight × reps) of one exercise or one
/// program across sessions, last 12 sessions by default with an "All" toggle.
class ProgramsScreen extends StatefulWidget {
  const ProgramsScreen({
    super.key,
    this.preExistingPrograms = kPreExistingPrograms,
  });

  /// Ready-made programs shown in the Pre-existing programs section.
  final List<ProgramTemplate> preExistingPrograms;

  @override
  State<ProgramsScreen> createState() => _ProgramsScreenState();
}

class _ProgramsScreenState extends State<ProgramsScreen> {
  _ProgramsSection _section = _ProgramsSection.mine;
  _ProgressionMode _mode = _ProgressionMode.exercise;
  String? _exerciseName;
  String? _programId;
  bool _showAllPoints = false;

  /// Jumps from a program card straight to that program's progression graph.
  void _showProgramProgress(String programId) {
    setState(() {
      _section = _ProgramsSection.progression;
      _mode = _ProgressionMode.program;
      _programId = programId;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AfScaffold(
      screenId: AfScreen.programs,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _ProgramsSectionTabs(
            current: _section,
            onChanged: (_ProgramsSection section) =>
                setState(() => _section = section),
          ),
          const SizedBox(height: 16),
          switch (_section) {
            _ProgramsSection.mine => _MyProgramsSection(
                onShowProgress: _showProgramProgress,
              ),
            _ProgramsSection.preExisting => _PreExistingProgramsSection(
                templates: widget.preExistingPrograms,
              ),
            _ProgramsSection.progression => _ProgressionSection(
                mode: _mode,
                exerciseName: _exerciseName,
                programId: _programId,
                showAllPoints: _showAllPoints,
                onModeChanged: (_ProgressionMode mode) =>
                    setState(() => _mode = mode),
                onExerciseChanged: (String name) =>
                    setState(() => _exerciseName = name),
                onProgramChanged: (String id) =>
                    setState(() => _programId = id),
                onShowAllChanged: (bool value) =>
                    setState(() => _showAllPoints = value),
              ),
          },
        ],
      ),
    );
  }
}

/// The three-way segmented control above the Programs sections.
class _ProgramsSectionTabs extends StatelessWidget {
  const _ProgramsSectionTabs({required this.current, required this.onChanged});

  final _ProgramsSection current;
  final ValueChanged<_ProgramsSection> onChanged;

  static const List<(_ProgramsSection, String)> _tabs =
      <(_ProgramsSection, String)>[
    (_ProgramsSection.mine, AfStrings.programsSectionMine),
    (_ProgramsSection.preExisting, AfStrings.programsSectionPreExisting),
    (_ProgramsSection.progression, AfStrings.programsSectionProgression),
  ];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        for (int i = 0; i < _tabs.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: _ProgramsSectionTab(
              label: _tabs[i].$2,
              selected: current == _tabs[i].$1,
              onTap: () => onChanged(_tabs[i].$1),
            ),
          ),
        ],
      ],
    );
  }
}

class _ProgramsSectionTab extends StatelessWidget {
  const _ProgramsSectionTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AfTokens t = context.af;
    final BorderRadius radius = BorderRadius.circular(t.radiusPill);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: selected ? t.accent : t.bgCard,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: selected ? t.accent : t.borderLine,
                width: 1.5,
              ),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? Colors.white : t.textPrimary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// My programs: the user's own programs, newest actions on each card.
class _MyProgramsSection extends StatelessWidget {
  const _MyProgramsSection({required this.onShowProgress});

  final ValueChanged<String> onShowProgress;

  @override
  Widget build(BuildContext context) {
    final AfTokens t = context.af;
    final AppState state = AfAppScope.of(context);
    final List<Program> programs = state.programs;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Text(
                AfStrings.programsIntro,
                style: AfText.muted(t),
              ),
            ),
            const SizedBox(width: 8),
            AfButton(
              label: AfStrings.programsNew,
              variant: AfButtonVariant.tint,
              size: AfButtonSize.compact,
              onPressed: () => _openProgramEditor(context, state),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (programs.isEmpty)
          AfCard(
            padding: const EdgeInsets.all(24),
            child: Text(
              AfStrings.programsEmpty,
              textAlign: TextAlign.center,
              style: AfText.muted(t),
            ),
          )
        else
          for (final Program program in programs) ...<Widget>[
            _ProgramCard(
              program: program,
              onShowProgress: () => onShowProgress(program.id),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

/// Pre-existing programs: a read-only library whose data is empty for now.
class _PreExistingProgramsSection extends StatelessWidget {
  const _PreExistingProgramsSection({required this.templates});

  final List<ProgramTemplate> templates;

  @override
  Widget build(BuildContext context) {
    final AfTokens t = context.af;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(AfStrings.programsPreExistingIntro, style: AfText.muted(t)),
        const SizedBox(height: 12),
        if (templates.isEmpty)
          AfCard(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: <Widget>[
                Text(
                  AfStrings.programsPreExistingEmptyTitle,
                  textAlign: TextAlign.center,
                  style: AfText.strong(t, size: 15),
                ),
                const SizedBox(height: 6),
                Text(
                  AfStrings.programsPreExistingEmptyBody,
                  textAlign: TextAlign.center,
                  style: AfText.muted(t),
                ),
              ],
            ),
          )
        else
          for (final ProgramTemplate template in templates) ...<Widget>[
            AfCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(template.name, style: AfText.strong(t, size: 15)),
                  if (template.description.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(template.description, style: AfText.muted(t)),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    AfStrings.fill(AfStrings.programsMeta, <String, Object?>{
                      'duration': template.duration,
                      'frequency': template.frequency,
                      'count': template.exercises.length,
                    }),
                    style: AfText.muted(t),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

/// The progression graphs: a mode toggle (exercise / program), a picker and
/// the line chart card. All numbers come from `lib/state/progression.dart`.
class _ProgressionSection extends StatelessWidget {
  const _ProgressionSection({
    required this.mode,
    required this.exerciseName,
    required this.programId,
    required this.showAllPoints,
    required this.onModeChanged,
    required this.onExerciseChanged,
    required this.onProgramChanged,
    required this.onShowAllChanged,
  });

  final _ProgressionMode mode;
  final String? exerciseName;
  final String? programId;
  final bool showAllPoints;
  final ValueChanged<_ProgressionMode> onModeChanged;
  final ValueChanged<String> onExerciseChanged;
  final ValueChanged<String> onProgramChanged;
  final ValueChanged<bool> onShowAllChanged;

  @override
  Widget build(BuildContext context) {
    final AppState state = AfAppScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: AfButton(
                label: AfStrings.programsProgressionByExercise,
                variant: mode == _ProgressionMode.exercise
                    ? AfButtonVariant.primary
                    : AfButtonVariant.secondary,
                size: AfButtonSize.medium,
                expand: true,
                onPressed: () => onModeChanged(_ProgressionMode.exercise),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AfButton(
                label: AfStrings.programsProgressionByProgram,
                variant: mode == _ProgressionMode.program
                    ? AfButtonVariant.primary
                    : AfButtonVariant.secondary,
                size: AfButtonSize.medium,
                expand: true,
                onPressed: () => onModeChanged(_ProgressionMode.program),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (mode == _ProgressionMode.exercise)
          _exerciseView(context, state)
        else
          _programView(context, state),
      ],
    );
  }

  Widget _exerciseView(BuildContext context, AppState state) {
    final AfTokens t = context.af;
    final List<String> names = loggedExerciseNames(state.history);
    if (names.isEmpty) {
      return const _EmptyProgressionCard(
        message: AfStrings.programsProgressionEmpty,
      );
    }
    final String selected = exerciseName != null && names.contains(exerciseName)
        ? exerciseName!
        : names.first;
    final List<ProgressionPoint> points =
        exerciseProgression(state.history, selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _pickerLabel(t, AfStrings.programsProgressionExerciseLabel),
        DropdownButtonFormField<String>(
          key: ValueKey<String>('progression-exercise-$selected'),
          initialValue: selected,
          isExpanded: true,
          style: AfText.strong(t, size: 13),
          items: <DropdownMenuItem<String>>[
            for (final String name in names)
              DropdownMenuItem<String>(
                value: name,
                child: Text(name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (String? value) {
            if (value != null) onExerciseChanged(value);
          },
        ),
        const SizedBox(height: 12),
        _chartCard(
          context,
          title: selected,
          points: points,
          emptyMessage: AfStrings.fill(
            AfStrings.programsProgressionNoExerciseData,
            <String, Object?>{'name': selected},
          ),
        ),
      ],
    );
  }

  Widget _programView(BuildContext context, AppState state) {
    final AfTokens t = context.af;
    final List<Program> programs = state.programs;
    if (programs.isEmpty) {
      return const _EmptyProgressionCard(
        message: AfStrings.programsProgressionNoPrograms,
      );
    }
    final Program? requested =
        programs.where((Program p) => p.id == programId).firstOrNull;
    final Program selected = requested ?? programs.first;
    final List<ProgressionPoint> points =
        programProgression(state.history, selected.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _pickerLabel(t, AfStrings.programsProgressionProgramLabel),
        DropdownButtonFormField<String>(
          key: ValueKey<String>('progression-program-${selected.id}'),
          initialValue: selected.id,
          isExpanded: true,
          style: AfText.strong(t, size: 13),
          items: <DropdownMenuItem<String>>[
            for (final Program program in programs)
              DropdownMenuItem<String>(
                value: program.id,
                child: Text(program.name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (String? value) {
            if (value != null) onProgramChanged(value);
          },
        ),
        const SizedBox(height: 12),
        _chartCard(
          context,
          title: selected.name,
          points: points,
          emptyMessage: AfStrings.fill(
            AfStrings.programsProgressionNoProgramData,
            <String, Object?>{'name': selected.name},
          ),
        ),
      ],
    );
  }

  Widget _pickerLabel(AfTokens t, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: AfText.muted(t, weight: FontWeight.w600),
      ),
    );
  }

  Widget _chartCard(
    BuildContext context, {
    required String title,
    required List<ProgressionPoint> points,
    required String emptyMessage,
  }) {
    final AfTokens t = context.af;
    final List<ProgressionPoint> visible =
        showAllPoints ? points : recentPoints(points, 12);
    return AfCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(title, style: AfText.strong(t, size: 15)),
          const SizedBox(height: 2),
          Text(
            AfStrings.programsProgressionMetricHint,
            style: AfText.muted(t, size: 11),
          ),
          const SizedBox(height: 10),
          if (points.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text(
                emptyMessage,
                textAlign: TextAlign.center,
                style: AfText.muted(t),
              ),
            )
          else ...<Widget>[
            Row(
              children: <Widget>[
                _WindowButton(
                  label: AfStrings.programsProgressionWindowRecent,
                  selected: !showAllPoints,
                  onTap: () => onShowAllChanged(false),
                ),
                const SizedBox(width: 6),
                _WindowButton(
                  label: AfStrings.programsProgressionWindowAll,
                  selected: showAllPoints,
                  onTap: () => onShowAllChanged(true),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _ProgressionChart(points: visible, semanticsName: title),
            const SizedBox(height: 10),
            _ChartSummary(points: visible),
          ],
        ],
      ),
    );
  }
}

class _EmptyProgressionCard extends StatelessWidget {
  const _EmptyProgressionCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final AfTokens t = context.af;
    return AfCard(
      padding: const EdgeInsets.all(24),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: AfText.muted(t),
      ),
    );
  }
}

/// The "Last 12" / "All" window toggle under the chart title.
class _WindowButton extends StatelessWidget {
  const _WindowButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AfTokens t = context.af;
    final BorderRadius radius = BorderRadius.circular(t.radiusPill);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: selected ? t.accentTint : t.bgCard,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 64),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: selected ? t.accent : t.borderLine,
                width: 1.5,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: selected ? t.accentTintText : t.textPrimary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Text summary under the chart: latest volume, change vs previous session,
/// and how many sessions are shown.
class _ChartSummary extends StatelessWidget {
  const _ChartSummary({required this.points});

  final List<ProgressionPoint> points;

  @override
  Widget build(BuildContext context) {
    final AfTokens t = context.af;
    final ProgressionPoint last = points.last;
    final String latest = AfStrings.fill(
      AfStrings.programsProgressionLatest,
      <String, Object?>{'volume': _trim(last.volumeKg)},
    );
    String? change;
    if (points.length > 1) {
      final double delta = last.volumeKg - points[points.length - 2].volumeKg;
      final String sign = delta > 0 ? '+' : (delta < 0 ? '-' : '');
      change = AfStrings.fill(
        AfStrings.programsProgressionChange,
        <String, Object?>{'delta': '$sign${_trim(delta.abs())}'},
      );
    }
    final String sessions = AfStrings.fill(
      AfStrings.programsProgressionSessions,
      <String, Object?>{'count': points.length},
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(latest, style: AfText.strong(t, size: 14)),
        if (change != null) ...<Widget>[
          const SizedBox(height: 2),
          Text(
            change,
            style: AfText.muted(t, size: 12, weight: FontWeight.w600),
          ),
        ],
        const SizedBox(height: 2),
        Text(sessions, style: AfText.muted(t, size: 11)),
      ],
    );
  }
}

/// The line chart: volume per session, oldest on the left.
///
/// The canvas carries a [Semantics] label summarising the series; the same
/// numbers are also printed in [_ChartSummary] below the chart, so the graph
/// is usable with a screen reader.
class _ProgressionChart extends StatelessWidget {
  const _ProgressionChart({required this.points, required this.semanticsName});

  final List<ProgressionPoint> points;
  final String semanticsName;

  @override
  Widget build(BuildContext context) {
    final AfTokens t = context.af;
    final String label = AfStrings.fill(
      AfStrings.programsProgressionChartSemantics,
      <String, Object?>{
        'name': semanticsName,
        'count': points.length,
        'first': _trim(points.first.volumeKg),
        'last': _trim(points.last.volumeKg),
      },
    );
    return Semantics(
      container: true,
      label: label,
      child: ExcludeSemantics(
        child: SizedBox(
          height: 190,
          width: double.infinity,
          child: CustomPaint(
            painter: _ProgressionChartPainter(
              points: points,
              line: t.accent,
              grid: t.borderLine,
              labelColor: t.textMuted,
              pointFill: t.bgCard,
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressionChartPainter extends CustomPainter {
  _ProgressionChartPainter({
    required this.points,
    required this.line,
    required this.grid,
    required this.labelColor,
    required this.pointFill,
  });

  final List<ProgressionPoint> points;
  final Color line;
  final Color grid;
  final Color labelColor;
  final Color pointFill;

  @override
  void paint(Canvas canvas, Size size) {
    const double left = 44;
    const double right = 10;
    const double top = 12;
    const double bottom = 26;
    final Rect area = Rect.fromLTRB(
      left,
      top,
      size.width - right,
      size.height - bottom,
    );
    if (area.width <= 0 || area.height <= 0) return;

    double maxValue = 0;
    for (final ProgressionPoint point in points) {
      if (point.volumeKg > maxValue) maxValue = point.volumeKg;
    }
    if (maxValue <= 0) maxValue = 1;
    final double axisMax = maxValue;

    final Paint gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (int i = 0; i <= 2; i++) {
      final double value = axisMax * i / 2;
      final double y = area.bottom - area.height * (value / axisMax);
      canvas.drawLine(Offset(area.left, y), Offset(area.right, y), gridPaint);
      _paintText(
        canvas,
        _trim(value),
        Offset(0, y - 6),
        maxWidth: left - 6,
        align: TextAlign.right,
        color: labelColor,
      );
    }

    Offset pointAt(int index) {
      final double x = points.length == 1
          ? area.center.dx
          : area.left + area.width * index / (points.length - 1);
      final double y =
          area.bottom - area.height * (points[index].volumeKg / axisMax);
      return Offset(x, y);
    }

    if (points.length > 1) {
      final Path path = Path();
      for (int i = 0; i < points.length; i++) {
        final Offset p = pointAt(i);
        if (i == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    final Paint fill = Paint()..color = line;
    final Paint ring = Paint()..color = pointFill;
    for (int i = 0; i < points.length; i++) {
      final Offset p = pointAt(i);
      canvas.drawCircle(p, 4.5, ring);
      canvas.drawCircle(p, 3.5, fill);
    }

    // X labels: the first and last session dates only, so they never crowd at
    // 360 dp.
    final String firstDate = _dateLabel(points.first.atUtc);
    final String lastDate = _dateLabel(points.last.atUtc);
    if (points.length == 1) {
      _paintText(
        canvas,
        firstDate,
        Offset(area.left, area.bottom + 8),
        maxWidth: area.width,
        align: TextAlign.center,
        color: labelColor,
      );
    } else {
      _paintText(
        canvas,
        firstDate,
        Offset(area.left, area.bottom + 8),
        maxWidth: area.width / 2,
        align: TextAlign.left,
        color: labelColor,
      );
      if (lastDate != firstDate) {
        _paintText(
          canvas,
          lastDate,
          Offset(area.right - area.width / 2, area.bottom + 8),
          maxWidth: area.width / 2,
          align: TextAlign.right,
          color: labelColor,
        );
      }
    }
  }

  void _paintText(
    Canvas canvas,
    String text,
    Offset anchor, {
    required double maxWidth,
    required TextAlign align,
    required Color color,
  }) {
    if (maxWidth <= 0) return;
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: align,
      maxLines: 1,
    )..layout(maxWidth: maxWidth);
    double dx = anchor.dx;
    if (align == TextAlign.right) {
      dx = anchor.dx + maxWidth - painter.width;
    } else if (align == TextAlign.center) {
      dx = anchor.dx + (maxWidth - painter.width) / 2;
    }
    painter.paint(canvas, Offset(dx, anchor.dy));
  }

  String _dateLabel(String iso) {
    final DateTime? parsed = DateTime.tryParse(iso);
    if (parsed == null) return iso;
    return intl.DateFormat('MMM d').format(parsed);
  }

  @override
  bool shouldRepaint(covariant _ProgressionChartPainter oldDelegate) {
    if (oldDelegate.line != line ||
        oldDelegate.grid != grid ||
        oldDelegate.labelColor != labelColor ||
        oldDelegate.pointFill != pointFill) {
      return true;
    }
    if (oldDelegate.points.length != points.length) return true;
    for (int i = 0; i < points.length; i++) {
      final ProgressionPoint a = oldDelegate.points[i];
      final ProgressionPoint b = points[i];
      if (a.sessionId != b.sessionId ||
          a.volumeKg != b.volumeKg ||
          a.atUtc != b.atUtc) {
        return true;
      }
    }
    return false;
  }
}

class _ProgramCard extends StatelessWidget {
  const _ProgramCard({
    required this.program,
    required this.onShowProgress,
  });

  final Program program;
  final VoidCallback onShowProgress;

  @override
  Widget build(BuildContext context) {
    final AfTokens t = context.af;
    final AppState state = AfAppScope.of(context);

    return AfCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          program.name,
                          style: AfText.strong(t, size: 16),
                        ),
                        AfBadge(
                          label: program.splitGroup.isEmpty
                              ? program.type
                              : program.splitGroup,
                          fontSize: 10,
                        ),
                        if (program.active)
                          const AfBadge(
                            label: AfStrings.badgeCurrent,
                            tone: AfBadgeTone.green,
                            fontSize: 10,
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AfStrings.fill(AfStrings.programsMeta, <String, Object?>{
                        'duration': program.duration,
                        'frequency': program.frequency,
                        'count': program.exercises.length,
                      }),
                      style: AfText.muted(t),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _ProgramExerciseList(program: program),
          const SizedBox(height: 8),
          AfButton(
            label: AfStrings.programsStart,
            size: AfButtonSize.medium,
            expand: true,
            onPressed: () {
              state.startProgramWorkout(
                program.id,
                program.type == 'Micro' ? 'micro' : 'full',
              );
              Navigator.of(context).pushNamed(AfScreen.activeWorkout);
            },
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              AfButton(
                label: AfStrings.programsProgress,
                variant: AfButtonVariant.tint,
                size: AfButtonSize.compact,
                onPressed: onShowProgress,
              ),
              AfButton(
                label: AfStrings.programsEdit,
                variant: AfButtonVariant.secondary,
                size: AfButtonSize.compact,
                onPressed: () =>
                    _openProgramEditor(context, state, existing: program),
              ),
              if (!program.active)
                AfButton(
                  label: AfStrings.programsSetCurrent,
                  variant: AfButtonVariant.secondary,
                  size: AfButtonSize.compact,
                  onPressed: () => state.setActiveProgram(program.id),
                ),
              AfButton(
                label: AfStrings.programsDelete,
                variant: AfButtonVariant.danger,
                size: AfButtonSize.compact,
                onPressed: () => _confirmDelete(context, state, program),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static Future<void> _confirmDelete(
    BuildContext context,
    AppState state,
    Program program,
  ) async {
    final AfTokens t = context.af;
    await AfDialog.show<void>(
      context,
      title: AfStrings.fill(AfStrings.programsDeleteTitle, <String, Object?>{
        'name': program.name,
      }),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            AfStrings.fill(AfStrings.programsDeleteBody, <String, Object?>{
              'name': program.name,
            }),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (program.active) ...<Widget>[
            const SizedBox(height: 12),
            AfSubtle(
              padding: const EdgeInsets.all(10),
              child: Container(
                padding: const EdgeInsets.only(left: 10),
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: t.warning, width: 3),
                  ),
                ),
                child: Text(
                  AfStrings.programsDeleteActiveWarning,
                  style: TextStyle(
                    color: t.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    height: 1.5,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
      actions: <Widget>[
        AfButton(
          label: AfStrings.cancel,
          variant: AfButtonVariant.secondary,
          size: AfButtonSize.compact,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AfButton(
          label: AfStrings.programsDelete,
          variant: AfButtonVariant.danger,
          size: AfButtonSize.compact,
          onPressed: () {
            Navigator.of(context).pop();
            state.deleteProgram(program.id);
          },
        ),
      ],
    );
  }
}

/// The exercise list of one program card.
///
/// The rows can be dragged by their handle; the drop saves the new order
/// straight away (there is no separate "save order" step).
class _ProgramExerciseList extends StatelessWidget {
  const _ProgramExerciseList({required this.program});

  final Program program;

  @override
  Widget build(BuildContext context) {
    final AfTokens t = context.af;
    final AppState state = AfAppScope.of(context);
    final List<ProgramExercise> exercises = program.exercises;

    if (exercises.isEmpty) {
      return AfSubtle(
        padding: const EdgeInsets.all(12),
        child: Text(
          AfStrings.programsNoExercises,
          style: AfText.muted(t),
        ),
      );
    }

    return AfSubtle(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (exercises.length > 1) ...<Widget>[
            Text(
              AfStrings.programsReorderHint,
              style: AfText.muted(t, size: 10),
            ),
            const SizedBox(height: 2),
          ],
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: exercises.length,
            proxyDecorator: (
              Widget child,
              int index,
              Animation<double> animation,
            ) {
              return Material(
                color: t.bgCard,
                elevation: 3,
                borderRadius: BorderRadius.circular(10),
                child: child,
              );
            },
            onReorderItem: (int oldIndex, int newIndex) =>
                state.reorderProgramExercises(
              programId: program.id,
              oldIndex: oldIndex,
              newIndex: newIndex,
            ),
            itemBuilder: (BuildContext context, int index) {
              final ProgramExercise exercise = exercises[index];
              final bool last = index == exercises.length - 1;
              return Container(
                key: ValueKey<String>('${program.id}-${exercise.name}'),
                padding: const EdgeInsets.symmetric(vertical: 2),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: last ? Colors.transparent : t.borderLine,
                    ),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '${index + 1}. ${exercise.name}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: t.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              height: 1.5,
                            ),
                          ),
                          // The targets sit under the name so a long exercise
                          // name and its sets both fit at 360 dp next to the
                          // drag handle.
                          Text(
                            AfStrings.fill(
                              AfStrings.programsExerciseRow,
                              <String, Object?>{
                                'sets': exercise.sets,
                                'reps': exercise.reps,
                                'kg': _trim(exercise.weightKg),
                              },
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AfText.muted(t, size: 10),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (exercises.length > 1)
                      ReorderableDragStartListener(
                        index: index,
                        child: Tooltip(
                          message: AfStrings.programsReorderTooltip,
                          child: Container(
                            width: 44,
                            height: 44,
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.drag_handle,
                              size: 20,
                              color: t.textMuted,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// The program editor, used to create a program and to edit an existing one
/// (`index.html` lines 2242-2488).
///
/// The program itself only asks for a name: sets, reps and weight belong to
/// each exercise row, because one global value cannot describe a real program.
Future<void> _openProgramEditor(
  BuildContext context,
  AppState state, {
  Program? existing,
}) async {
  final bool editing = existing != null;
  final TextEditingController name =
      TextEditingController(text: existing?.name ?? '');
  final TextEditingController search = TextEditingController();

  final List<ProgramExercise> selected = <ProgramExercise>[
    ...?existing?.exercises,
  ];
  // Every input set ever created, so a removed exercise still has its
  // controllers disposed when the editor closes.
  final List<_ExerciseInputs> createdInputs = <_ExerciseInputs>[];
  _ExerciseInputs inputsFor(ProgramExercise exercise) {
    final _ExerciseInputs entry = _ExerciseInputs(exercise);
    createdInputs.add(entry);
    return entry;
  }

  final Map<String, _ExerciseInputs> inputs = <String, _ExerciseInputs>{
    for (final ProgramExercise exercise in selected)
      exercise.name: inputsFor(exercise),
  };

  String category = 'All';
  bool pickerOpen = false;

  await AfDialog.show<void>(
    context,
    title:
        editing ? AfStrings.programsEditTitle : AfStrings.programsCreateTitle,
    scrollable: true,
    body: StatefulBuilder(
      builder: (BuildContext context, StateSetter setModalState) {
        final AfTokens t = context.af;
        final List<Exercise> matches = state.catalogue.where((Exercise ex) {
          final bool categoryMatch =
              category == 'All' || ex.category == category;
          final String query = search.text.trim().toLowerCase();
          final bool searchMatch = query.isEmpty ||
              ex.name.toLowerCase().contains(query) ||
              ex.description.toLowerCase().contains(query);
          return categoryMatch && searchMatch;
        }).toList();

        Widget numberField(
          String label,
          TextEditingController controller, {
          bool decimal = false,
        }) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(label, style: AfText.muted(t, size: 11)),
              const SizedBox(height: 3),
              AfTextField(
                controller: controller,
                keyboardType: decimal
                    ? const TextInputType.numberWithOptions(decimal: true)
                    : TextInputType.number,
                style: AfText.strong(t, size: 13),
              ),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              AfStrings.programsNameLabel,
              style: AfText.muted(t, weight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            AfTextField(
              controller: name,
              hint: AfStrings.programsNamePlaceholder,
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Text(
                  AfStrings.fill(
                      AfStrings.programsSelectedExercises, <String, Object?>{
                    'count': selected.length,
                  }),
                  style: AfText.strong(t, size: 12),
                ),
                const Spacer(),
                AfButton(
                  label: pickerOpen
                      ? AfStrings.programsDoneSelecting
                      : AfStrings.programsAddExercise,
                  variant: AfButtonVariant.tint,
                  size: AfButtonSize.compact,
                  onPressed: () =>
                      setModalState(() => pickerOpen = !pickerOpen),
                ),
              ],
            ),
            if (selected.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                AfStrings.programsPerExercise,
                style: AfText.muted(t, size: 11),
              ),
              const SizedBox(height: 8),
              if (selected.length > 1) ...<Widget>[
                Text(
                  AfStrings.programsReorderHint,
                  style: AfText.muted(t, size: 10),
                ),
                const SizedBox(height: 6),
              ],
              ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: selected.length,
                proxyDecorator: (
                  Widget child,
                  int index,
                  Animation<double> animation,
                ) {
                  return Material(
                    color: t.bgCard,
                    elevation: 3,
                    borderRadius: BorderRadius.circular(10),
                    child: child,
                  );
                },
                onReorderItem: (int oldIndex, int newIndex) {
                  setModalState(() {
                    selected.insert(
                      newIndex,
                      selected.removeAt(oldIndex),
                    );
                  });
                },
                itemBuilder: (BuildContext context, int index) {
                  final ProgramExercise exercise = selected[index];
                  return Padding(
                    key: ValueKey<String>(exercise.name),
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AfSubtle(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  exercise.name,
                                  style: AfText.strong(t, size: 12),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 4),
                              if (selected.length > 1)
                                ReorderableDragStartListener(
                                  index: index,
                                  child: Tooltip(
                                    message: AfStrings.programsReorderTooltip,
                                    child: Container(
                                      width: 40,
                                      height: 40,
                                      alignment: Alignment.center,
                                      child: Icon(
                                        Icons.drag_handle,
                                        size: 20,
                                        color: t.textMuted,
                                      ),
                                    ),
                                  ),
                                ),
                              Tooltip(
                                message: AfStrings.programsRemoveExercise,
                                child: GestureDetector(
                                  onTap: () => setModalState(() {
                                    selected.removeWhere(
                                      (ProgramExercise e) =>
                                          e.name == exercise.name,
                                    );
                                    inputs.remove(exercise.name);
                                  }),
                                  child: Container(
                                    width: 40,
                                    height: 40,
                                    alignment: Alignment.center,
                                    child: Text(
                                      '✕',
                                      style: TextStyle(
                                        color: t.textMuted,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: <Widget>[
                              Expanded(
                                child: numberField(
                                  AfStrings.programsSetsLabel,
                                  inputs[exercise.name]!.sets,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: numberField(
                                  AfStrings.programsRepsLabel,
                                  inputs[exercise.name]!.reps,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: numberField(
                                  AfStrings.programsWeightLabel,
                                  inputs[exercise.name]!.weight,
                                  decimal: true,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
            if (pickerOpen) ...<Widget>[
              const SizedBox(height: 8),
              AfTextField(
                controller: search,
                onChanged: (_) => setModalState(() {}),
                hint: AfStrings.discoverSearchPlaceholder,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final String cat in const <String>[
                    'All',
                    'Chest',
                    'Shoulders',
                    'Back',
                    'Core',
                    'Arms',
                    'Legs',
                    'Custom',
                  ])
                    AfButton(
                      label: cat,
                      variant: category == cat
                          ? AfButtonVariant.primary
                          : AfButtonVariant.secondary,
                      size: AfButtonSize.compact,
                      onPressed: () => setModalState(() => category = cat),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 176),
                child: SingleChildScrollView(
                  child: Column(
                    children: <Widget>[
                      for (final Exercise exercise in matches)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            exercise.name,
                            style: AfText.strong(t, size: 13),
                          ),
                          subtitle: Text(
                            exercise.category,
                            style: AfText.muted(t, size: 11),
                          ),
                          trailing: selected.any(
                            (ProgramExercise e) => e.name == exercise.name,
                          )
                              ? const Icon(Icons.check, size: 18)
                              : const Icon(Icons.add, size: 18),
                          onTap: () {
                            setModalState(() {
                              if (selected.any(
                                (ProgramExercise e) => e.name == exercise.name,
                              )) {
                                selected.removeWhere(
                                  (ProgramExercise e) =>
                                      e.name == exercise.name,
                                );
                                inputs.remove(exercise.name);
                              } else {
                                final ProgramExercise added = ProgramExercise(
                                  name: exercise.name,
                                  sets: exercise.defaultSets,
                                  reps: exercise.defaultReps,
                                  weightKg: exercise.defaultKg,
                                  exerciseId: exercise.id,
                                );
                                selected.add(added);
                                inputs[exercise.name] = inputsFor(added);
                              }
                            });
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        );
      },
    ),
    actions: <Widget>[
      AfButton(
        label: AfStrings.cancel,
        variant: AfButtonVariant.secondary,
        size: AfButtonSize.compact,
        onPressed: () => Navigator.of(context).pop(),
      ),
      AfButton(
        label: editing ? AfStrings.programsSaveChanges : AfStrings.programsSave,
        size: AfButtonSize.compact,
        onPressed: () {
          if (name.text.trim().isEmpty) {
            state.showToast(
              AfStrings.programsNameRequired,
              kind: ToastKind.danger,
            );
            return;
          }
          if (selected.isEmpty) {
            state.showToast(
              AfStrings.programsExerciseRequired,
              kind: ToastKind.danger,
            );
            return;
          }
          final List<ProgramExercise> exercises = <ProgramExercise>[
            for (final ProgramExercise exercise in selected)
              inputs[exercise.name]!.apply(exercise),
          ];
          if (editing) {
            state.updateProgram(
              id: existing.id,
              name: name.text.trim(),
              exercises: exercises,
            );
          } else {
            final Program created = state.createProgram(
              name: name.text.trim(),
              exercises: exercises,
            );
            state.showToast(
              AfStrings.fill(AfStrings.programsCreatedToast, <String, Object?>{
                'name': created.name,
              }),
              kind: ToastKind.success,
            );
          }
          Navigator.of(context).pop();
        },
      ),
    ],
  );

  // The dialog keeps rebuilding its fields while it fades out, so the
  // controllers are only released once the exit transition has finished.
  await Future<void>.delayed(const Duration(milliseconds: 300));
  for (final _ExerciseInputs input in createdInputs) {
    input.dispose();
  }
  name.dispose();
  search.dispose();
}

/// The three number boxes that belong to one selected exercise.
class _ExerciseInputs {
  _ExerciseInputs(ProgramExercise exercise)
      : sets = TextEditingController(text: '${exercise.sets}'),
        reps = TextEditingController(text: '${exercise.reps}'),
        weight = TextEditingController(text: _trim(exercise.weightKg));

  final TextEditingController sets;
  final TextEditingController reps;
  final TextEditingController weight;

  /// Reads the boxes back into an exercise, keeping the stored value when a box
  /// is empty or unreadable.
  ProgramExercise apply(ProgramExercise exercise) {
    final int? enteredSets = int.tryParse(sets.text.trim());
    final int? enteredReps = int.tryParse(reps.text.trim());
    final double? enteredWeight = double.tryParse(weight.text.trim());
    return exercise.copyWith(
      sets: enteredSets == null ? exercise.sets : enteredSets.clamp(1, 20),
      reps: enteredReps == null ? exercise.reps : enteredReps.clamp(1, 999),
      weightKg: enteredWeight == null
          ? exercise.weightKg
          : enteredWeight.clamp(0, 999.9),
    );
  }

  void dispose() {
    sets.dispose();
    reps.dispose();
    weight.dispose();
  }
}

String _trim(double value) {
  final String text = value.toStringAsFixed(1);
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}
