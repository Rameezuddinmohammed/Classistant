import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/theme/app_colors.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  List<Map<String, dynamic>> _todaysClasses = [];
  List<Map<String, dynamic>> _dueAssignments = [];
  Map<String, dynamic>? _currentClassroom;
  Map<String, String> _attendanceStatus = {}; // subject -> status
  String? _classroomId;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) return;

      // Get user's first classroom
      final membership = await Supabase.instance.client
          .from('classroom_members')
          .select('classroom_id, classrooms(*)')
          .eq('user_id', userId)
          .limit(1)
          .maybeSingle();

      if (membership == null) return;

      _classroomId = membership['classroom_id'];
      _currentClassroom = membership['classrooms'];

      // Get today's classes
      final todayDay = DateFormat('EEEE').format(DateTime.now()).toLowerCase();
      final classes = await Supabase.instance.client
          .from('timetable_slots')
          .select()
          .eq('classroom_id', _classroomId!)
          .eq('day', todayDay)
          .order('start_time');

      // Get today's attendance
      final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
      final attendance = await Supabase.instance.client
          .from('attendance')
          .select('subject, status')
          .eq('user_id', userId)
          .eq('classroom_id', _classroomId!)
          .eq('date', today);

      final attendanceMap = <String, String>{};
      for (final record in attendance) {
        attendanceMap[record['subject']] = record['status'];
      }

      // Get assignments due today
      final assignments = await Supabase.instance.client
          .from('assignments')
          .select()
          .eq('user_id', userId)
          .eq('classroom_id', _classroomId!)
          .eq('due_date', today)
          .eq('is_completed', false);

      setState(() {
        _todaysClasses = List<Map<String, dynamic>>.from(classes);
        _dueAssignments = List<Map<String, dynamic>>.from(assignments);
        _attendanceStatus = attendanceMap;
      });
    } catch (e) {
      debugPrint('Error loading data: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _markAttendance(String subject, String status) async {
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null || _classroomId == null) return;

      final today = DateFormat('yyyy-MM-dd').format(DateTime.now());

      await Supabase.instance.client.from('attendance').upsert({
        'user_id': userId,
        'classroom_id': _classroomId,
        'subject': subject,
        'date': today,
        'status': status,
      }, onConflict: 'user_id,classroom_id,subject,date');

      setState(() {
        _attendanceStatus[subject] = status;
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            status == 'present' ? '✓ Marked present' : '✗ Marked absent',
          ),
          duration: const Duration(seconds: 1),
          behavior: SnackBarBehavior.floating,
        ),
      );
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
    final today = DateFormat('EEEE, MMMM d').format(DateTime.now());

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _currentClassroom?['name'] ?? 'Classistant',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            Text(
              today,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.campaign_outlined),
            onPressed: () => context.push('/announcements'),
            tooltip: 'Announcements',
          ),
          IconButton(
            icon: const Icon(Icons.people_outline_rounded),
            onPressed: () => context.push('/members'),
            tooltip: 'Members',
          ),
          IconButton(
            icon: const Icon(Icons.person_outline_rounded),
            onPressed: () => context.push('/profile'),
            tooltip: 'Profile',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Today's Classes Section
                  _SectionHeader(
                    title: "Today's Classes",
                    count: _todaysClasses.length,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 12),
                  if (_todaysClasses.isEmpty)
                    _EmptyState(
                      icon: Icons.celebration_rounded,
                      message: 'No classes today!',
                      isDark: isDark,
                    )
                  else
                    ..._todaysClasses.map((cls) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _ClassCard(
                            classData: cls,
                            isDark: isDark,
                            attendanceStatus: _attendanceStatus[cls['subject']],
                            onMarkPresent: () =>
                                _markAttendance(cls['subject'], 'present'),
                            onMarkAbsent: () =>
                                _markAttendance(cls['subject'], 'absent'),
                          ),
                        )),
                  const SizedBox(height: 24),
                  // Due Today Section
                  if (_dueAssignments.isNotEmpty) ...[
                    _SectionHeader(
                      title: 'Due Today',
                      count: _dueAssignments.length,
                      isDark: isDark,
                      isWarning: true,
                    ),
                    const SizedBox(height: 12),
                    ..._dueAssignments.map((assignment) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _AssignmentCard(
                            assignment: assignment,
                            isDark: isDark,
                          ),
                        )),
                  ],
                ],
              ),
            ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final int count;
  final bool isDark;
  final bool isWarning;

  const _SectionHeader({
    required this.title,
    required this.count,
    required this.isDark,
    this.isWarning = false,
  });

  @override
  Widget build(BuildContext context) {
    final accentColor =
        isDark ? AppColors.accentPrimaryDark : AppColors.accentPrimary;
    final warningColor = isDark ? AppColors.warningDark : AppColors.warning;

    return Row(
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: isDark
                ? AppColors.textPrimaryDark
                : AppColors.textPrimaryLight,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: (isWarning ? warningColor : accentColor).withAlpha(25),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            count.toString(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isWarning ? warningColor : accentColor,
            ),
          ),
        ),
      ],
    );
  }
}

