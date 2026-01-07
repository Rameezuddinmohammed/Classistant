import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/theme/app_colors.dart';

class MembersScreen extends StatefulWidget {
  const MembersScreen({super.key});

  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> {
  List<Map<String, dynamic>> _members = [];
  Map<String, dynamic>? _classroom;
  String? _classroomId;
  String? _myRole;
  String? _myUserId;
  bool _isLoading = true;
  int _crCount = 0;

  @override
  void initState() {
    super.initState();
    _loadMembers();
  }

  Future<void> _loadMembers() async {
    setState(() => _isLoading = true);
    try {
      _myUserId = Supabase.instance.client.auth.currentUser?.id;
      if (_myUserId == null) return;

      final myMembership = await Supabase.instance.client
          .from('classroom_members')
          .select('classroom_id, role')
          .eq('user_id', _myUserId!)
          .limit(1)
          .maybeSingle();

      if (myMembership == null) return;

      _classroomId = myMembership['classroom_id'];
      _myRole = myMembership['role'];

      // Get classroom details for sharing
      final classroom = await Supabase.instance.client
          .from('classrooms')
          .select()
          .eq('id', _classroomId!)
          .single();
      
      _classroom = classroom;

      // Get all members
      final members = await Supabase.instance.client
          .from('classroom_members')
          .select()
          .eq('classroom_id', _classroomId!)
          .order('role');

      // Get profiles for all members
      final userIds = members.map((m) => m['user_id']).toList();
      final profiles = await Supabase.instance.client
          .from('profiles')
          .select()
          .inFilter('id', userIds);

      // Map profiles by id
      final profileMap = <String, Map<String, dynamic>>{};
      for (final p in profiles) {
        profileMap[p['id']] = p;
      }

      // Combine members with profiles
      final membersWithProfiles = members.map((m) {
        return {
          ...m,
          'profiles': profileMap[m['user_id']],
        };
      }).toList();

      // Count CRs
      _crCount = membersWithProfiles.where((m) => m['role'] == 'moderator').length;

      setState(() => _members = List<Map<String, dynamic>>.from(membersWithProfiles));
    } catch (e) {
      debugPrint('Error loading members: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // Only owner (Admin) can manage roles
  bool get _canManageRoles => _myRole == 'owner';
  
  // Admin and CR can share invite
  bool get _canShare => _myRole == 'owner' || _myRole == 'moderator';

  Future<void> _shareInvite() async {
    if (_classroom == null) return;
    
    final name = _classroom!['name'] ?? 'Classroom';
    final code = _classroom!['code'] ?? '';
    final hasPassword = _classroom!['password_hash'] != null;
    
    String message = '''
📚 Join my classroom on Classistant!

🏫 Classroom: $name
🔑 Code: $code
${hasPassword ? '🔒 Password: (Ask your CR for the password)' : '🔓 No password required'}

Download Classistant and use the code to join!
''';

    await Share.share(message, subject: 'Join $name on Classistant');
  }

  Future<void> _changeRole(String memberId, String userId, String currentRole, String newRole) async {
    if (!_canManageRoles) return;
    
    if (currentRole == 'owner') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cannot change Admin\'s role')),
      );
      return;
    }

    // Check CR limit
    if (newRole == 'moderator' && _crCount >= 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Maximum 2 CRs allowed per classroom')),
      );
      return;
    }

