import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/score.dart';
import '../models/student.dart';
import '../providers/student_provider.dart';
import '../models/attendance.dart';
import '../models/homework.dart';
import 'dart:io';
import 'dart:math' as math;

class StudentDetailScreen extends StatefulWidget {
  const StudentDetailScreen({super.key, required this.student});

  final Student student;

  @override
  State<StudentDetailScreen> createState() => _StudentDetailScreenState();
}

class _StudentDetailScreenState extends State<StudentDetailScreen> {
  late Future<List<Score>> _scoresFuture;
  _Granularity _granularity = _Granularity.week;
  bool _alwaysShowValues = false;
  Set<String>? _selectedSubjects; // null or empty => 全部

  @override
  void initState() {
    super.initState();
    _scoresFuture = context.read<StudentProvider>().getScoresByStudent(widget.student.id!);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.student.name)),
      body: FutureBuilder<List<Score>>(
        future: _scoresFuture,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final scores = snapshot.data!;
          if (scores.isEmpty) {
            return const Center(child: Text('暂无成绩，请先导入或录入成绩'));
          }

          // Group by subject
          final Map<String, List<Score>> bySubject = {};
          for (final s in scores) {
            bySubject.putIfAbsent(s.subject, () => []).add(s);
          }
          for (final list in bySubject.values) {
            list.sort((a, b) => a.examDate.compareTo(b.examDate));
          }

          final filteredMap = _filteredBySubject(bySubject);

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('各科成绩走势', style: Theme.of(context).textTheme.titleLarge)),
                    Row(
                      children: [
                        const Text('显示数值', style: TextStyle(fontSize: 12)),
                        const SizedBox(width: 6),
                        Switch.adaptive(
                          value: _alwaysShowValues,
                          onChanged: (filteredMap.length == 1)
                              ? (v) => setState(() => _alwaysShowValues = v)
                              : null,
                        ),
                      ],
                    ),
                    const SizedBox(width: 8),
                    _GranularityPicker(
                      value: _granularity,
                      onChanged: (g) => setState(() => _granularity = g!),
                    ),
                    const SizedBox(width: 8),
                    _SubjectMultiPicker(
                      subjects: bySubject.keys.toList(),
                      selected: _selectedSubjects,
                      onChanged: (set) => setState(() {
                        _selectedSubjects = (set == null || set.isEmpty) ? null : set;
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(height: 300, child: _buildLineChart(filteredMap)),
                const SizedBox(height: 24),
                Text('学科优势雷达图（平均分）', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                SizedBox(height: 300, child: _buildRadarChart(bySubject)),
                const SizedBox(height: 24),
                _AttendanceAndHomework(studentId: widget.student.id!),
                const SizedBox(height: 24),
                _HomeworkHistorySection(studentId: widget.student.id!),
              ],
            ),
          );
        },
      ),
    );
  }

  Map<String, List<Score>> _filteredBySubject(Map<String, List<Score>> bySubject) {
    if (_selectedSubjects == null || _selectedSubjects!.isEmpty) return bySubject;
    final Map<String, List<Score>> out = {};
    for (final s in _selectedSubjects!) {
      if (bySubject.containsKey(s)) {
        final list = [...bySubject[s]!];
        list.sort((a,b)=>a.examDate.compareTo(b.examDate));
        out[s] = list;
      }
    }
    return out;
  }

  String? _selectedSubject;
  Widget _buildLineChart(Map<String, List<Score>> bySubject) {
    // Empty state
    if (bySubject.isEmpty) {
      return const Center(child: Text('该学科暂无数据'));
    }
    // Bucket by granularity (day/week/month)
    DateTime normalize(DateTime d) {
      switch (_granularity) {
        case _Granularity.day:
          return DateTime(d.year, d.month, d.day);
        case _Granularity.week:
          final base = DateTime(d.year, d.month, d.day);
          final delta = (base.weekday + 6) % 7; // Monday-based week start
          return base.subtract(Duration(days: delta));
        case _Granularity.month:
          return DateTime(d.year, d.month, 1);
      }
    }

    final Set<DateTime> bucketSet = {};
    for (final list in bySubject.values) {
      for (final s in list) {
        bucketSet.add(normalize(s.examDate));
      }
    }
    if (bucketSet.isEmpty) {
      return const Center(child: Text('该学科暂无数据'));
    }
    final bucketKeys = bucketSet.toList()..sort();
    final Map<DateTime, int> bucketIndex = {
      for (var i = 0; i < bucketKeys.length; i++) bucketKeys[i]: i
    };
    final int bucketCount = bucketKeys.length;
    final double maxX = (bucketCount - 1).toDouble();
    const int desiredTickCount = 6;
    final int bucketInterval = (bucketCount / desiredTickCount).ceil().clamp(1, 999999);

    final colorPalette = [
      Colors.blue,
      Colors.red,
      Colors.green,
      Colors.orange,
      Colors.purple,
      Colors.teal,
      Colors.brown,
      Colors.pink,
    ];

    int colorIdx = 0;
    final lineBars = <LineChartBarData>[];
    final legend = <_LegendItem>[];
    bySubject.forEach((subject, list) {
      final Map<int, List<double>> valuesByBucket = {};
      for (final s in list) {
        final idx = bucketIndex[normalize(s.examDate)]!;
        (valuesByBucket[idx] ??= []).add(s.score);
      }
      final spots = valuesByBucket.entries
          .map((e) => FlSpot(
                e.key.toDouble(),
                e.value.reduce((a, b) => a + b) / e.value.length,
              ))
          .toList()
        ..sort((a, b) => a.x.compareTo(b.x));
      final color = colorPalette[colorIdx % colorPalette.length];
      colorIdx++;
      legend.add(_LegendItem(name: subject, color: color));
      lineBars.add(LineChartBarData(
        color: color,
        spots: spots,
        isCurved: true,
        barWidth: 3,
        dotData: FlDotData(
          show: true,
          getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
            radius: 2.5,
            color: Colors.white,
            strokeColor: color,
            strokeWidth: 2,
          ),
        ),
      ));
    });

    // if 单科 + 常显，构造 showingTooltipIndicators 来绘制常显分数字标
    List<ShowingTooltipIndicators> showing = const [];
    if (_alwaysShowValues && lineBars.length == 1) {
      final bar = lineBars.first;
      showing = [
        ShowingTooltipIndicators(
          bar.spots.map((s) => LineBarSpot(bar, 0, s)).toList(),
        )
      ];
    }

    // Dynamic Y-axis range and interval
    double minY = double.infinity;
    double maxYVal = -double.infinity;
    for (final bar in lineBars) {
      for (final s in bar.spots) {
        if (s.y < minY) minY = s.y;
        if (s.y > maxYVal) maxYVal = s.y;
      }
    }
    if (!minY.isFinite || !maxYVal.isFinite) {
      minY = 0;
      maxYVal = 100;
    }
    final range = (maxYVal - minY).clamp(5, 1000);
    // pad 10% of range
    final pad = range * 0.1;
    double dynMinY = math.max(0, minY - pad);
    double dynMaxY = math.min(100, maxYVal + pad);
    if (dynMaxY - dynMinY < 5) dynMaxY = dynMinY + 5; // ensure visible

    // choose about 5-6 steps
    final idealSteps = 5;
    final rawStep = (dynMaxY - dynMinY) / idealSteps;
    double niceStep() {
      if (rawStep <= 0) return 10;
      final pow10 = math.pow(10, (math.log(rawStep) / math.ln10).floor());
      final div = rawStep / pow10;
      double niceDiv;
      if (div < 1.5) niceDiv = 1;
      else if (div < 3) niceDiv = 2;
      else if (div < 7) niceDiv = 5;
      else niceDiv = 10;
      return niceDiv * pow10;
    }
    final step = niceStep();
    dynMinY = (dynMinY / step).floor() * step;
    dynMaxY = (dynMaxY / step).ceil() * step;

    final chart = LineChart(
      LineChartData(
        minY: dynMinY,
        maxY: dynMaxY,
        minX: 0,
        maxX: maxX,
        lineBarsData: lineBars,
        showingTooltipIndicators: showing,
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 36,
              interval: step,
              getTitlesWidget: (v, meta) => Text(v.toStringAsFixed(v % 1 == 0 ? 0 : 1), style: const TextStyle(fontSize: 10)),
            ),
          ),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 30,
              interval: 1,
              getTitlesWidget: (value, meta) {
                final idx = value.round();
                if (idx < 0 || idx >= bucketKeys.length) return const SizedBox.shrink();
                if (idx % bucketInterval != 0 && idx != 0 && idx != maxX.round()) {
                  return const SizedBox.shrink();
                }
                final d = bucketKeys[idx];
                String label;
                switch (_granularity) {
                  case _Granularity.day:
                    label = '${d.month}/${d.day}';
                    break;
                  case _Granularity.week:
                    label = '${d.month}/${d.day}';
                    break;
                  case _Granularity.month:
                    label = '${d.year}/${d.month}';
                    break;
                }
                return SideTitleWidget(
                  axisSide: meta.axisSide,
                  child: Text(label, style: const TextStyle(fontSize: 10)),
                );
              },
            ),
          ),
        ),
        gridData: const FlGridData(show: true),
        borderData: FlBorderData(show: true),
         lineTouchData: LineTouchData(
           enabled: true,
           handleBuiltInTouches: !(_alwaysShowValues && lineBars.length == 1),
           touchTooltipData: LineTouchTooltipData(
             getTooltipItems: (touchedSpots) {
               return touchedSpots.map((ts) {
                 final subjectIndex = lineBars.indexOf(ts.bar);
                 final subjectName = subjectIndex >= 0 && subjectIndex < legend.length ? legend[subjectIndex].name : '';
                 return LineTooltipItem(
                   '$subjectName\n${_fmtBucketLabel(ts.x, bucketKeys)}: ${ts.y.toStringAsFixed(1)}',
                   const TextStyle(color: Colors.white, fontSize: 12),
                 );
               }).toList();
             },
           ),
         ),
      ),
    );

    return LayoutBuilder(builder: (context, constraints) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(height: 240, width: constraints.maxWidth, child: chart),
          const SizedBox(height: 8),
          if (legend.length > 1)
            _LegendWrap(items: legend),
        ],
      );
    });
  }

  String _fmtBucketLabel(double x, List<DateTime> bucketKeys) {
    final i = x.round().clamp(0, bucketKeys.length - 1);
    final d = bucketKeys[i];
    switch (_granularity) {
      case _Granularity.day:
        return '${d.month}/${d.day}';
      case _Granularity.week:
        return '${d.month}/${d.day}';
      case _Granularity.month:
        return '${d.year}/${d.month}';
    }
  }

  Widget _buildRadarChart(Map<String, List<Score>> bySubject) {
    final subjects = bySubject.keys.toList();
    final averages = subjects
        .map((subj) => bySubject[subj]!.map((s) => s.score).fold<double>(0, (a, b) => a + b) / bySubject[subj]!.length)
        .toList();

    return RadarChart(
      RadarChartData(
        radarTouchData: RadarTouchData(enabled: true),
        dataSets: [
          RadarDataSet(
            fillColor: Colors.blue.withOpacity(0.2),
            borderColor: Colors.blue,
            entryRadius: 2,
            dataEntries: averages.map((v) => RadarEntry(value: v)).toList(),
          ),
        ],
        radarBackgroundColor: Colors.transparent,
        borderData: FlBorderData(show: false),
        titleTextStyle: const TextStyle(color: Colors.black87, fontSize: 12),
        getTitle: (index, angle) {
          return RadarChartTitle(text: subjects[index % subjects.length]);
        },
        tickCount: 5,
        ticksTextStyle: const TextStyle(color: Colors.grey, fontSize: 10),
        tickBorderData: const BorderSide(color: Colors.grey),
        gridBorderData: const BorderSide(color: Colors.grey),
        radarShape: RadarShape.circle,
        radarBorderData: const BorderSide(color: Colors.grey),
      ),
    );
  }
}

