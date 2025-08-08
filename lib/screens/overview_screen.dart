import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/student_provider.dart';
import '../models/attendance.dart';

class OverviewScreen extends StatelessWidget {
  const OverviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<StudentProvider>();
    final students = provider.students;

    return RefreshIndicator(
      onRefresh: () async => provider.loadStudents(),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('总览', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          FutureBuilder(
            future: Future.wait([
              provider.countAttendanceAnomaliesThisWeek(),
              provider.getPendingHomeworkAll().then((v) => v.length),
            ]),
            builder: (context, snapshot) {
              final anomalies = snapshot.hasData ? (snapshot.data![0] as int) : null;
              final pendingHw = snapshot.hasData ? (snapshot.data![1] as int) : null;
              return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _KpiCard(label: '学生人数', value: students.length.toString(), icon: Icons.group),
                  _KpiCard(label: '本周出勤异常', value: anomalies?.toString() ?? '…', icon: Icons.warning_amber_rounded),
                  _KpiCard(label: '待交作业', value: pendingHw?.toString() ?? '…', icon: Icons.assignment_late_outlined),
            ],
              );
            },
          ),
          const SizedBox(height: 24),
          Text('功能快速入口', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              const _ActionChip(icon: Icons.playlist_add_check_rounded, label: '今日考勤'),
              const _ActionChip(icon: Icons.assignment_add, label: '发布作业'),
              ActionChip(
                avatar: const Icon(Icons.article_outlined, size: 18),
                label: const Text('生成周报'),
                onPressed: () async {
                  final report = await _buildWeeklyReport(context);
                  // ignore: use_build_context_synchronously
                  showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('周报（可复制）'),
                      content: SingleChildScrollView(child: SelectableText(report)),
                      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭'))],
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<String> _buildWeeklyReport(BuildContext context) async {
    final provider = context.read<StudentProvider>();
    final students = provider.students;
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
    final sunday = monday.add(const Duration(days: 6));
    final anomalies = await provider.getAttendanceAnomaliesInRange(monday, sunday);
    final pending = await provider.getPendingHomeworkAll();

    final sb = StringBuffer();
    sb.writeln('【班级周报】${monday.month}/${monday.day}-${sunday.month}/${sunday.day}');
    sb.writeln('学生总数：${students.length}');
    sb.writeln('本周出勤异常：${anomalies.length} 次');
    for (final a in anomalies.take(10)) {
      sb.writeln(' - 学生ID:${a.studentId} 日期:${a.date.month}/${a.date.day} 状态:${_attLabel(a.status)}');
    }
    sb.writeln('待交作业：${pending.length} 条');
    for (final h in pending.take(10)) {
      sb.writeln(' - 学生ID:${h.studentId} [${h.subject}] ${h.title} 截止:${h.dueDate.month}/${h.dueDate.day}');
    }
    sb.writeln('建议：关注缺勤/迟到学生，督促完成即将到期作业。');
    return sb.toString();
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
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.label, required this.value, required this.icon});

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 180,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 8),
          Text(value, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Icon(icon, size: 18),
      label: Text(label),
      onPressed: () {},
    );
  }
}