    try {
      await Supabase.instance.client
          .from('classroom_members')
          .update({'role': newRole})
          .eq('id', memberId);

      _loadMembers();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Role updated to ${_getRoleDisplay(newRole)}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: ${e.toString()}')),
      );
    }
  }

  Future<void> _removeMember(String memberId, String userId, String role) async {
    if (!_canManageRoles) return;
    
    if (role == 'owner') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cannot remove Admin')),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove Member'),
        content: const Text('Are you sure you want to remove this member?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await Supabase.instance.client
          .from('attendance')
          .delete()
          .eq('user_id', userId)
          .eq('classroom_id', _classroomId!);

      await Supabase.instance.client
          .from('classroom_members')
          .delete()
          .eq('id', memberId);

      _loadMembers();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Member removed')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: ${e.toString()}')),
      );
    }
  }

  void _showRoleOptions(Map<String, dynamic> member) {
    final profile = member['profiles'];
    final currentRole = member['role'] as String;
    final memberId = member['id'] as String;
    final userId = member['user_id'] as String;
    final isMe = userId == _myUserId;

    if (isMe || currentRole == 'owner') return;
    if (!_canManageRoles) return;

    final canPromoteToCR = _crCount < 2 || currentRole == 'moderator';

    showModalBottomSheet(
      context: context,
      builder: (context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Text(
                    profile?['full_name'] ?? 'Member',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                    ),
                  ),
                ),
                const Divider(),
                if (currentRole != 'moderator' && canPromoteToCR)
                  ListTile(
                    leading: const Icon(Icons.record_voice_over),
                    title: const Text('Make CR'),
                    subtitle: Text('Can post announcements, pin resources${_crCount == 1 ? " (1/2 CR slots used)" : ""}'),
                    onTap: () {
                      Navigator.pop(context);
                      _changeRole(memberId, userId, currentRole, 'moderator');
                    },
                  ),
                if (currentRole != 'moderator' && !canPromoteToCR)
                  ListTile(
                    leading: Icon(Icons.record_voice_over, color: isDark ? AppColors.textTertiaryDark : AppColors.textTertiaryLight),
                    title: Text('Make CR', style: TextStyle(color: isDark ? AppColors.textTertiaryDark : AppColors.textTertiaryLight)),
                    subtitle: const Text('Maximum 2 CRs reached'),
                    enabled: false,
                  ),
                if (currentRole != 'student')
                  ListTile(
                    leading: const Icon(Icons.person),
                    title: const Text('Demote to Student'),
                    onTap: () {
                      Navigator.pop(context);
                      _changeRole(memberId, userId, currentRole, 'student');
                    },
                  ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.person_remove, color: AppColors.danger),
                  title: const Text('Remove from Classroom', style: TextStyle(color: AppColors.danger)),
                  onTap: () {
                    Navigator.pop(context);
                    _removeMember(memberId, userId, currentRole);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _getRoleDisplay(String? role) {
    switch (role) {
      case 'owner': return 'Admin';
      case 'moderator': return 'CR';
      case 'student': return 'Student';
      default: return 'Member';
    }
  }

  Color _getRoleColor(String? role, bool isDark) {
    switch (role) {
      case 'owner': return isDark ? AppColors.warningDark : AppColors.warning;
      case 'moderator': return isDark ? AppColors.successDark : AppColors.success;
      default: return isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text('Members (${_members.length})'),
        actions: [
          if (_canShare)
            IconButton(
              icon: const Icon(Icons.share_rounded),
              onPressed: _shareInvite,
              tooltip: 'Share Invite',
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadMembers,
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: _members.length,
                itemBuilder: (context, index) {
                  final member = _members[index];
                  final profile = member['profiles'];
                  final role = member['role'] as String;
                  final isMe = member['user_id'] == _myUserId;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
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
                    child: ListTile(
                      onTap: _canManageRoles && !isMe && role != 'owner'
                          ? () => _showRoleOptions(member)
                          : null,
                      leading: CircleAvatar(
                        backgroundColor: isDark
                            ? AppColors.backgroundTertiaryDark
                            : AppColors.backgroundTertiaryLight,
                        backgroundImage: profile?['avatar_url'] != null
                            ? NetworkImage(profile['avatar_url'])
                            : null,
                        child: profile?['avatar_url'] == null
                            ? Text(
                                (profile?['full_name'] ?? 'U')[0].toUpperCase(),
                                style: TextStyle(
                                  color: isDark
                                      ? AppColors.accentPrimaryDark
                                      : AppColors.accentPrimary,
                                ),
                              )
                            : null,
                      ),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(
                              profile?['full_name'] ?? 'Unknown',
                              style: TextStyle(
                                fontWeight: FontWeight.w500,
                                color: isDark
                                    ? AppColors.textPrimaryDark
                                    : AppColors.textPrimaryLight,
                              ),
                            ),
                          ),
                          if (isMe)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: (isDark ? AppColors.accentPrimaryDark : AppColors.accentPrimary)
                                    .withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'You',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: isDark
                                      ? AppColors.accentPrimaryDark
                                      : AppColors.accentPrimary,
                                ),
                              ),
                            ),
                        ],
                      ),
                      subtitle: Text(
                        profile?['college'] ?? '',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight,
                        ),
                      ),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: _getRoleColor(role, isDark).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _getRoleDisplay(role),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: _getRoleColor(role, isDark),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
