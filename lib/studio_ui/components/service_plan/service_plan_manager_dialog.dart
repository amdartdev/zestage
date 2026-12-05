import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/bible_service.dart';
import '../../../data/services/service_plan_asset_verifier.dart';
import '../../../domain/models/service_plan.dart';
import '../../../domain/models/service_playlist.dart';
import 'missing_translations_dialog.dart';

/// Modal dialog providing comprehensive Service Plan lifecycle operations:
/// - Browse and filter saved SQLite service plans
/// - Load plan into active playlist with missing translation verification
/// - Duplicate plans as independent templates
/// - Delete plans with confirmation
/// - Export .zsp portable envelopes to clipboard or disk
/// - Import .zsp portable envelopes from clipboard or disk
class ServicePlanManagerDialog extends StatefulWidget {
  final LibraryRepository repository;
  final ServicePlaylist playlist;
  final BibleService bibleService;
  final String? activePlanId;
  final ValueChanged<ServicePlan>? onPlanLoaded;
  final ValueChanged<Set<int>>? onWarningIndicesChanged;

  const ServicePlanManagerDialog({
    super.key,
    required this.repository,
    required this.playlist,
    required this.bibleService,
    this.activePlanId,
    this.onPlanLoaded,
    this.onWarningIndicesChanged,
  });

  /// Displays the Service Plan Manager dialog.
  static Future<void> show({
    required BuildContext context,
    required LibraryRepository repository,
    required ServicePlaylist playlist,
    required BibleService bibleService,
    String? activePlanId,
    ValueChanged<ServicePlan>? onPlanLoaded,
    ValueChanged<Set<int>>? onWarningIndicesChanged,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => ServicePlanManagerDialog(
        repository: repository,
        playlist: playlist,
        bibleService: bibleService,
        activePlanId: activePlanId,
        onPlanLoaded: onPlanLoaded,
        onWarningIndicesChanged: onWarningIndicesChanged,
      ),
    );
  }

  @override
  State<ServicePlanManagerDialog> createState() =>
      _ServicePlanManagerDialogState();
}

class _ServicePlanManagerDialogState extends State<ServicePlanManagerDialog> {
  List<ServicePlanSummary> _plans = [];
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _refreshPlans();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _refreshPlans() {
    setState(() {
      _plans = widget.repository.listServicePlans();
    });
  }

  List<ServicePlanSummary> get _filteredPlans {
    if (_searchQuery.trim().isEmpty) return _plans;
    final q = _searchQuery.toLowerCase();
    return _plans.where((p) => p.title.toLowerCase().contains(q)).toList();
  }

  Future<void> _handleLoadPlan(String planId) async {
    final plan = widget.repository.loadServicePlan(planId);
    if (plan == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to load service plan')),
      );
      return;
    }

    // Check for missing Bible translations
    final report = ServicePlanAssetVerifier.detectMissingTranslations(
      plan,
      widget.bibleService,
    );

