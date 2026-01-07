import 'dart:io';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/theme/app_colors.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Map<String, dynamic>? _profile;
  Map<String, dynamic>? _membership;
  Map<String, dynamic>? _classroom;
  bool _isLoading = true;
  bool _isUploading = false;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    setState(() => _isLoading = true);
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) return;

      final profile = await Supabase.instance.client
          .from('profiles')
          .select()
          .eq('id', userId)
          .single();

      // Get membership and classroom separately to avoid join issues
      final membership = await Supabase.instance.client
          .from('classroom_members')
          .select()
          .eq('user_id', userId)
          .limit(1)
          .maybeSingle();

      Map<String, dynamic>? classroom;
      if (membership != null) {
        classroom = await Supabase.instance.client
            .from('classrooms')
            .select()
            .eq('id', membership['classroom_id'])
            .single();
      }

      setState(() {
        _profile = profile;
        _membership = membership;
        _classroom = classroom;
      });
    } catch (e) {
      debugPrint('Error loading profile: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickAndUploadAvatar() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.gallery, maxWidth: 512, maxHeight: 512);
    
    if (image == null) return;

    setState(() => _isUploading = true);

    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) return;

      final bytes = await File(image.path).readAsBytes();
      final filePath = '$userId/avatar.jpg';

      await Supabase.instance.client.storage
          .from('avatars')
          .uploadBinary(filePath, bytes, fileOptions: const FileOptions(upsert: true));

      final publicUrl = Supabase.instance.client.storage
          .from('avatars')
          .getPublicUrl(filePath);

      await Supabase.instance.client
          .from('profiles')
          .update({'avatar_url': publicUrl})
          .eq('id', userId);

      _loadProfile();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile picture updated!')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: ${e.toString()}')),
      );
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _editProfile() async {
    if (_profile == null) return;
    
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => _EditProfileDialog(profile: _profile!),
    );

    if (result == null) return;

    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) return;

      await Supabase.instance.client
          .from('profiles')
          .update(result)
          .eq('id', userId);

      _loadProfile();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated!')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: ${e.toString()}')),
      );
    }
  }

  Future<void> _leaveClassroom() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave Classroom'),
        content: const Text(
          'Are you sure you want to leave this classroom?\n\n'
          'Your attendance and data in this classroom will be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Leave'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null || _membership == null) return;

      await Supabase.instance.client
          .from('attendance')
          .delete()
          .eq('user_id', userId)
          .eq('classroom_id', _membership!['classroom_id']);

      await Supabase.instance.client
          .from('classroom_members')
          .delete()
          .eq('user_id', userId)
          .eq('classroom_id', _membership!['classroom_id']);

      if (!mounted) return;
      context.go('/classroom-choice');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: ${e.toString()}')),
      );
    }
  }

  Future<void> _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    await Supabase.instance.client.auth.signOut();
    if (!mounted) return;
    context.go('/login');
  }

  String _getRoleDisplay(String? role) {
    switch (role) {
      case 'owner': return 'Admin';
      case 'moderator': return 'CR';
      case 'student': return 'Student';
      default: return 'Member';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = Supabase.instance.client.auth.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_rounded),
            onPressed: _profile != null ? _editProfile : null,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _buildProfileHeader(isDark, user),
                  const SizedBox(height: 24),
                  _buildInfoCard(isDark, 'Academic Info', [
                    _InfoRow(label: 'University', value: _profile?['university'] ?? 'Not set'),
                    _InfoRow(label: 'Department', value: _profile?['department'] ?? 'Not set'),
                    _InfoRow(label: 'Semester', value: _profile?['semester'] ?? 'Not set'),
                  ]),
                  const SizedBox(height: 16),
                  if (_classroom != null)
                    _buildInfoCard(isDark, 'Classroom', [
                      _InfoRow(label: 'Name', value: _classroom?['name'] ?? 'Unknown'),
                      _InfoRow(label: 'Role', value: _getRoleDisplay(_membership?['role'])),
                    ]),
                  const SizedBox(height: 24),
                  if (_membership != null && _membership!['role'] != 'owner')
                    _buildActionButton(
                      isDark,
                      icon: Icons.exit_to_app_rounded,
                      label: 'Leave Classroom',
                      subtitle: 'Leave current classroom',
                      onTap: _leaveClassroom,
                      isDestructive: true,
                    ),
                  if (_membership != null && _membership!['role'] != 'owner')
                    const SizedBox(height: 12),
                  _buildActionButton(
                    isDark,
                    icon: Icons.logout_rounded,
                    label: 'Logout',
                    subtitle: 'Sign out of your account',
                    onTap: _logout,
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildProfileHeader(bool isDark, User? user) {
    final avatarUrl = _profile?['avatar_url'];
    final fullName = _profile?['full_name'] ?? 'User';
    final email = user?.email ?? '';

    return Column(
      children: [
        GestureDetector(
          onTap: _isUploading ? null : _pickAndUploadAvatar,
          child: Stack(
            children: [
              CircleAvatar(
                radius: 48,
                backgroundColor: isDark
                    ? AppColors.backgroundTertiaryDark
                    : AppColors.backgroundTertiaryLight,
                backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl) : null,
                child: _isUploading
                    ? const CircularProgressIndicator()
                    : avatarUrl == null
                        ? Text(
                            fullName.isNotEmpty ? fullName[0].toUpperCase() : 'U',
                            style: TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? AppColors.accentPrimaryDark
                                  : AppColors.accentPrimary,
                            ),
                          )
                        : null,
              ),
              Positioned(
                bottom: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.accentPrimaryDark : AppColors.accentPrimary,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.camera_alt, size: 16, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          fullName,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          email,
          style: TextStyle(
            fontSize: 14,
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
          ),
        ),
      ],
    );
  }

  Widget _buildInfoCard(bool isDark, String title, List<_InfoRow> rows) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.backgroundSecondaryDark
            : AppColors.backgroundSecondaryLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? AppColors.borderSubtleDark : AppColors.borderSubtleLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
          ),
          const SizedBox(height: 12),
          ...rows.map((row) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  row.label,
                  style: TextStyle(
                    fontSize: 15,
                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                  ),
                ),
                Flexible(
                  child: Text(
                    row.value,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                    ),
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          )),
        ],
      ),
    );
  }

  Widget _buildActionButton(
    bool isDark, {
    required IconData icon,
    required String label,
    required String subtitle,
    required VoidCallback onTap,
    bool isDestructive = false,
  }) {
    final color = isDestructive
        ? AppColors.danger
        : (isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark
              ? AppColors.backgroundSecondaryDark
              : AppColors.backgroundSecondaryLight,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDestructive
                ? AppColors.danger.withValues(alpha: 0.3)
                : (isDark ? AppColors.borderSubtleDark : AppColors.borderSubtleLight),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: color)),
                  Text(subtitle, style: TextStyle(fontSize: 12, color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: isDark ? AppColors.textTertiaryDark : AppColors.textTertiaryLight),
          ],
        ),
      ),
    );
  }
}

