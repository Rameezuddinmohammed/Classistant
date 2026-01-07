import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/theme/app_colors.dart';

class AnnouncementsScreen extends StatefulWidget {
  const AnnouncementsScreen({super.key});

  @override
  State<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends State<AnnouncementsScreen> {
  List<Map<String, dynamic>> _announcements = [];
  Map<String, List<Map<String, dynamic>>> _reactions = {};
  String? _classroomId;
  String? _userRole;
  String? _userId;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    try {
      _userId = Supabase.instance.client.auth.currentUser?.id;
      if (_userId == null) return;

      final membership = await Supabase.instance.client
          .from('classroom_members')
          .select('classroom_id, role')
          .eq('user_id', _userId!)
          .limit(1)
          .maybeSingle();

      if (membership == null) return;

      _classroomId = membership['classroom_id'];
      _userRole = membership['role'];

      final announcements = await Supabase.instance.client
          .from('announcements')
          .select()
          .eq('classroom_id', _classroomId!)
          .order('is_pinned', ascending: false)
          .order('created_at', ascending: false);

      // Get poster names
      final posterIds = announcements.map((a) => a['posted_by']).toSet().toList();
      Map<String, String> posterNames = {};
      if (posterIds.isNotEmpty) {
        final profiles = await Supabase.instance.client
            .from('profiles')
            .select('id, full_name')
            .inFilter('id', posterIds);
        for (final p in profiles) {
          posterNames[p['id']] = p['full_name'] ?? 'Unknown';
        }
      }

      // Get all reactions for these announcements
      final announcementIds = announcements.map((a) => a['id']).toList();
      Map<String, List<Map<String, dynamic>>> reactionsMap = {};
      if (announcementIds.isNotEmpty) {
        final reactions = await Supabase.instance.client
            .from('announcement_reactions')
            .select()
            .inFilter('announcement_id', announcementIds);
        
        for (final r in reactions) {
          final aId = r['announcement_id'] as String;
          reactionsMap[aId] ??= [];
          reactionsMap[aId]!.add(r);
        }
      }

      final announcementsWithNames = announcements.map((a) {
        return {...a, 'poster_name': posterNames[a['posted_by']] ?? 'Unknown'};
      }).toList();

      setState(() {
        _announcements = List<Map<String, dynamic>>.from(announcementsWithNames);
        _reactions = reactionsMap;
      });
    } catch (e) {
      debugPrint('Error loading announcements: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  bool get _canPost => _userRole == 'owner' || _userRole == 'moderator';

  Future<void> _createAnnouncement() async {
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _CreateAnnouncementSheet(classroomId: _classroomId!),
    );

    if (result != null) {
      _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Announcement posted')),
      );
    }
  }

  Future<void> _togglePin(String id, bool currentlyPinned) async {
    try {
      await Supabase.instance.client
          .from('announcements')
          .update({'is_pinned': !currentlyPinned})
          .eq('id', id);
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: ${e.toString()}')),
      );
    }
  }

  Future<void> _deleteAnnouncement(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Announcement'),
        content: const Text('Are you sure?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await Supabase.instance.client.from('announcements').delete().eq('id', id);
        _loadData();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  Future<void> _toggleReaction(String announcementId, String emoji) async {
    try {
      final existing = _reactions[announcementId]?.firstWhere(
        (r) => r['user_id'] == _userId && r['emoji'] == emoji,
        orElse: () => {},
      );

      if (existing != null && existing.isNotEmpty) {
        // Remove reaction
        await Supabase.instance.client
            .from('announcement_reactions')
            .delete()
            .eq('announcement_id', announcementId)
            .eq('user_id', _userId!)
            .eq('emoji', emoji);
      } else {
        // Add reaction (remove any existing reaction first)
        await Supabase.instance.client
            .from('announcement_reactions')
            .delete()
            .eq('announcement_id', announcementId)
            .eq('user_id', _userId!);
        
        await Supabase.instance.client.from('announcement_reactions').insert({
          'announcement_id': announcementId,
          'user_id': _userId,
          'emoji': emoji,
        });
      }
      _loadData();
    } catch (e) {
      debugPrint('Error toggling reaction: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: const Text('Announcements')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _announcements.isEmpty
              ? _buildEmptyState(isDark)
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _announcements.length,
                    itemBuilder: (context, index) {
                      final a = _announcements[index];
                      return _AnnouncementCard(
                        announcement: a,
                        reactions: _reactions[a['id']] ?? [],
                        userId: _userId!,
                        isDark: isDark,
                        canManage: _canPost,
                        onTogglePin: () => _togglePin(a['id'], a['is_pinned'] ?? false),
                        onDelete: () => _deleteAnnouncement(a['id']),
                        onReact: (emoji) => _toggleReaction(a['id'], emoji),
                      );
                    },
                  ),
                ),
      floatingActionButton: _canPost
          ? FloatingActionButton(onPressed: _createAnnouncement, child: const Icon(Icons.add))
          : null,
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.campaign_outlined, size: 64, color: isDark ? AppColors.textTertiaryDark : AppColors.textTertiaryLight),
          const SizedBox(height: 16),
          Text('No announcements yet', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)),
          const SizedBox(height: 8),
          Text(_canPost ? 'Post the first announcement' : 'Check back later', style: TextStyle(fontSize: 14, color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
        ],
      ),
    );
  }
}


