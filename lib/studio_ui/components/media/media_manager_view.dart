import 'dart:io';

import 'package:flutter/material.dart';

import '../../../broadcast/broadcast_hub.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../data/database/app_database.dart';
import '../../../data/services/media_storage_service.dart';
import '../../../domain/models/custom_shader_spec.dart';
import '../../../domain/models/media_item.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/service_playlist.dart';
import '../../../rendering/canvas/virtual_slide_canvas.dart';
import '../common/search_input_field.dart';

/// Full-screen or docked Media Manager workstation.
///
/// Features:
/// 1. Output Background Templates (Built-in GLSL shaders, Custom Shaders, Colors/Gradients).
/// 2. Uploaded Media Library (Local application storage for user images & videos).
/// 3. Live Output Peek (16:9 real-time monitor reflecting current broadcast output).
/// 4. Interactive controls: single-click background switcher, double-click to output.
class MediaManagerView extends StatefulWidget {
  final BroadcastHub hub;
  final LibraryRepository repository;
  final MediaStorageService mediaService;
  final ValueChanged<PlaylistItem>? onAddItemToService;
  final VoidCallback? onOpenShaderStudio;
  final ValueChanged<BackgroundSpec>? onSelectShader;
  final VoidCallback? onBackToService;

  const MediaManagerView({
    super.key,
    required this.hub,
    required this.repository,
    required this.mediaService,
    this.onAddItemToService,
    this.onOpenShaderStudio,
    this.onSelectShader,
    this.onBackToService,
  });

  @override
  State<MediaManagerView> createState() => _MediaManagerViewState();
}

