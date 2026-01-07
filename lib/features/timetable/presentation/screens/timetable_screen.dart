import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/theme/app_colors.dart';

class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key});

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final List<String> _days = [
    'monday',
    'tuesday',
    'wednesday',
    'thursday',
    'friday',
    'saturday',
  ];
  final List<String> _dayLabels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  Map<String, List<Map<String, dynamic>>> _timetable = {};
  String? _classroomId;
  String? _userRole;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    final today = DateTime.now().weekday - 1;
    _tabController = TabController(
      length: _days.length,
      vsync: this,
      initialIndex: today.clamp(0, 5),
    );
    _loadTimetable();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadTimetable() async {
    setState(() => _isLoading = true);

    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) return;

      final membership = await Supabase.instance.client
          .from('classroom_members')
          .select('classroom_id, role')
          .eq('user_id', userId)
          .limit(1)
          .maybeSingle();

      if (membership == null) return;

      _classroomId = membership['classroom_id'];
      _userRole = membership['role'];

      final slots = await Supabase.instance.client
          .from('timetable_slots')
          .select()
          .eq('classroom_id', _classroomId!)
          .order('start_time');

      final Map<String, List<Map<String, dynamic>>> grouped = {};
      for (final day in _days) {
        grouped[day] = [];
      }

      for (final slot in slots) {
        final day = slot['day'] as String;
        if (grouped.containsKey(day)) {
          grouped[day]!.add(slot);
        }
      }

      setState(() => _timetable = grouped);
    } catch (e) {
      debugPrint('Error loading timetable: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  bool get _canEdit => _userRole == 'owner';

  Future<void> _addSlot(String day) async {
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _SlotSheet(day: day),
    );

    if (result != null && _classroomId != null) {
      try {
        await Supabase.instance.client.from('timetable_slots').insert({
          'classroom_id': _classroomId,
          'day': day,
          'subject': result['subject'],
          'start_time': result['start_time'],
          'end_time': result['end_time'],
          'room': result['room'],
          'faculty': result['faculty'],
        });
        _loadTimetable();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: ${e.toString()}')),
        );
      }
    }
  }

  Future<void> _editSlot(Map<String, dynamic> slot) async {
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _SlotSheet(
        day: slot['day'],
        existingSlot: slot,
      ),
    );

    if (result != null) {
      try {
        await Supabase.instance.client
            .from('timetable_slots')
            .update({
              'subject': result['subject'],
              'start_time': result['start_time'],
              'end_time': result['end_time'],
              'room': result['room'],
              'faculty': result['faculty'],
            })
            .eq('id', slot['id']);
        _loadTimetable();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Class updated')),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: ${e.toString()}')),
        );
      }
    }
  }

  Future<void> _deleteSlot(String slotId) async {
    try {
      await Supabase.instance.client
          .from('timetable_slots')
          .delete()
          .eq('id', slotId);
      _loadTimetable();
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
        title: const Text('Timetable'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: false,
          labelColor:
              isDark ? AppColors.accentPrimaryDark : AppColors.accentPrimary,
          unselectedLabelColor: isDark
              ? AppColors.textSecondaryDark
              : AppColors.textSecondaryLight,
          indicatorColor:
              isDark ? AppColors.accentPrimaryDark : AppColors.accentPrimary,
          tabs: _dayLabels.map((label) => Tab(text: label)).toList(),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: _days.map((day) {
                final slots = _timetable[day] ?? [];
                return _DayView(
                  slots: slots,
                  isDark: isDark,
                  canEdit: _canEdit,
                  onAdd: () => _addSlot(day),
                  onEdit: _editSlot,
                  onDelete: _deleteSlot,
                );
              }).toList(),
            ),
      floatingActionButton: _canEdit
          ? FloatingActionButton(
              onPressed: () => _addSlot(_days[_tabController.index]),
              child: const Icon(Icons.add),
            )
          : null,
    );
  }
}

class _DayView extends StatelessWidget {
  final List<Map<String, dynamic>> slots;
  final bool isDark;
  final bool canEdit;
  final VoidCallback onAdd;
  final Function(Map<String, dynamic>) onEdit;
  final Function(String) onDelete;