class _AnnouncementCard extends StatelessWidget {
  final Map<String, dynamic> announcement;
  final List<Map<String, dynamic>> reactions;
  final String userId;
  final bool isDark;
  final bool canManage;
  final VoidCallback onTogglePin;
  final VoidCallback onDelete;
  final Function(String) onReact;

  const _AnnouncementCard({
    required this.announcement,
    required this.reactions,
    required this.userId,
    required this.isDark,
    required this.canManage,
    required this.onTogglePin,
    required this.onDelete,
    required this.onReact,
  });

  Map<String, int> get _reactionCounts {
    final counts = <String, int>{};
    for (final r in reactions) {
      final emoji = r['emoji'] as String;
      counts[emoji] = (counts[emoji] ?? 0) + 1;
    }
    return counts;
  }

  Set<String> get _myReactions {
    return reactions.where((r) => r['user_id'] == userId).map((r) => r['emoji'] as String).toSet();
  }

  @override
  Widget build(BuildContext context) {
    final isPinned = announcement['is_pinned'] ?? false;
    final authorName = announcement['poster_name'] ?? 'Unknown';
    final createdAt = DateTime.parse(announcement['created_at']);
    final timeAgo = _formatTimeAgo(createdAt);
    final attachmentPath = announcement['attachment_path'];
    final counts = _reactionCounts;
    final myReactions = _myReactions;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.backgroundSecondaryDark : AppColors.backgroundSecondaryLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isPinned
              ? (isDark ? AppColors.accentPrimaryDark : AppColors.accentPrimary).withAlpha(100)
              : (isDark ? AppColors.borderSubtleDark : AppColors.borderSubtleLight),
          width: isPinned ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  children: [
                    if (isPinned) ...[
                      Icon(Icons.push_pin, size: 16, color: isDark ? AppColors.accentPrimaryDark : AppColors.accentPrimary),
                      const SizedBox(width: 6),
                    ],
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: (isDark ? AppColors.accentPrimaryDark : AppColors.accentPrimary).withAlpha(50),
                      child: Text(authorName.isNotEmpty ? authorName[0].toUpperCase() : '?',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? AppColors.accentPrimaryDark : AppColors.accentPrimary)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(authorName, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)),
                          Text(timeAgo, style: TextStyle(fontSize: 11, color: isDark ? AppColors.textTertiaryDark : AppColors.textTertiaryLight)),
                        ],
                      ),
                    ),
                    if (canManage)
                      PopupMenuButton<String>(
                        icon: Icon(Icons.more_vert, size: 20, color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                        onSelected: (v) {
                          if (v == 'pin') onTogglePin();
                          if (v == 'delete') onDelete();
                        },
                        itemBuilder: (context) => [
                          PopupMenuItem(value: 'pin', child: Row(children: [Icon(isPinned ? Icons.push_pin_outlined : Icons.push_pin, size: 18), const SizedBox(width: 8), Text(isPinned ? 'Unpin' : 'Pin')])),
                          const PopupMenuItem(value: 'delete', child: Row(children: [Icon(Icons.delete_outline, size: 18), SizedBox(width: 8), Text('Delete')])),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                // Content
                Text(announcement['content'] ?? '', style: TextStyle(fontSize: 14, height: 1.5, color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)),
              ],
            ),
          ),
          // Image attachment
          if (attachmentPath != null && attachmentPath.isNotEmpty)
            GestureDetector(
              onTap: () => _showFullImage(context, attachmentPath),
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 300),
                child: Image.network(attachmentPath, fit: BoxFit.cover, loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  return Container(height: 150, alignment: Alignment.center, child: const CircularProgressIndicator());
                }),
              ),
            ),
          // Reactions
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ['👍', '✅', '❤️', '👀', '🎉'].map((emoji) {
                final count = counts[emoji] ?? 0;
                final isSelected = myReactions.contains(emoji);
                return GestureDetector(
                  onTap: () => onReact(emoji),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? (isDark ? AppColors.accentPrimaryDark : AppColors.accentPrimary).withAlpha(30)
                          : (isDark ? AppColors.backgroundTertiaryDark : AppColors.backgroundTertiaryLight),
                      borderRadius: BorderRadius.circular(16),
                      border: isSelected ? Border.all(color: isDark ? AppColors.accentPrimaryDark : AppColors.accentPrimary, width: 1.5) : null,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(emoji, style: const TextStyle(fontSize: 14)),
                        if (count > 0) ...[
                          const SizedBox(width: 4),
                          Text('$count', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
                        ],
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  void _showFullImage(BuildContext context, String url) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: InteractiveViewer(child: Image.network(url)),
        ),
      ),
    );
  }

  String _formatTimeAgo(DateTime dateTime) {
    final now = DateTime.now();
    final diff = now.difference(dateTime);
    if (diff.inDays > 7) return DateFormat('MMM d').format(dateTime);
    if (diff.inDays > 0) return '${diff.inDays}d ago';
    if (diff.inHours > 0) return '${diff.inHours}h ago';
    if (diff.inMinutes > 0) return '${diff.inMinutes}m ago';
    return 'Just now';
  }
}


