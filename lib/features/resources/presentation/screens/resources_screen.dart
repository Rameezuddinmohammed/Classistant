import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:open_filex/open_filex.dart';
import '../../../../core/theme/app_colors.dart';

class ResourcesScreen extends StatefulWidget {
  const ResourcesScreen({super.key});

  @override
  State<ResourcesScreen> createState() => _ResourcesScreenState();
}

class _ResourcesScreenState extends State<ResourcesScreen> {
  List<Map<String, dynamic>> _resources = [];
  String? _classroomId;
  String? _userRole;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadResources();
  }

  Future<void> _loadResources() async {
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

      final resources = await Supabase.instance.client
          .from('resources')
          .select()
          .eq('classroom_id', _classroomId!)
          .order('is_pinned', ascending: false)
          .order('created_at', ascending: false);

      // Get uploader names separately
      final uploaderIds = resources.map((r) => r['uploaded_by']).toSet().toList();
      Map<String, String> uploaderNames = {};
      
      if (uploaderIds.isNotEmpty) {
        final profiles = await Supabase.instance.client
            .from('profiles')
            .select('id, full_name')
            .inFilter('id', uploaderIds);
        
        for (final profile in profiles) {
          uploaderNames[profile['id']] = profile['full_name'] ?? 'Unknown';
        }
      }

      // Add uploader names to resources
      final resourcesWithNames = resources.map((r) {
        return {
          ...r,
          'uploader_name': uploaderNames[r['uploaded_by']] ?? 'Unknown',
        };
      }).toList();

      setState(() => _resources = List<Map<String, dynamic>>.from(resourcesWithNames));
    } catch (e) {
      debugPrint('Error loading resources: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _uploadResource() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'doc', 'docx', 'ppt', 'pptx', 'jpg', 'jpeg', 'png', 'zip', 'txt'],
    );

    if (result == null || result.files.isEmpty) return;

    final file = result.files.first;
    if (file.path == null) return;

    final nameResult = await showDialog<String>(
      context: context,
      builder: (context) => _NameResourceDialog(fileName: file.name),
    );

    if (nameResult == null || nameResult.isEmpty) return;

    setState(() => _isLoading = true);

    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null || _classroomId == null) return;

      final fileBytes = await file.xFile.readAsBytes();
      final filePath = '$_classroomId/$userId/${DateTime.now().millisecondsSinceEpoch}_${file.name}';

      await Supabase.instance.client.storage
          .from('resources')
          .uploadBinary(filePath, fileBytes);

      await Supabase.instance.client.from('resources').insert({
        'classroom_id': _classroomId,
        'uploaded_by': userId,
        'name': nameResult,
        'file_path': filePath,
        'file_type': file.extension,
        'file_size': file.size,
      });

      _loadResources();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Resource uploaded successfully!')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: ${e.toString()}')),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _openResource(Map<String, dynamic> resource) async {
    try {
      setState(() => _isLoading = true);
      
      // Download file to local storage
      final bytes = await Supabase.instance.client.storage
          .from('resources')
          .download(resource['file_path']);
      
      // Get temp directory and save file
      final tempDir = await getTemporaryDirectory();
      final fileName = resource['name'] ?? 'file';
      final extension = resource['file_type'] ?? '';
      final filePath = '${tempDir.path}/$fileName${extension.isNotEmpty ? ".$extension" : ""}';
      
      final file = File(filePath);
      await file.writeAsBytes(bytes);
      
      setState(() => _isLoading = false);
      
      // Open with system default app
      final result = await OpenFilex.open(filePath);
      
      if (result.type != ResultType.done) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open file: ${result.message}')),
        );
      }
    } catch (e) {
      setState(() => _isLoading = false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: ${e.toString()}')),
      );
    }
  }

  Future<void> _togglePin(String id, bool isPinned) async {
    try {
      await Supabase.instance.client
          .from('resources')
          .update({'is_pinned': !isPinned})
          .eq('id', id);
      _loadResources();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: ${e.toString()}')),
      );
    }
  }

  Future<void> _deleteResource(String id, String filePath) async {
    try {
      await Supabase.instance.client.storage
          .from('resources')
          .remove([filePath]);
      await Supabase.instance.client
          .from('resources')
          .delete()
          .eq('id', id);
      _loadResources();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: ${e.toString()}')),
      );
    }
  }

  bool get _canModerate =>
      _userRole == 'owner' || _userRole == 'moderator';

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Resources'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _resources.isEmpty
              ? _buildEmptyState(isDark)
              : RefreshIndicator(
                  onRefresh: _loadResources,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _resources.length,
                    itemBuilder: (context, index) {
                      final resource = _resources[index];
                      return _ResourceCard(
                        resource: resource,
                        isDark: isDark,
                        canModerate: _canModerate,
                        onTap: () => _openResource(resource),
                        onPin: () => _togglePin(
                          resource['id'],
                          resource['is_pinned'] ?? false,
                        ),
                        onDelete: () => _deleteResource(
                          resource['id'],
                          resource['file_path'],
                        ),
                      );
                    },
                  ),
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: _uploadResource,
        child: const Icon(Icons.upload_file),
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.folder_open_rounded,
            size: 64,
            color: isDark
                ? AppColors.textTertiaryDark
                : AppColors.textTertiaryLight,
          ),
          const SizedBox(height: 16),
          Text(
            'No resources yet',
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
            'Upload notes, assignments, and more',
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

class _ResourceCard extends StatelessWidget {
  final Map<String, dynamic> resource;
  final bool isDark;
  final bool canModerate;
  final VoidCallback onTap;
  final VoidCallback onPin;
  final VoidCallback onDelete;

  const _ResourceCard({
    required this.resource,
    required this.isDark,
    required this.canModerate,
    required this.onTap,
    required this.onPin,
    required this.onDelete,
  });

  IconData _getFileIcon(String? type) {
    switch (type?.toLowerCase()) {
      case 'pdf':
        return Icons.picture_as_pdf_rounded;
      case 'doc':
      case 'docx':
        return Icons.description_rounded;
      case 'ppt':
      case 'pptx':
        return Icons.slideshow_rounded;
      case 'jpg':
      case 'jpeg':
      case 'png':
        return Icons.image_rounded;
      case 'zip':
        return Icons.folder_zip_rounded;
      default:
        return Icons.insert_drive_file_rounded;
    }
  }

  String _formatFileSize(int? bytes) {
    if (bytes == null) return '';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final isPinned = resource['is_pinned'] ?? false;
    final uploaderName = resource['uploader_name'] ?? 'Unknown';
    final createdAt = DateTime.parse(resource['created_at']);
    final formattedDate = DateFormat('MMM d, yyyy').format(createdAt);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.backgroundSecondaryDark
            : AppColors.backgroundSecondaryLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isPinned
              ? (isDark ? AppColors.accentPrimaryDark : AppColors.accentPrimary)
                  .withOpacity(0.5)
              : (isDark
                  ? AppColors.borderSubtleDark
                  : AppColors.borderSubtleLight),
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.backgroundTertiaryDark
                      : AppColors.backgroundTertiaryLight,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  _getFileIcon(resource['file_type']),
                  color: isDark
                      ? AppColors.accentPrimaryDark
                      : AppColors.accentPrimary,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (isPinned) ...[
                          Icon(
                            Icons.push_pin_rounded,
                            size: 14,
                            color: isDark
                                ? AppColors.accentPrimaryDark
                                : AppColors.accentPrimary,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            resource['name'] ?? 'Untitled',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? AppColors.textPrimaryDark
                                  : AppColors.textPrimaryLight,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$uploaderName • $formattedDate • ${_formatFileSize(resource['file_size'])}',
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
              if (canModerate)
                PopupMenuButton<String>(
                  icon: Icon(
                    Icons.more_vert,
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                  onSelected: (value) {
                    if (value == 'pin') onPin();
                    if (value == 'delete') {
                      showDialog(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('Delete Resource'),
                          content: const Text('Are you sure?'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Cancel'),
                            ),
                            TextButton(
                              onPressed: () {
                                Navigator.pop(context);
                                onDelete();
                              },
                              child: const Text('Delete'),
                            ),
                          ],
                        ),
                      );
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'pin',
                      child: Row(
                        children: [
                          Icon(isPinned
                              ? Icons.push_pin_outlined
                              : Icons.push_pin_rounded),
                          const SizedBox(width: 8),
                          Text(isPinned ? 'Unpin' : 'Pin'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline, color: AppColors.danger),
                          SizedBox(width: 8),
                          Text('Delete', style: TextStyle(color: AppColors.danger)),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NameResourceDialog extends StatefulWidget {
  final String fileName;

  const _NameResourceDialog({required this.fileName});

  @override
  State<_NameResourceDialog> createState() => _NameResourceDialogState();
}

class _NameResourceDialogState extends State<_NameResourceDialog> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.fileName.split('.').first,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Name this resource'),
      content: TextField(
        controller: _controller,
        decoration: const InputDecoration(
          hintText: 'Enter a name',
        ),
        autofocus: true,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: const Text('Upload'),
        ),
      ],
    );
  }
}
