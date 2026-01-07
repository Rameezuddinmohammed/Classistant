import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/theme/app_colors.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  List<Map<String, dynamic>> _subjects = [];
  Map<String, Map<String, dynamic>> _attendanceStats = {};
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

      final membership = await Supabase.instance.client
          .from('classroom_members')
          .select('classroom_id')
          .eq('user_id', userId)
          .limit(1)
          .maybeSingle();

      if (membership == null) return;

      _classroomId = membership['classroom_id'];

      // Get unique subjects from timetable
      final slots = await Supabase.instance.client
          .from('timetable_slots')
          .select('subject')
          .eq('classroom_id', _classroomId!);

      final uniqueSubjects = <String>{};
      for (final slot in slots) {
        uniqueSubjects.add(slot['subject'] as String);
      }

      // Get attendance stats
      final stats = await Supabase.instance.client.rpc(
        'get_attendance_stats',
        params: {
          'p_user_id': userId,
          'p_classroom_id': _classroomId,
        },
      );

      final statsMap = <String, Map<String, dynamic>>{};
      for (final stat in stats) {
        statsMap[stat['subject']] = stat;
      }

      setState(() {
        _subjects = uniqueSubjects
            .map((s) => {'subject': s})
            .toList();
        _attendanceStats = statsMap;
      });
    } catch (e) {
      debugPrint('Error loading attendance: $e');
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

      _loadData();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Marked $status for $subject'),
          duration: const Duration(seconds: 1),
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Attendance'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _subjects.isEmpty
              ? _buildEmptyState(isDark)
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _subjects.length,
                    itemBuilder: (context, index) {
                      final subject = _subjects[index]['subject'] as String;
                      final stats = _attendanceStats[subject];
                      return _SubjectCard(
                        subject: subject,
                        stats: stats,
                        isDark: isDark,
                        onMarkPresent: () => _markAttendance(subject, 'present'),
                        onMarkAbsent: () => _markAttendance(subject, 'absent'),
                      );
                    },
                  ),
                ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.fact_check_outlined,
            size: 64,
            color: isDark
                ? AppColors.textTertiaryDark
                : AppColors.textTertiaryLight,
          ),
          const SizedBox(height: 16),
          Text(
            'No subjects yet',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: isDark
                  ? AppColors.textPrimaryDark
                  : AppColors.textPrimaryLight,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Add subjects to your timetable first',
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

class _SubjectCard extends StatelessWidget {
  final String subject;
  final Map<String, dynamic>? stats;
  final bool isDark;
  final VoidCallback onMarkPresent;
  final VoidCallback onMarkAbsent;

  const _SubjectCard({
    required this.subject,
    required this.stats,
    required this.isDark,
    required this.onMarkPresent,
    required this.onMarkAbsent,
  });

  @override
  Widget build(BuildContext context) {
    final total = stats?['total_classes'] ?? 0;
    final attended = stats?['attended'] ?? 0;
    final percentage = stats?['percentage'] ?? 0.0;
    final percentageValue = (percentage is int) ? percentage.toDouble() : percentage;

    final statusColor = AppColors.getAttendanceColor(percentageValue, isDark: isDark);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  subject,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.textPrimaryLight,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${percentageValue.toStringAsFixed(0)}%',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: percentageValue / 100,
              backgroundColor: isDark
                  ? AppColors.backgroundTertiaryDark
                  : AppColors.backgroundTertiaryLight,
              valueColor: AlwaysStoppedAnimation<Color>(statusColor),
              minHeight: 8,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                '$attended / $total classes',
                style: TextStyle(
                  fontSize: 13,
                  color: isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight,
                ),
              ),
              const Spacer(),
              // Mark buttons
              _ActionButton(
                icon: Icons.close_rounded,
                label: 'Absent',
                color: isDark ? AppColors.dangerDark : AppColors.danger,
                onTap: onMarkAbsent,
              ),
              const SizedBox(width: 8),
              _ActionButton(
                icon: Icons.check_rounded,
                label: 'Present',
                color: isDark ? AppColors.successDark : AppColors.success,
                onTap: onMarkPresent,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withOpacity(0.1),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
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