class _AttendanceAndHomework extends StatelessWidget {
  const _AttendanceAndHomework({required this.studentId});
  final int studentId;

  @override
  Widget build(BuildContext context) {
    final provider = context.read<StudentProvider>();
    return FutureBuilder(
      future: Future.wait([
        provider.getAttendanceByStudent(studentId),
        provider.getPendingHomeworkAll(),
      ]),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();
        final attendance = snapshot.data![0] as List<Attendance>;
        final homeworkAll = snapshot.data![1] as List<Homework>;
        final homework = homeworkAll.where((h) => h.studentId == studentId).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('近期考勤', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            ...attendance.take(5).map((a) => Text('${a.date.month}/${a.date.day} - ${_attLabel(a.status)}')),
            const SizedBox(height: 16),
            Text('待交作业', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            ...homework.take(5).map((h) => Text('[${h.subject}] ${h.title}｜截止 ${h.dueDate.month}/${h.dueDate.day}')),
          ],
        );
      },
    );
  }

  String _attLabel(AttendanceStatus s) {
    switch (s) {
      case AttendanceStatus.present:
        return '出勤';
      case AttendanceStatus.absent:
        return '缺勤';
      case AttendanceStatus.late:
        return '迟到';
      case AttendanceStatus.excused:
        return '请假';
    }
    return '';
  }
}

