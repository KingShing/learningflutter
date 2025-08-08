import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'providers/student_provider.dart';
import 'repositories/score_repository.dart';
import 'repositories/student_repository.dart';
import 'screens/student_list_screen.dart';
import 'screens/overview_screen.dart';
import 'screens/attendance_screen.dart';
import 'screens/homework_screen.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => StudentProvider(StudentRepository(), ScoreRepository()),
        ),
      ],
      child: MaterialApp(
        title: '学生成绩管理',
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
          useMaterial3: true,
        ),
        home: const _RootScaffold(),
      ),
    );
  }
}

class _RootScaffold extends StatefulWidget {
  const _RootScaffold();

  @override
  State<_RootScaffold> createState() => _RootScaffoldState();
}

class _RootScaffoldState extends State<_RootScaffold> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      const OverviewScreen(),
      const StudentListScreen(),
      const AttendanceScreen(),
      const HomeworkScreen(),
    ];
    return Scaffold(
      body: pages[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: '总览'),
          NavigationDestination(icon: Icon(Icons.people_alt_outlined), label: '学生'),
          NavigationDestination(icon: Icon(Icons.checklist_rtl), label: '考勤'),
          NavigationDestination(icon: Icon(Icons.assignment_outlined), label: '作业'),
        ],
        onDestinationSelected: (i) => setState(() => _index = i),
      ),
    );
  }
}