  const _DayView({
    required this.slots,
    required this.isDark,
    required this.canEdit,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    if (slots.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.event_busy_rounded,
              size: 64,
              color: isDark
                  ? AppColors.textTertiaryDark
                  : AppColors.textTertiaryLight,
            ),
            const SizedBox(height: 16),
            Text(
              'No classes scheduled',
              style: TextStyle(
                fontSize: 16,
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
            if (canEdit) ...[
              const SizedBox(height: 16),
              TextButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add),
                label: const Text('Add Class'),
              ),
            ],
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: slots.length,
      itemBuilder: (context, index) {
        final slot = slots[index];
        final startTime = (slot['start_time'] as String).substring(0, 5);
        final endTime = (slot['end_time'] as String).substring(0, 5);

        return Dismissible(
          key: Key(slot['id']),
          direction:
              canEdit ? DismissDirection.endToStart : DismissDirection.none,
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
                title: const Text('Delete Class'),
                content:
                    const Text('Are you sure you want to delete this class?'),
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
          onDismissed: (_) => onDelete(slot['id']),
          child: GestureDetector(
            onTap: canEdit ? () => onEdit(slot) : null,
            child: Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.backgroundSecondaryDark
                    : AppColors.backgroundSecondaryLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark
                      ? AppColors.borderSubtleDark
                      : AppColors.borderSubtleLight,
                ),
              ),
              child: Row(
                children: [
                  Column(
                    children: [
                      Text(
                        startTime,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? AppColors.textPrimaryDark
                              : AppColors.textPrimaryLight,
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 20,
                        color: isDark
                            ? AppColors.borderSubtleDark
                            : AppColors.borderSubtleLight,
                      ),
                      Text(
                        endTime,
                        style: TextStyle(
                          fontSize: 14,
                          color: isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 16),
                  Container(
                    width: 4,
                    height: 56,
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.accentPrimaryDark
                          : AppColors.accentPrimary,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          slot['subject'] ?? 'Unknown',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? AppColors.textPrimaryDark
                                : AppColors.textPrimaryLight,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            if (slot['room'] != null) ...[
                              Icon(
                                Icons.location_on_outlined,
                                size: 14,
                                color: isDark
                                    ? AppColors.textSecondaryDark
                                    : AppColors.textSecondaryLight,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                slot['room'],
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark
                                      ? AppColors.textSecondaryDark
                                      : AppColors.textSecondaryLight,
                                ),
                              ),
                            ],
                            if (slot['faculty'] != null) ...[
                              const SizedBox(width: 12),
                              Icon(
                                Icons.person_outline,
                                size: 14,
                                color: isDark
                                    ? AppColors.textSecondaryDark
                                    : AppColors.textSecondaryLight,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                slot['faculty'],
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark
                                      ? AppColors.textSecondaryDark
                                      : AppColors.textSecondaryLight,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (canEdit)
                    Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: isDark
                          ? AppColors.textTertiaryDark
                          : AppColors.textTertiaryLight,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SlotSheet extends StatefulWidget {
  final String day;
  final Map<String, dynamic>? existingSlot;

  const _SlotSheet({required this.day, this.existingSlot});

  @override
  State<_SlotSheet> createState() => _SlotSheetState();
}

class _SlotSheetState extends State<_SlotSheet> {
  final _subjectController = TextEditingController();
  final _roomController = TextEditingController();
  final _facultyController = TextEditingController();
  TimeOfDay _startTime = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 10, minute: 0);

  bool get isEditing => widget.existingSlot != null;

  @override
  void initState() {
    super.initState();
    if (widget.existingSlot != null) {
      final slot = widget.existingSlot!;
      _subjectController.text = slot['subject'] ?? '';
      _roomController.text = slot['room'] ?? '';
      _facultyController.text = slot['faculty'] ?? '';

      final startParts = (slot['start_time'] as String).split(':');
      _startTime = TimeOfDay(
        hour: int.parse(startParts[0]),
        minute: int.parse(startParts[1]),
      );

      final endParts = (slot['end_time'] as String).split(':');
      _endTime = TimeOfDay(
        hour: int.parse(endParts[0]),
        minute: int.parse(endParts[1]),
      );
    }
  }

  @override
  void dispose() {
    _subjectController.dispose();
    _roomController.dispose();
    _facultyController.dispose();
    super.dispose();
  }

  String _formatTime(TimeOfDay time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:00';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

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
            isEditing ? 'Edit Class' : 'Add Class',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _subjectController,
            decoration: const InputDecoration(
              labelText: 'Subject Name',
              hintText: 'e.g., Data Structures',
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () async {
                    final time = await showTimePicker(
                      context: context,
                      initialTime: _startTime,
                    );
                    if (time != null) setState(() => _startTime = time);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: isDark
                            ? AppColors.borderSubtleDark
                            : AppColors.borderSubtleLight,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Start Time',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark
                                ? AppColors.textSecondaryDark
                                : AppColors.textSecondaryLight,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _startTime.format(context),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: isDark
                                ? AppColors.textPrimaryDark
                                : AppColors.textPrimaryLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: InkWell(
                  onTap: () async {
                    final time = await showTimePicker(
                      context: context,
                      initialTime: _endTime,
                    );
                    if (time != null) setState(() => _endTime = time);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: isDark
                            ? AppColors.borderSubtleDark
                            : AppColors.borderSubtleLight,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'End Time',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark
                                ? AppColors.textSecondaryDark
                                : AppColors.textSecondaryLight,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _endTime.format(context),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: isDark
                                ? AppColors.textPrimaryDark
                                : AppColors.textPrimaryLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _roomController,
            decoration: const InputDecoration(
              labelText: 'Room (Optional)',
              hintText: 'e.g., Room 301',
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _facultyController,
            decoration: const InputDecoration(
              labelText: 'Faculty (Optional)',
              hintText: 'e.g., Dr. Smith',
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () {
              if (_subjectController.text.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please enter subject name')),
                );
                return;
              }
              Navigator.pop(context, {
                'subject': _subjectController.text.trim(),
                'start_time': _formatTime(_startTime),
                'end_time': _formatTime(_endTime),
                'room': _roomController.text.trim().isEmpty
                    ? null
                    : _roomController.text.trim(),
                'faculty': _facultyController.text.trim().isEmpty
                    ? null
                    : _facultyController.text.trim(),
              });
            },
            child: Text(isEditing ? 'Save Changes' : 'Add Class'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