class _HomeworkHistorySection extends StatelessWidget {
  const _HomeworkHistorySection({required this.studentId});
  final int studentId;

  @override
  Widget build(BuildContext context) {
    final provider = context.read<StudentProvider>();
    return FutureBuilder<List<Homework>>(
      future: provider.getHomeworkByStudent(studentId, onlyPending: false),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();
        final list = snapshot.data!;
        if (list.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('历史作业', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            ...list.take(5).map((h) => Text('[${h.subject}] ${h.title}｜截止 ${h.dueDate.month}/${h.dueDate.day}｜' +
                (h.submittedAt == null ? '未交' : '已交') +
                (h.score == null ? '' : '｜得分 ${h.score}'))),
            const SizedBox(height: 12),
            _HomeworkDayPicker(studentId: studentId),
          ],
        );
      },
    );
  }
}

class _StudentPhotoGrid extends StatelessWidget {
  const _StudentPhotoGrid({required this.studentId});
  final int studentId;

  @override
  Widget build(BuildContext context) {
    final provider = context.read<StudentProvider>();
    return FutureBuilder(
      future: provider.getStudentHomeworkPhotos(studentId),
      builder: (context, snap) {
        final photos = (snap.data ?? []) as List<dynamic>;
        if (photos.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('作业图片（近期）', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 6, crossAxisSpacing: 6),
              itemCount: photos.length.clamp(0, 9),
              itemBuilder: (context, index) {
                final p = photos[index];
                return GestureDetector(
                  onTap: () {
                    Navigator.of(context).push(PageRouteBuilder(
                      opaque: false,
                      pageBuilder: (_, __, ___) => GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          color: Colors.black.withOpacity(0.95),
                          alignment: Alignment.center,
                          child: Image.file(File(p.path)),
                        ),
                      ),
                    ));
                  },
                  child: Image.file(File(p.path), fit: BoxFit.cover),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _HomeworkDayPicker extends StatelessWidget {
  const _HomeworkDayPicker({required this.studentId});
  final int studentId;

  @override
  Widget build(BuildContext context) {
    final provider = context.read<StudentProvider>();
    return FutureBuilder<List<DateTime>>(
      future: provider.getHomeworkDatesByStudent(studentId, maxItems: 30),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.isEmpty) return const SizedBox.shrink();
        final days = snapshot.data!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('按日期查看作业', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: days.map((d) => ActionChip(
                label: Text('${d.month}/${d.day}'),
                onPressed: () => _openHomeworkDay(context, d),
              )).toList(),
            )
          ],
        );
      },
    );
  }

  Future<void> _openHomeworkDay(BuildContext context, DateTime day) async {
    final provider = context.read<StudentProvider>();
    final list = await provider.getHomeworkByStudentOnDate(studentId, day);
    if (list.isEmpty) return;
    // 跳转到独立页
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => _HomeworkDayPage(day: day, items: list)));
  }
}