class _MediaManagerViewState extends State<MediaManagerView> {
  int _activeCategory = 0; // 0 = All, 1 = Templates, 2 = Images, 3 = Videos
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  bool _isUploading = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleUploadMedia() async {
    setState(() => _isUploading = true);
    try {
      final items = await widget.mediaService.pickAndUploadMedia();
      if (mounted) {
        final colors = context.studioColors;
        if (items.isNotEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Successfully uploaded ${items.length} media ${items.length == 1 ? 'file' : 'files'}',
              ),
              backgroundColor: colors.deepGreen,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Upload failed: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isUploading = false);
      }
    }
  }

  void _sendBackgroundToOutput(BackgroundSpec background, String title) {
    final selectShader = widget.onSelectShader;
    if (selectShader != null &&
        background.type == BackgroundType.shaderPreset) {
      selectShader(background);
    } else {
      widget.hub.setBackground(background);
    }
    final colors = context.studioColors;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Applied "$title" to Live Output'),
        backgroundColor: colors.deepGreen,
        duration: const Duration(milliseconds: 1500),
      ),
    );
    setState(() {});
  }

  void _sendMediaToOutput(UploadedMediaItem media) {
    final background = media.toBackgroundSpec();
    widget.hub.setBackground(background);
    final slide = ProjectionSlide(
      id: media.id,
      category: SlideCategory.custom,
      header: media.name,
      body: '',
      footer: '',
      background: background,
    );
    widget.hub.projectSlide(slide);

    final colors = context.studioColors;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Sent "${media.name}" to Live Output'),
        backgroundColor: colors.deepGreen,
        duration: const Duration(seconds: 2),
      ),
    );
    setState(() {});
  }

  Future<void> _confirmDeleteMedia(UploadedMediaItem media) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Uploaded Media?'),
        content: Text(
          'Are you sure you want to delete "${media.name}" from the application? This will also remove the file from local storage.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await widget.mediaService.deleteMedia(media);
      if (mounted) {
        setState(() {});
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final allUploaded = widget.repository.getUploadedMedia(
      query: _searchQuery.isNotEmpty ? _searchQuery : null,
      typeFilter: _activeCategory == 2
          ? MediaType.image
          : (_activeCategory == 3 ? MediaType.video : null),
    );

    final customShaders = widget.repository.getAllCustomShaders();

    return Container(
      color: colors.background,
      child: Column(
        children: [
          // Top Navigation & Action Header
          _buildHeader(colors),
          const Divider(height: 1),

          // Main Body: Left Content Deck & Right Live Output Peek
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Left Column: Media Browser & Template Grid
                  Expanded(
                    child: Column(
                      children: [
                        _buildToolbar(colors),
                        const Divider(height: 1),
                        Expanded(
                          child: _buildGallery(
                            colors: colors,
                            uploadedMedia: allUploaded,
                            customShaders: customShaders,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Vertical Divider
                  if (constraints.maxWidth >= 900)
                    Container(width: 1, color: colors.border),

                  // Right Column: Live Output Peek Monitor (~360px)
                  if (constraints.maxWidth >= 900)
                    Container(
                      width: 360,
                      color: colors.panel,
                      child: _buildLiveOutputPeek(colors),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(StudioPalette colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      color: colors.elevated,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 700;
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    if (widget.onBackToService != null) ...[
                      IconButton(
                        onPressed: widget.onBackToService,
                        icon: const Icon(Icons.arrow_back_rounded, size: 20),
                        tooltip: 'Return to Service Plan',
                        style: IconButton.styleFrom(
                          foregroundColor: colors.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: colors.lime.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Icon(
                          Icons.perm_media_rounded,
                          color: colors.lime,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            children: [
                              Text(
                                'MEDIA MANAGER & BACKGROUND STUDIO',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                  color: colors.textPrimary,
                                ),
                              ),
                              if (!isNarrow)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.lime.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(
                                      color: colors.lime.withValues(alpha: 0.3),
                                    ),
                                  ),
                                  child: Text(
                                    'OUTPUT READY',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: colors.lime,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Select background templates or double-click uploaded media to send directly to Live Output',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),

              // Upload and Action Buttons
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.onOpenShaderStudio != null && !isNarrow) ...[
                    OutlinedButton.icon(
                      onPressed: widget.onOpenShaderStudio,
                      icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                      label: const Text('Shader Studio'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.textPrimary,
                        side: BorderSide(color: colors.borderLight),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  ElevatedButton.icon(
                    onPressed: _isUploading ? null : _handleUploadMedia,
                    icon: _isUploading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.file_upload_outlined, size: 16),
                    label: Text(
                      _isUploading ? 'Uploading...' : '+ Upload Media',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.lime,
                      foregroundColor: colors.limeDark,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildToolbar(StudioPalette colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      color: colors.panel,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 600;
          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: _buildCategoryPills(colors),
                ),
                const SizedBox(height: 8),
                SearchInputField(
                  controller: _searchController,
                  hintText: 'Search templates & media...',
                  onChanged: (q) => setState(() => _searchQuery = q.trim()),
                  onClear: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                ),
              ],
            );
          }
          return Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: _buildCategoryPills(colors),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 220,
                child: SearchInputField(
                  controller: _searchController,
                  hintText: 'Search templates & media...',
                  onChanged: (q) => setState(() => _searchQuery = q.trim()),
                  onClear: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCategoryPills(StudioPalette colors) {
    final categories = [
      'All Media',
      'Background Templates',
      'Images',
      'Videos',
    ];

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(categories.length, (idx) {
        final isSelected = _activeCategory == idx;
        return Padding(
          padding: const EdgeInsets.only(right: 6),
          child: InkWell(
            onTap: () => setState(() => _activeCategory = idx),
            borderRadius: BorderRadius.circular(6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: isSelected
                    ? colors.lime.withValues(alpha: 0.15)
                    : colors.card,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: isSelected ? colors.lime : colors.borderLight,
                ),
              ),
              child: Text(
                categories[idx],
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? colors.lime : colors.textSecondary,
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildGallery({
    required StudioPalette colors,
    required List<UploadedMediaItem> uploadedMedia,
    required List<CustomShaderSpec> customShaders,
  }) {
    final showTemplates = _activeCategory == 0 || _activeCategory == 1;
    final showUploaded =
        _activeCategory == 0 || _activeCategory == 2 || _activeCategory == 3;

    final templates = _buildTemplatesList(customShaders);
    final filteredTemplates = _searchQuery.isEmpty
        ? templates
        : templates
              .where(
                (t) =>
                    t.title.toLowerCase().contains(_searchQuery.toLowerCase()),
              )
              .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Output Background Templates Section
          if (showTemplates) ...[
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.palette_outlined, size: 16, color: colors.lime),
                    const SizedBox(width: 8),
                    Text(
                      'OUTPUT BACKGROUND TEMPLATES',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: colors.textPrimary,
                      ),
                    ),
                  ],
                ),
                Text(
                  '(${filteredTemplates.length}) • Click to apply to Live Output',
                  style: TextStyle(fontSize: 11, color: colors.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: filteredTemplates.map((preset) {
                final isLive =
                    widget.hub.activeBackground.selectionKey ==
                    preset.background.selectionKey;

                return _TemplatePresetCard(
                  title: preset.title,
                  description: preset.description,
                  background: preset.background,
                  isLive: isLive,
                  onSelect: () =>
                      _sendBackgroundToOutput(preset.background, preset.title),
                  onAddToService: widget.onAddItemToService != null
                      ? () {
                          final item = PlaylistItem(
                            id: 'pl_bg_${preset.id}_${DateTime.now().millisecondsSinceEpoch}',
                            title: preset.title,
                            subtitle: preset.description,
                            category: SlideCategory.custom,
                            slides: [
                              ProjectionSlide(
                                id: 'slide_bg_${preset.id}',
                                category: SlideCategory.custom,
                                header: preset.title,
                                body: '',
                                footer: preset.description,
                                background: preset.background,
                              ),
                            ],
                          );
                          widget.onAddItemToService!(item);
                        }
                      : null,
                );
              }).toList(),
            ),
            const SizedBox(height: 24),
          ],

          // 2. Uploaded Media Section
          if (showUploaded) ...[
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.cloud_upload_outlined,
                      size: 16,
                      color: colors.lime,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'UPLOADED APPLICATION MEDIA',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: colors.textPrimary,
                      ),
                    ),
                  ],
                ),
                Text(
                  '(${uploadedMedia.length}) • Double-click to send to Live Output',
                  style: TextStyle(fontSize: 11, color: colors.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (uploadedMedia.isEmpty)
              _buildEmptyMediaState(colors)
            else
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: uploadedMedia.map((item) {
                  final isLive =
                      widget.hub.activeBackground.presetIdOrPath ==
                      item.filePath;

                  return _UploadedMediaCard(
                    item: item,
                    isLive: isLive,
                    onDoubleClick: () => _sendMediaToOutput(item),
                    onDelete: () => _confirmDeleteMedia(item),
                    onAddToService: widget.onAddItemToService != null
                        ? () =>
                              widget.onAddItemToService!(item.toPlaylistItem())
                        : null,
                  );
                }).toList(),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyMediaState(StudioPalette colors) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.borderLight),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.perm_media_outlined, size: 38, color: colors.textMuted),
          const SizedBox(height: 12),
          Text(
            _searchQuery.isEmpty
                ? 'No uploaded images or videos in the application'
                : 'No media matching "$_searchQuery"',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Only files explicitly uploaded into Zestage are available here.\nClick "+ Upload Media" to import background images or motion video loops.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: colors.textMuted),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _handleUploadMedia,
            icon: const Icon(Icons.file_upload_outlined, size: 16),
            label: const Text('Upload Media Files'),
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.lime,
              foregroundColor: colors.limeDark,
              textStyle: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveOutputPeek(StudioPalette colors) {
    final activeBg = widget.hub.activeBackground;
    final activeSlide = widget.hub.projectedSlide;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with Live Pulsing Badge
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: colors.lime,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: colors.lime.withValues(alpha: 0.6),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'LIVE OUTPUT PEEK',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.lime.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'BROADCASTING',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: colors.lime,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // 16:9 Live Output Preview Container
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: VirtualSlideCanvas(
                      slide: activeSlide,
                      backgroundOverride: activeBg,
                      isEcoMode: false,
                      isMuted: true,
                    ),
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '16:9 OUTPUT',
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Output Telemetry Details
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.card,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.borderLight),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildTelemetryRow(
                  label: 'Active Background',
                  value: _formatBackgroundLabel(activeBg),
                  colors: colors,
                ),
                const SizedBox(height: 6),
                _buildTelemetryRow(
                  label: 'Slide Content',
                  value: activeSlide.header.isNotEmpty
                      ? activeSlide.header
                      : (activeSlide.body.isNotEmpty
                            ? activeSlide.body.split('\n').first
                            : '(Background Only / Empty)'),
                  colors: colors,
                ),
                const SizedBox(height: 6),
                _buildTelemetryRow(
                  label: 'NDI Broadcast',
                  value: widget.hub.ndiOutputEnabled
                      ? 'Online (1080p60)'
                      : 'Off',
                  colors: colors,
                  valueColor: widget.hub.ndiOutputEnabled ? colors.lime : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Live Quick Actions Deck
          Text(
            'QUICK OUTPUT ACTIONS',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    widget.hub.setBackground(BackgroundSpec.shaderAurora);
                    setState(() {});
                  },
                  icon: const Icon(Icons.restart_alt_rounded, size: 14),
                  label: const Text('Reset Aurora'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.textPrimary,
                    side: BorderSide(color: colors.borderLight),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    textStyle: const TextStyle(fontSize: 10.5),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    widget.hub.setBackground(BackgroundSpec.transparentOverlay);
                    setState(() {});
                  },
                  icon: const Icon(Icons.layers_clear_outlined, size: 14),
                  label: const Text('Clear Alpha'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.textPrimary,
                    side: BorderSide(color: colors.borderLight),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    textStyle: const TextStyle(fontSize: 10.5),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTelemetryRow({
    required String label,
    required String value,
    required StudioPalette colors,
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11, color: colors.textSecondary),
        ),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: valueColor ?? colors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }

  String _formatBackgroundLabel(BackgroundSpec bg) {
    switch (bg.type) {
      case BackgroundType.shaderPreset:
        return 'GLSL: ${bg.presetIdOrPath ?? 'Aurora'}';
      case BackgroundType.imageFile:
        return 'Image: ${bg.presetIdOrPath != null ? File(bg.presetIdOrPath!).uri.pathSegments.last : 'File'}';
      case BackgroundType.videoLoop:
        return 'Video: ${bg.presetIdOrPath != null ? File(bg.presetIdOrPath!).uri.pathSegments.last : 'Loop'}';
      case BackgroundType.transparentAlpha:
        return 'Transparent Alpha';
      case BackgroundType.gradient:
        return 'Gradient Backdrop';
    }
  }

  List<_TemplateItem> _buildTemplatesList(
    List<CustomShaderSpec> customShaders,
  ) {
    final list = <_TemplateItem>[
      _TemplateItem(
        id: 'aurora',
        title: 'Northern Lights Aurora',
        description: 'GLSL Procedural Shader • 60fps',
        background: BackgroundSpec.shaderAurora,
      ),
      _TemplateItem(
        id: 'bokeh',
        title: 'Warm Floating Bokeh',
        description: 'GLSL Procedural Shader • 60fps',
        background: BackgroundSpec.shaderWarmBokeh,
      ),
      _TemplateItem(
        id: 'light_rays',
        title: 'Heavenly God Rays',
        description: 'GLSL Procedural Shader • 60fps',
        background: BackgroundSpec.shaderLightRays,
      ),
      _TemplateItem(
        id: 'ocean',
        title: 'Deep Ocean Waves',
        description: 'GLSL Procedural Shader • 60fps',
        background: BackgroundSpec.shaderDeepOcean,
      ),
      _TemplateItem(
        id: 'particles',
        title: 'Starlight Particles',
        description: 'GLSL Procedural Shader • 60fps',
        background: BackgroundSpec.shaderParticles,
      ),
      _TemplateItem(
        id: 'royal_sanctuary',
        title: 'Royal Sanctuary',
        description: 'Smooth Multi-Stop Gradient',
        background: BackgroundSpec.royalSanctuary,
      ),
      _TemplateItem(
        id: 'warm_gold',
        title: 'Warm Gold Glow',
        description: 'Warm Worship Gradient',
        background: BackgroundSpec.warmGoldGlow,
      ),
      _TemplateItem(
        id: 'deep_ocean_gradient',
        title: 'Midnight Blue',
        description: 'Deep Contrast Gradient',
        background: BackgroundSpec.deepOcean,
      ),
    ];

    for (final cs in customShaders) {
      list.add(
        _TemplateItem(
          id: cs.id,
          title: cs.name,
          description:
              'Custom Shader (${cs.basePreset.displayName}) • ${cs.speed.toStringAsFixed(1)}x',
          background: cs.toBackgroundSpec(),
        ),
      );
    }

    return list;
  }
}

class _TemplateItem {
  final String id;
  final String title;
  final String description;
  final BackgroundSpec background;

  _TemplateItem({
    required this.id,
    required this.title,
    required this.description,
    required this.background,
  });
}

class _TemplatePresetCard extends StatelessWidget {
  final String title;
  final String description;
  final BackgroundSpec background;
  final bool isLive;
  final VoidCallback onSelect;
  final VoidCallback? onAddToService;

  const _TemplatePresetCard({
    required this.title,
    required this.description,
    required this.background,
    required this.isLive,
    required this.onSelect,
    this.onAddToService,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    return InkWell(
      onTap: onSelect,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 190,
        height: 140,
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isLive ? colors.lime : colors.borderLight,
            width: isLive ? 2 : 1,
          ),
          boxShadow: isLive
              ? [
                  BoxShadow(
                    color: colors.lime.withValues(alpha: 0.25),
                    blurRadius: 8,
                  ),
                ]
              : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Preview Canvas (65% height)
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: VirtualSlideCanvas(
                      slide: ProjectionSlide(
                        id: 'preview',
                        category: SlideCategory.custom,
                        header: '',
                        body: '',
                        footer: '',
                        background: background,
                      ),
                      backgroundOverride: background,
                      isEcoMode: true,
                      isMuted: true,
                    ),
                  ),
                  if (isLive)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.lime,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'LIVE BACKGROUND',
                          style: TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w800,
                            color: colors.limeDark,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Card Footer
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              color: colors.panel,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: colors.textPrimary,
                          ),
                        ),
                        Text(
                          description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9.5,
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onAddToService != null)
                    Tooltip(
                      message: 'Add to Service Plan',
                      child: InkWell(
                        onTap: onAddToService,
                        borderRadius: BorderRadius.circular(4),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.add_circle_outline_rounded,
                            size: 16,
                            color: colors.lime,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UploadedMediaCard extends StatelessWidget {
  final UploadedMediaItem item;
  final bool isLive;
  final VoidCallback onDoubleClick;
  final VoidCallback onDelete;
  final VoidCallback? onAddToService;

  const _UploadedMediaCard({
    required this.item,
    required this.isLive,
    required this.onDoubleClick,
    required this.onDelete,
    this.onAddToService,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final file = File(item.filePath);
    final fileExists = file.existsSync();

    return InkWell(
      onDoubleTap: onDoubleClick,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 190,
        height: 155,
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isLive ? colors.lime : colors.borderLight,
            width: isLive ? 2 : 1,
          ),
          boxShadow: isLive
              ? [
                  BoxShadow(
                    color: colors.lime.withValues(alpha: 0.25),
                    blurRadius: 8,
                  ),
                ]
              : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Preview Thumbnail
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (fileExists && item.isImage)
                    Image.file(
                      file,
                      fit: BoxFit.cover,
                      errorBuilder: (ctx, err, st) =>
                          _buildMediaFallback(colors),
                    )
                  else
                    _buildMediaFallback(colors),

                  // Media Type Badge
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            item.isVideo
                                ? Icons.videocam_rounded
                                : Icons.image_rounded,
                            size: 11,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            item.isVideo ? 'VIDEO' : 'IMAGE',
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Live Output Badge
                  if (isLive)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.lime,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'LIVE',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: colors.limeDark,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Card Footer
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              color: colors.panel,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: colors.textPrimary,
                          ),
                        ),
                        Text(
                          item.formattedFileSize,
                          style: TextStyle(
                            fontSize: 9.5,
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (onAddToService != null)
                        Tooltip(
                          message: 'Add to Service Plan',
                          child: InkWell(
                            onTap: onAddToService,
                            borderRadius: BorderRadius.circular(4),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                Icons.add_circle_outline_rounded,
                                size: 16,
                                color: colors.lime,
                              ),
                            ),
                          ),
                        ),
                      Tooltip(
                        message: 'Delete Media',
                        child: InkWell(
                          onTap: onDelete,
                          borderRadius: BorderRadius.circular(4),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              Icons.delete_outline_rounded,
                              size: 16,
                              color: colors.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMediaFallback(StudioPalette colors) {
    return Container(
      color: colors.card,
      child: Center(
        child: Icon(
          item.isVideo ? Icons.movie_outlined : Icons.image_outlined,
          size: 32,
          color: colors.textMuted,
        ),
      ),
    );
  }
}