    if (report.hasMissing && mounted) {
      final resolution = await MissingTranslationsDialog.show(
        context: context,
        missing: report.missingTranslations,
        bibleService: widget.bibleService,
      );

      if (resolution == MissingTranslationResolution.cancel) {
        return; // Operator aborted loading
      }

      if (resolution == MissingTranslationResolution.downloadInstalled) {
        plan.applyTo(widget.playlist);
        widget.onWarningIndicesChanged?.call({});
        widget.onPlanLoaded?.call(plan);
        if (mounted) Navigator.of(context).pop();
        return;
      }

      if (resolution == MissingTranslationResolution.loadAnyway) {
        plan.applyTo(widget.playlist);
        widget.onWarningIndicesChanged?.call(report.affectedItemIndices);
        widget.onPlanLoaded?.call(plan);
        if (mounted) Navigator.of(context).pop();
        return;
      }
    } else {
      plan.applyTo(widget.playlist);
      widget.onWarningIndicesChanged?.call({});
      widget.onPlanLoaded?.call(plan);
      if (mounted) Navigator.of(context).pop();
    }
  }

  void _handleDuplicatePlan(String planId) {
    final copy = widget.repository.duplicateServicePlan(planId);
    if (copy != null) {
      _refreshPlans();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Duplicated plan as "${copy.title}"'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _handleDeletePlan(ServicePlanSummary summary) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final colors = ctx.studioColors;
        return AlertDialog(
          backgroundColor: colors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: colors.borderLight),
          ),
          title: Text(
            'Delete Service Plan?',
            style: TextStyle(color: colors.textPrimary),
          ),
          content: Text(
            'Are you sure you want to permanently delete "${summary.title}"? This cannot be undone.',
            style: TextStyle(color: colors.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(
                'Cancel',
                style: TextStyle(color: colors.textSecondary),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.emergencyRed,
                foregroundColor: Colors.white,
              ),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      widget.repository.deleteServicePlan(summary.id);
      _refreshPlans();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Deleted "${summary.title}"')));
      }
    }
  }

  Future<void> _handleExportZspClipboard(String planId) async {
    final plan = widget.repository.loadServicePlan(planId);
    if (plan != null) {
      final jsonEnvelope = plan.exportZsp();
      await Clipboard.setData(ClipboardData(text: jsonEnvelope));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Exported "${plan.title}" to clipboard as .zsp envelope',
            ),
            backgroundColor: const Color(0xFF166534),
          ),
        );
      }
    }
  }

  Future<void> _handleExportZspDisk(String planId) async {
    final plan = widget.repository.loadServicePlan(planId);
    if (plan == null) return;

    final controller = TextEditingController(
      text: '${plan.title.replaceAll(RegExp(r'[^\w\s-]'), '_')}.zsp',
    );

    final path = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final colors = ctx.studioColors;
        return AlertDialog(
          backgroundColor: colors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: colors.borderLight),
          ),
          title: Text(
            'Export .zsp File',
            style: TextStyle(color: colors.textPrimary),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Enter destination filename or absolute path:',
                style: TextStyle(color: colors.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: controller,
                autofocus: true,
                style: TextStyle(color: colors.textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: colors.panel,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: colors.borderLight),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: Text(
                'Cancel',
                style: TextStyle(color: colors.textSecondary),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.lime,
                foregroundColor: colors.limeDark,
              ),
              child: const Text('Export'),
            ),
          ],
        );
      },
    );

    if (path != null && path.isNotEmpty) {
      try {
        final file = File(path);
        await file.writeAsString(plan.exportZsp());
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Saved plan to "${file.path}"'),
              backgroundColor: const Color(0xFF166534),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to write file: $e'),
              backgroundColor: const Color(0xFFDC2626),
            ),
          );
        }
      }
    }
  }

  Future<void> _handleImportZspClipboard() async {
    final data = await Clipboard.getData('text/plain');
    final text = data?.text?.trim();

    if (text == null || text.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            const SnackBar(content: Text('Clipboard does not contain text')),
          );
      }
      return;
    }

    try {
      final imported = ServicePlan.parseZsp(text, asCopy: true);
      widget.repository.saveServicePlan(imported);
      _refreshPlans();
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              content: Text('Imported "${imported.title}" from clipboard'),
              backgroundColor: const Color(0xFF166534),
            ),
          );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              content: Text('Invalid .zsp format: $e'),
              backgroundColor: const Color(0xFFDC2626),
            ),
          );
      }
    }
  }

  Future<void> _handleImportZspDisk() async {
    final controller = TextEditingController();

    final path = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final colors = ctx.studioColors;
        return AlertDialog(
          backgroundColor: colors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: colors.borderLight),
          ),
          title: Text(
            'Import .zsp File',
            style: TextStyle(color: colors.textPrimary),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Enter absolute path to the .zsp file:',
                style: TextStyle(color: colors.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: controller,
                autofocus: true,
                style: TextStyle(color: colors.textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: colors.panel,
                  hintText: 'C:\\path\\to\\plan.zsp',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: colors.borderLight),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: Text(
                'Cancel',
                style: TextStyle(color: colors.textSecondary),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.lime,
                foregroundColor: colors.limeDark,
              ),
              child: const Text('Import'),
            ),
          ],
        );
      },
    );

    if (path != null && path.isNotEmpty) {
      try {
        final file = File(path);
        if (!file.existsSync()) {
          throw FileSystemException('File does not exist', path);
        }
        final raw = await file.readAsString();
        final imported = ServicePlan.parseZsp(raw, asCopy: true);
        widget.repository.saveServicePlan(imported);
        _refreshPlans();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Imported "${imported.title}" from file'),
              backgroundColor: const Color(0xFF166534),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to import .zsp file: $e'),
              backgroundColor: const Color(0xFFDC2626),
            ),
          );
        }
      }
    }
  }

  Future<void> _handleSaveActiveServiceAs() async {
    final controller = TextEditingController(text: widget.playlist.name);

    final title = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final colors = ctx.studioColors;
        return AlertDialog(
          backgroundColor: colors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: colors.borderLight),
          ),
          title: Text(
            'Save Plan As...',
            style: TextStyle(color: colors.textPrimary),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Enter title for this service plan:',
                style: TextStyle(color: colors.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: controller,
                autofocus: true,
                style: TextStyle(color: colors.textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: colors.panel,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: colors.borderLight),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: Text(
                'Cancel',
                style: TextStyle(color: colors.textSecondary),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.lime,
                foregroundColor: colors.limeDark,
              ),
              child: const Text('Save Plan'),
            ),
          ],
        );
      },
    );

    if (title != null && title.isNotEmpty) {
      final now = DateTime.now();
      final newPlan = ServicePlan(
        id: 'plan_${now.microsecondsSinceEpoch}',
        title: title,
        items: List.of(widget.playlist.items),
        createdAt: now,
        updatedAt: now,
      );
      widget.repository.saveServicePlan(newPlan);
      widget.playlist.setName(title);
      _refreshPlans();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Saved active service as "$title"'),
            backgroundColor: const Color(0xFF166534),
          ),
        );
      }
    }
  }

  void _handleCreateNewPlan() {
    final now = DateTime.now();
    final newPlan = ServicePlan(
      id: 'plan_${now.microsecondsSinceEpoch}',
      title: 'Sunday Worship Service',
      items: const [],
      createdAt: now,
      updatedAt: now,
    );
    widget.repository.saveServicePlan(newPlan);
    _refreshPlans();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Created new empty service plan')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final plans = _filteredPlans;

    return Dialog(
      backgroundColor: colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.borderLight),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Bar: Header Icon, Title & Close Button
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: colors.lime.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: colors.lime.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Icon(
                      Icons.folder_shared_rounded,
                      color: colors.lime,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'SERVICE PLAN MANAGER',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Browse, restore, duplicate, and exchange service orders via SQLite & .zsp',
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: colors.textMuted, size: 20),
                    splashRadius: 18,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Search bar & Toolbar Actions
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 36,
                      child: TextField(
                        controller: _searchController,
                        onChanged: (val) => setState(() => _searchQuery = val),
                        style: TextStyle(
                          fontSize: 13,
                          color: colors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Search service plans...',
                          hintStyle: TextStyle(
                            fontSize: 12.5,
                            color: colors.textMuted,
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            size: 17,
                            color: colors.textMuted,
                          ),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 14),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                          filled: true,
                          fillColor: colors.subPanel,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(color: colors.borderLight),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(color: colors.borderLight),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('New Plan'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.lime,
                      foregroundColor: colors.limeDark,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    onPressed: _handleCreateNewPlan,
                  ),
                  const SizedBox(width: 6),
                  PopupMenuButton<String>(
                    tooltip: 'More plan actions',
                    constraints: const BoxConstraints(
                      minWidth: 220,
                      maxWidth: 320,
                    ),
                    color: colors.panel,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: BorderSide(color: colors.borderLight),
                    ),
                    onSelected: (val) {
                      switch (val) {
                        case 'save_active':
                          _handleSaveActiveServiceAs();
                          break;
                        case 'import_clip':
                          _handleImportZspClipboard();
                          break;
                        case 'import_disk':
                          _handleImportZspDisk();
                          break;
                      }
                    },
                    itemBuilder: (ctx) => [
                      PopupMenuItem(
                        value: 'save_active',
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.save_as_outlined,
                              size: 16,
                              color: colors.lime,
                            ),
                            const SizedBox(width: 8),
                            const Flexible(
                              child: Text(
                                'Save Active Service As...',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const PopupMenuDivider(),
                      PopupMenuItem(
                        value: 'import_clip',
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.content_paste_rounded,
                              size: 16,
                              color: colors.textSecondary,
                            ),
                            const SizedBox(width: 8),
                            const Flexible(
                              child: Text(
                                'Import .zsp (Clipboard)',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'import_disk',
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.file_open_outlined,
                              size: 16,
                              color: colors.textSecondary,
                            ),
                            const SizedBox(width: 8),
                            const Flexible(
                              child: Text(
                                'Import .zsp (From File)...',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    child: Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: colors.subPanel,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: colors.borderLight),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.more_vert_rounded,
                            size: 16,
                            color: colors.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Saved Plans List or Empty Placeholder
              Expanded(
                child: plans.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: colors.subPanel,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: colors.borderLight),
                              ),
                              child: Icon(
                                Icons.format_list_bulleted_rounded,
                                size: 24,
                                color: colors.textMuted,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _searchQuery.isNotEmpty
                                  ? 'No plans match "$_searchQuery"'
                                  : 'No saved service plans found',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Save your current service order or import a .zsp file to get started.',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        itemCount: plans.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final summary = plans[index];
                          final isActive = summary.id == widget.activePlanId;

                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: colors.subPanel,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isActive
                                    ? colors.lime
                                    : colors.borderLight,
                                width: isActive ? 1.5 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.event_note_rounded,
                                  size: 20,
                                  color: isActive
                                      ? colors.lime
                                      : colors.textSecondary,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              summary.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                                color: colors.textPrimary,
                                              ),
                                            ),
                                          ),
                                          if (isActive) ...[
                                            const SizedBox(width: 8),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 1.5,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: colors.lime.withValues(
                                                  alpha: 0.15,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                                border: Border.all(
                                                  color: colors.lime,
                                                ),
                                              ),
                                              child: Text(
                                                'ACTIVE',
                                                style: TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: colors.lime,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${summary.itemCount} items • Last modified ${summary.updatedAt.toLocal().toString().split('.').first}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: colors.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),

                                // Action Buttons
                                ElevatedButton(
                                  onPressed: () => _handleLoadPlan(summary.id),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: colors.lime,
                                    foregroundColor: colors.limeDark,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: const Text('Load'),
                                ),
                                const SizedBox(width: 6),
                                IconButton(
                                  icon: const Icon(
                                    Icons.content_copy_rounded,
                                    size: 15,
                                  ),
                                  tooltip: 'Duplicate Template',
                                  splashRadius: 14,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 26,
                                    minHeight: 26,
                                  ),
                                  onPressed: () =>
                                      _handleDuplicatePlan(summary.id),
                                ),
                                PopupMenuButton<String>(
                                  tooltip: 'Export .zsp',
                                  color: colors.panel,
                                  onSelected: (val) {
                                    if (val == 'clipboard') {
                                      _handleExportZspClipboard(summary.id);
                                    } else if (val == 'disk') {
                                      _handleExportZspDisk(summary.id);
                                    }
                                  },
                                  itemBuilder: (ctx) => [
                                    const PopupMenuItem(
                                      value: 'clipboard',
                                      child: Text('Copy .zsp to Clipboard'),
                                    ),
                                    const PopupMenuItem(
                                      value: 'disk',
                                      child: Text('Export .zsp to Disk...'),
                                    ),
                                  ],
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: Icon(
                                      Icons.file_upload_outlined,
                                      size: 16,
                                      color: colors.textSecondary,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 16,
                                    color: colors.emergencyRed,
                                  ),
                                  tooltip: 'Delete Plan',
                                  splashRadius: 14,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 26,
                                    minHeight: 26,
                                  ),
                                  onPressed: () => _handleDeletePlan(summary),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