class _HomeworkDayPage extends StatelessWidget {
  const _HomeworkDayPage({required this.day, required this.items});
  final DateTime day;
  final List<Homework> items;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('作业 ${day.month}/${day.day}')),
      body: ListView.separated(
        itemCount: items.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final h = items[index];
          return ListTile(
            title: Text('[${h.subject}] ${h.title}'),
            subtitle: Text((h.score == null ? '' : '得分 ${h.score}  ') + (h.submittedAt == null ? '未交' : '已交')),
            onTap: () => _openHomeworkDetail(context, h),
          );
        },
      ),
    );
  }

  Future<void> _openHomeworkDetail(BuildContext context, Homework h) async {
    final provider = context.read<StudentProvider>();
    final photos = await provider.getHomeworkPhotos(h.id!);
    // 复用全屏查看逻辑，直接做一个简单的预览页
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.8,
        maxChildSize: 0.95,
        builder: (ctx, controller) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('[${h.subject}] ${h.title}', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text('截止：${h.dueDate.year}-${h.dueDate.month}-${h.dueDate.day}  ${(h.submittedAt==null)?'未交':'已交'}  ${(h.score==null)?'':'得分 ${h.score}'}'),
              const SizedBox(height: 12),
              if (h.totalQuestions!=null) Text('题目总数：${h.totalQuestions}  错题数：${h.wrongQuestions??0}'),
              if ((h.wrongTypes??'').isNotEmpty) Text('错题类型：${h.wrongTypes}'),
              const SizedBox(height: 12),
              Expanded(
                child: photos.isEmpty
                    ? const Center(child: Text('无图片'))
                    : GridView.builder(
                        controller: controller,
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 8, mainAxisSpacing: 8),
                        itemCount: photos.length,
                        itemBuilder: (context, index) => Image.file(File(photos[index].path), fit: BoxFit.cover),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SubjectPicker extends StatefulWidget {
  const _SubjectPicker(this.subjects, {required this.onChanged});
  final List<String> subjects;
  final ValueChanged<String?> onChanged;

  @override
  State<_SubjectPicker> createState() => _SubjectPickerState();
}

class _SubjectPickerState extends State<_SubjectPicker> {
  String? _value;
  static const List<String> _coreSubjects = [
    '语文','数学','英语','物理','化学','生物','历史','地理','政治'
  ];

  @override
  Widget build(BuildContext context) {
    final merged = {..._coreSubjects, ...widget.subjects}.toList();
    merged.sort((a, b) => a.compareTo(b));
    final all = ['全部', ...merged];
    _value ??= '全部';
    return DropdownButton<String>(
      value: _value,
      items: all.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
      onChanged: (v) {
        setState(() => _value = v);
        widget.onChanged(v);
      },
    );
  }
}

enum _Granularity { day, week, month }

class _GranularityPicker extends StatelessWidget {
  const _GranularityPicker({required this.value, required this.onChanged});
  final _Granularity value;
  final ValueChanged<_Granularity?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButton<_Granularity>(
      value: value,
      items: const [
        DropdownMenuItem(value: _Granularity.day, child: Text('日')),
        DropdownMenuItem(value: _Granularity.week, child: Text('周')),
        DropdownMenuItem(value: _Granularity.month, child: Text('月')),
      ],
      onChanged: onChanged,
    );
  }
}

class _SubjectMultiPicker extends StatelessWidget {
  const _SubjectMultiPicker({required this.subjects, required this.selected, required this.onChanged});
  final List<String> subjects;
  final Set<String>? selected; // null/empty => 全部
  final ValueChanged<Set<String>?> onChanged;

  @override
  Widget build(BuildContext context) {
    final merged = {..._SubjectPickerState._coreSubjects, ...subjects}.toList()..sort();
    return IconButton(
      tooltip: '选择学科(多选)\n再次点“全部”可清空选择',
      icon: const Icon(Icons.filter_list),
      onPressed: () async {
        final initial = Set<String>.from(selected ?? <String>{});
        Set<String> temp = Set<String>.from(initial);
        await showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder: (ctx) => DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.6,
            maxChildSize: 0.9,
            builder: (ctx, controller) => StatefulBuilder(
              builder: (ctx, setSt) => Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('选择学科(多选)', style: TextStyle(fontWeight: FontWeight.bold)),
                        TextButton(
                          onPressed: () {
                            temp.clear();
                            setSt(() {});
                          },
                          child: const Text('全部'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView.builder(
                        controller: controller,
                        itemCount: merged.length,
                        itemBuilder: (context, index) {
                          final s = merged[index];
                          final checked = temp.contains(s);
                          return CheckboxListTile(
                            title: Text(s),
                            value: checked,
                            onChanged: (v) {
                              if (v == true) {
                                temp.add(s);
                              } else {
                                temp.remove(s);
                              }
                              setSt(() {});
                            },
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
                        const SizedBox(width: 12),
                        FilledButton(
                          onPressed: () {
                            onChanged(temp.isEmpty ? null : temp);
                            Navigator.pop(ctx);
                          },
                          child: const Text('完成'),
                        ),
                      ],
                    )
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LegendItem {
  _LegendItem({required this.name, required this.color});
  final String name;
  final Color color;
}

class _LegendWrap extends StatelessWidget {
  const _LegendWrap({required this.items});
  final List<_LegendItem> items;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      children: items.map((e) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: e.color, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text(e.name, style: const TextStyle(fontSize: 12)),
          ],
        );
      }).toList(),
    );
  }
}


