import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/theme/app_colors.dart';

class AssignmentsScreen extends StatefulWidget {
  const AssignmentsScreen({super.key});

  @override
  State<AssignmentsScreen> createState() => _AssignmentsScreenState();
}

class _AssignmentsScreenState extends State<AssignmentsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<Map<String, dynamic>> _pending = [];
  List<Map<String, dynamic>> _completed = [];
  String? _classroomId;
  List<String> _subjects = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) return;

      final membership = await Supabase.instance.client
          .from('classroom_members')
          .select('classroom_id')
          .eq('user_id', userId)
          .limit(1)
          .maybeSingle();

      if (membership == null) return;

      _classroomId = membership['classroom_id'];

      // Get subjects from timetable
      final slots = await Supabase.instance.client
          .from('timetable_slots')
          .select('subject')
          .eq('classroom_id', _classroomId!);

      final uniqueSubjects = <String>{};
      for (final slot in slots) {
        uniqueSubjects.add(slot['subject'] as String);
      }

      // Get assignments
      final assignments = await Supabase.instance.client
          .from('assignments')
          .select()
          .eq('user_id', userId)
          .eq('classroom_id', _classroomId!)
          .order('due_date');

      final pending = <Map<String, dynamic>>[];
      final completed = <Map<String, dynamic>>[];

      for (final a in assignments) {
        if (a['is_completed'] == true) {
          completed.add(a);
        } else {
          pending.add(a);
        }
      }

      setState(() {
        _subjects = uniqueSubjects.toList();
        _pending = pending;
        _completed = completed;
      });
    } catch (e) {
      debugPrint('Error loading assignments: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _addAssignment() async {
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _AddAssignmentSheet(subjects: _subjects),
    );

    if (result != null && _classroomId != null) {
      try {
        final userId = Supabase.instance.client.auth.currentUser?.id;
        await Supabase.instance.client.from('assignments').insert({
          'user_id': userId,
          'classroom_id': _classroomId,
          'title': result['title'],
          'subject': result['subject'],
          'due_date': result['due_date'],
          'notes': result['notes'],
        });
        _loadData();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: ${e.toString()}')),
        );
      }
    }
  }

  Future<void> _toggleComplete(String id, bool isCompleted) async {
    try {
      await Supabase.instance.client
          .from('assignments')
          .update({'is_completed': !isCompleted})
          .eq('id', id);
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: ${e.toString()}')),
      );
    }
  }

  Future<void> _deleteAssignment(String id) async {
    try {
      await Supabase.instance.client
          .from('assignments')
          .delete()
          .eq('id', id);
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: ${e.toString()}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Assignments'),
        bottom: TabBar(
          controller: _tabController,
          labelColor: isDark
              ? AppColors.accentPrimaryDark
              : AppColors.accentPrimary,
          unselectedLabelColor: isDark
              ? AppColors.textSecondaryDark
              : AppColors.textSecondaryLight,
          indicatorColor: isDark
              ? AppColors.accentPrimaryDark
              : AppColors.accentPrimary,
          tabs: [
            Tab(text: 'Pending (${_pending.length})'),
            Tab(text: 'Completed (${_completed.length})'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _AssignmentList(
                  assignments: _pending,
                  isDark: isDark,
                  emptyMessage: 'No pending assignments',
                  emptyIcon: Icons.check_circle_outline,
                  onToggle: _toggleComplete,
                  onDelete: _deleteAssignment,
                ),
                _AssignmentList(
                  assignments: _completed,
                  isDark: isDark,
                  emptyMessage: 'No completed assignments',
                  emptyIcon: Icons.assignment_outlined,
                  onToggle: _toggleComplete,
                  onDelete: _deleteAssignment,
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _addAssignment,
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _AssignmentList extends StatelessWidget {
  final List<Map<String, dynamic>> assignments;
  final bool isDark;
  final String emptyMessage;
  final IconData emptyIcon;
  final Function(String, bool) onToggle;
  final Function(String) onDelete;

  const _AssignmentList({
    required this.assignments,
    required this.isDark,
    required this.emptyMessage,
    required this.emptyIcon,
    required this.onToggle,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    if (assignments.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              emptyIcon,
              size: 64,
              color: isDark
                  ? AppColors.textTertiaryDark
                  : AppColors.textTertiaryLight,
            ),
            const SizedBox(height: 16),
            Text(
              emptyMessage,
              style: TextStyle(
                fontSize: 16,
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: assignments.length,
      itemBuilder: (context, index) {
        final assignment = assignments[index];
        return _AssignmentCard(
          assignment: assignment,
          isDark: isDark,
          onToggle: () => onToggle(
            assignment['id'],
            assignment['is_completed'] ?? false,
          ),
          onDelete: () => onDelete(assignment['id']),
        );
      },
    );
  }
}

class _AssignmentCard extends StatelessWidget {
  final Map<String, dynamic> assignment;
  final bool isDark;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  const _AssignmentCard({
    required this.assignment,
    required this.isDark,
    required this.onToggle,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isCompleted = assignment['is_completed'] ?? false;
    final dueDate = DateTime.parse(assignment['due_date']);
    final isOverdue = !isCompleted && dueDate.isBefore(DateTime.now());
    final formattedDate = DateFormat('MMM d, yyyy').format(dueDate);

    return Dismissible(
      key: Key(assignment['id']),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        color: AppColors.danger,
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      confirmDismiss: (direction) async {
        return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete Assignment'),
            content: const Text('Are you sure?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        );
      },
      onDismissed: (_) => onDelete(),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: isDark
              ? AppColors.backgroundSecondaryDark
              : AppColors.backgroundSecondaryLight,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isOverdue
                ? (isDark ? AppColors.dangerDark : AppColors.danger)
                    .withOpacity(0.5)
                : (isDark
                    ? AppColors.borderSubtleDark
                    : AppColors.borderSubtleLight),
          ),
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          leading: IconButton(
            icon: Icon(
              isCompleted
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: isCompleted
                  ? (isDark ? AppColors.successDark : AppColors.success)
                  : (isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight),
            ),
            onPressed: onToggle,
          ),
          title: Text(
            assignment['title'] ?? 'Untitled',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              decoration: isCompleted ? TextDecoration.lineThrough : null,
              color: isCompleted
                  ? (isDark
                      ? AppColors.textTertiaryDark
                      : AppColors.textTertiaryLight)
                  : (isDark
                      ? AppColors.textPrimaryDark
                      : AppColors.textPrimaryLight),
            ),
          ),
          subtitle: Row(
            children: [
              if (assignment['subject'] != null) ...[
                Text(
                  assignment['subject'],
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '•',
                  style: TextStyle(
                    color: isDark
                        ? AppColors.textTertiaryDark
                        : AppColors.textTertiaryLight,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Text(
                formattedDate,
                style: TextStyle(
                  fontSize: 12,
                  color: isOverdue
                      ? (isDark ? AppColors.dangerDark : AppColors.danger)
                      : (isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddAssignmentSheet extends StatefulWidget {
  final List<String> subjects;

  const _AddAssignmentSheet({required this.subjects});

  @override
  State<_AddAssignmentSheet> createState() => _AddAssignmentSheetState();
}

class _AddAssignmentSheetState extends State<_AddAssignmentSheet> {
  final _titleController = TextEditingController();
  final _notesController = TextEditingController();
  String? _selectedSubject;
  DateTime _dueDate = DateTime.now().add(const Duration(days: 1));

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 24,
        right: 24,
        top: 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Add Assignment',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _titleController,
            decoration: const InputDecoration(
              labelText: 'Title',
              hintText: 'e.g., Submit Lab Report',
            ),
          ),
          const SizedBox(height: 16),
          if (widget.subjects.isNotEmpty)
            DropdownButtonFormField<String>(
              value: _selectedSubject,
              decoration: const InputDecoration(
                labelText: 'Subject (Optional)',
              ),
              items: widget.subjects.map((s) {
                return DropdownMenuItem(value: s, child: Text(s));
              }).toList(),
              onChanged: (value) => setState(() => _selectedSubject = value),
            ),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Due Date'),
            subtitle: Text(DateFormat('EEEE, MMM d, yyyy').format(_dueDate)),
            trailing: const Icon(Icons.calendar_today),
            onTap: () async {
              final date = await showDatePicker(
                context: context,
                initialDate: _dueDate,
                firstDate: DateTime.now(),
                lastDate: DateTime.now().add(const Duration(days: 365)),
              );
              if (date != null) setState(() => _dueDate = date);
            },
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _notesController,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Notes (Optional)',
              hintText: 'Any additional details...',
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () {
              if (_titleController.text.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please enter a title')),
                );
                return;
              }
              Navigator.pop(context, {
                'title': _titleController.text.trim(),
                'subject': _selectedSubject,
                'due_date': DateFormat('yyyy-MM-dd').format(_dueDate),
                'notes': _notesController.text.trim().isEmpty
                    ? null
                    : _notesController.text.trim(),
              });
            },
            child: const Text('Add Assignment'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