class _CreateAnnouncementSheet extends StatefulWidget {
  final String classroomId;
  const _CreateAnnouncementSheet({required this.classroomId});

  @override
  State<_CreateAnnouncementSheet> createState() => _CreateAnnouncementSheetState();
}

class _CreateAnnouncementSheetState extends State<_CreateAnnouncementSheet> {
  final _contentController = TextEditingController();
  bool _isImportant = false;
  File? _selectedImage;
  bool _isPosting = false;

  @override
  void dispose() {
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1200);
    if (image != null) {
      setState(() => _selectedImage = File(image.path));
    }
  }

  Future<void> _post() async {
    if (_contentController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter a message')));
      return;
    }

    setState(() => _isPosting = true);

    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      String? attachmentUrl;

      // Upload image if selected
      if (_selectedImage != null) {
        final bytes = await _selectedImage!.readAsBytes();
        final filePath = '${widget.classroomId}/announcements/${DateTime.now().millisecondsSinceEpoch}.jpg';
        
        await Supabase.instance.client.storage
            .from('resources')
            .uploadBinary(filePath, bytes);
        
        attachmentUrl = Supabase.instance.client.storage
            .from('resources')
            .getPublicUrl(filePath);
      }

      await Supabase.instance.client.from('announcements').insert({
        'classroom_id': widget.classroomId,
        'posted_by': userId,
        'content': _contentController.text.trim(),
        'is_pinned': _isImportant,
        'attachment_path': attachmentUrl,
      });

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      setState(() => _isPosting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 24, right: 24, top: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('New Announcement', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(
            controller: _contentController,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'Message', alignLabelWithHint: true, hintText: 'Type your announcement...'),
          ),
          const SizedBox(height: 12),
          // Image preview or add button
          if (_selectedImage != null)
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(_selectedImage!, height: 150, width: double.infinity, fit: BoxFit.cover),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedImage = null),
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                      child: const Icon(Icons.close, color: Colors.white, size: 18),
                    ),
                  ),
                ),
              ],
            )
          else
            OutlinedButton.icon(
              onPressed: _pickImage,
              icon: const Icon(Icons.image),
              label: const Text('Add Image'),
            ),
          const SizedBox(height: 12),
          SwitchListTile(
            title: Text('Mark as Important', style: TextStyle(color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)),
            subtitle: Text('Pins to top', style: TextStyle(fontSize: 12, color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
            value: _isImportant,
            onChanged: (v) => setState(() => _isImportant = v),
            contentPadding: EdgeInsets.zero,
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _isPosting ? null : _post,
            child: _isPosting ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Post'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