class _InfoRow {
  final String label;
  final String value;
  const _InfoRow({required this.label, required this.value});
}

class _EditProfileDialog extends StatefulWidget {
  final Map<String, dynamic> profile;
  const _EditProfileDialog({required this.profile});

  @override
  State<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<_EditProfileDialog> {
  late TextEditingController _nameController;
  late TextEditingController _universityController;
  late TextEditingController _departmentController;
  late TextEditingController _semesterController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.profile['full_name'] ?? '');
    _universityController = TextEditingController(text: widget.profile['university'] ?? '');
    _departmentController = TextEditingController(text: widget.profile['department'] ?? '');
    _semesterController = TextEditingController(text: widget.profile['semester'] ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _universityController.dispose();
    _departmentController.dispose();
    _semesterController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Profile'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Full Name', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _universityController,
              decoration: const InputDecoration(labelText: 'University', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _departmentController,
              decoration: const InputDecoration(labelText: 'Department', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _semesterController,
              decoration: const InputDecoration(labelText: 'Semester (e.g., 4th Semester)', border: OutlineInputBorder()),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(
          onPressed: () {
            Navigator.pop(context, {
              'full_name': _nameController.text.trim(),
              'university': _universityController.text.trim(),
              'department': _departmentController.text.trim(),
              'semester': _semesterController.text.trim(),
            });
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
