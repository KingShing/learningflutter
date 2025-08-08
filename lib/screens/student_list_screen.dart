import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/student_provider.dart';
import 'student_detail_screen.dart';

class StudentListScreen extends StatefulWidget {
  const StudentListScreen({super.key});

  @override
  State<StudentListScreen> createState() => _StudentListScreenState();
}

class _StudentListScreenState extends State<StudentListScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<StudentProvider>().loadStudents();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<StudentProvider>();
    final students = provider.students;

    return Scaffold(
      appBar: AppBar(
        title: const Text('学生成绩管理'),
        actions: [
          IconButton(
            tooltip: '从Excel导入',
            icon: const Icon(Icons.file_upload_outlined),
            onPressed: () async {
              final res = await provider.importFromExcelInteractive();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('${res.message}：共${res.importedRows}行，新增学生${res.createdStudents}人，成绩${res.createdScores}条')),
              );
            },
          )
        ],
      ),
      body: students.isEmpty
          ? const Center(child: Text('暂无学生数据，点击右上角从Excel导入，或点击右下角添加学生'))
          : ListView.separated(
              itemCount: students.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final s = students[index];
                return ListTile(
                  title: Text(s.name),
                  subtitle: s.className == null || s.className!.isEmpty ? null : Text(s.className!),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => StudentDetailScreen(student: s)),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddStudentDialog(context),
        child: const Icon(Icons.add),
      ),
    );
  }

  Future<void> _showAddStudentDialog(BuildContext context) async {
    final nameController = TextEditingController();
    final classController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final provider = context.read<StudentProvider>();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('添加学生'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameController,
                decoration: const InputDecoration(labelText: '姓名'),
                validator: (v) => (v == null || v.trim().isEmpty) ? '请输入姓名' : null,
              ),
              TextFormField(
                controller: classController,
                decoration: const InputDecoration(labelText: '班级（可选）'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              await provider.addStudent(nameController.text.trim(), className: classController.text.trim().isEmpty ? null : classController.text.trim());
              if (context.mounted) Navigator.pop(ctx);
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }
}