class _ClassCard extends StatelessWidget {
  final Map<String, dynamic> classData;
  final bool isDark;
  final String? attendanceStatus;
  final VoidCallback onMarkPresent;
  final VoidCallback onMarkAbsent;

  const _ClassCard({
    required this.classData,
    required this.isDark,
    this.attendanceStatus,
    required this.onMarkPresent,
    required this.onMarkAbsent,
  });

  @override
  Widget build(BuildContext context) {
    final startTime = classData['start_time'] as String;
    final endTime = classData['end_time'] as String;
    final formattedStart = startTime.substring(0, 5);
    final formattedEnd = endTime.substring(0, 5);

    final isMarked = attendanceStatus != null;
    final isPresent = attendanceStatus == 'present';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.backgroundSecondaryDark
            : AppColors.backgroundSecondaryLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isMarked
              ? (isPresent
                      ? (isDark ? AppColors.successDark : AppColors.success)
                      : (isDark ? AppColors.dangerDark : AppColors.danger))
                  .withAlpha(100)
              : (isDark
                  ? AppColors.borderSubtleDark
                  : AppColors.borderSubtleLight),
          width: isMarked ? 1.5 : 1,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 48,
                decoration: BoxDecoration(
                  color: isMarked
                      ? (isPresent
                          ? (isDark ? AppColors.successDark : AppColors.success)
                          : (isDark ? AppColors.dangerDark : AppColors.danger))
                      : (isDark
                          ? AppColors.accentPrimaryDark
                          : AppColors.accentPrimary),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      classData['subject'] ?? 'Unknown Subject',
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
                        Icon(
                          Icons.access_time_rounded,
                          size: 14,
                          color: isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '$formattedStart - $formattedEnd',
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark
                                ? AppColors.textSecondaryDark
                                : AppColors.textSecondaryLight,
                          ),
                        ),
                        if (classData['room'] != null) ...[
                          const SizedBox(width: 12),
                          Icon(
                            Icons.location_on_outlined,
                            size: 14,
                            color: isDark
                                ? AppColors.textSecondaryDark
                                : AppColors.textSecondaryLight,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            classData['room'],
                            style: TextStyle(
                              fontSize: 13,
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
            ],
          ),
          const SizedBox(height: 12),
          // Attendance marking row
          if (isMarked)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: (isPresent
                        ? (isDark ? AppColors.successDark : AppColors.success)
                        : (isDark ? AppColors.dangerDark : AppColors.danger))
                    .withAlpha(20),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    isPresent ? Icons.check_circle : Icons.cancel,
                    size: 16,
                    color: isPresent
                        ? (isDark ? AppColors.successDark : AppColors.success)
                        : (isDark ? AppColors.dangerDark : AppColors.danger),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isPresent ? 'Present' : 'Absent',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: isPresent
                          ? (isDark ? AppColors.successDark : AppColors.success)
                          : (isDark ? AppColors.dangerDark : AppColors.danger),
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: isPresent ? onMarkAbsent : onMarkPresent,
                    child: Text(
                      'Change',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? AppColors.accentPrimaryDark
                            : AppColors.accentPrimary,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: _AttendanceButton(
                    icon: Icons.close_rounded,
                    label: 'Absent',
                    color: isDark ? AppColors.dangerDark : AppColors.danger,
                    onTap: onMarkAbsent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _AttendanceButton(
                    icon: Icons.check_rounded,
                    label: 'Present',
                    color: isDark ? AppColors.successDark : AppColors.success,
                    onTap: onMarkPresent,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _AttendanceButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _AttendanceButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withAlpha(20),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AssignmentCard extends StatelessWidget {
  final Map<String, dynamic> assignment;
  final bool isDark;

  const _AssignmentCard({required this.assignment, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final warningColor = isDark ? AppColors.warningDark : AppColors.warning;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: warningColor.withAlpha(20),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: warningColor.withAlpha(60)),
      ),
      child: Row(
        children: [
          Icon(Icons.assignment_late_rounded, color: warningColor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  assignment['title'] ?? 'Untitled',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.textPrimaryLight,
                  ),
                ),
                if (assignment['subject'] != null)
                  Text(
                    assignment['subject'],
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  final bool isDark;

  const _EmptyState({
    required this.icon,
    required this.message,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(32),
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
      child: Column(
        children: [
          Icon(
            icon,
            size: 48,
            color: isDark
                ? AppColors.textTertiaryDark
                : AppColors.textTertiaryLight,
          ),
          const SizedBox(height: 12),
          Text(
            message,
            style: TextStyle(
              fontSize: 14,
              color: isDark
                  ? AppColors.textSecondaryDark
                  : AppColors.textSecondaryLight,
            ),
          ),
        ],
      ),
    );
  }
}
