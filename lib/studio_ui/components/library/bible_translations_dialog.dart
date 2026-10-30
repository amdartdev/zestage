import 'dart:io';
import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/bible_service.dart';
import '../../../domain/models/bible_models.dart';

/// Modal dialog for managing installed Bible translations, exploring the 114-version
/// dataset catalog from `bible_json_db`, and importing physical JSON translations.
class BibleTranslationsDialog extends StatefulWidget {
  final BibleService bibleService;
  final LibraryRepository repository;

  const BibleTranslationsDialog({
    super.key,
    required this.bibleService,
    required this.repository,
  });

  static Future<void> show({
    required BuildContext context,
    required BibleService bibleService,
    required LibraryRepository repository,
  }) {
    return showDialog(
      context: context,
      builder: (ctx) => BibleTranslationsDialog(
        bibleService: bibleService,
        repository: repository,
      ),
    );
  }

  @override
  State<BibleTranslationsDialog> createState() =>
      _BibleTranslationsDialogState();
}

class _BibleTranslationsDialogState extends State<BibleTranslationsDialog> {
  final TextEditingController _importPathController = TextEditingController();
  final TextEditingController _catalogSearchController =
      TextEditingController();
  int _selectedTabIndex = 0; // 0: Installed, 1: Catalog
  String _selectedLocale = 'all';
  bool _isImporting = false;
  String? _busyVersionId;
  String? _statusMessage;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    if (widget.bibleService.installedVersions.isEmpty) {
      _selectedTabIndex = 1;
    }
  }

  @override
  void dispose() {
    _importPathController.dispose();
    _catalogSearchController.dispose();
    super.dispose();
  }

  Future<void> _importFile() async {
    final path = _importPathController.text.trim();
    if (path.isEmpty) return;

    setState(() {
      _isImporting = true;
      _statusMessage = null;
      _isError = false;
    });

    try {
      final file = File(path);
      if (!file.existsSync()) {
        setState(() {
          _isImporting = false;
          _isError = true;
          _statusMessage = 'File does not exist: $path';
        });
        return;
      }

      final imported = await widget.bibleService.importBibleFile(file);
      setState(() {
        _isImporting = false;
        _isError = false;
        _statusMessage =
            'Successfully imported ${imported.name} (${imported.abbreviation})!';
        _importPathController.clear();
      });
    } catch (e) {
      setState(() {
        _isImporting = false;
        _isError = true;
        _statusMessage = 'Import error: $e';
      });
    }
  }

  Future<void> _pinVersion(BibleMetadata meta) async {
    setState(() {
      _busyVersionId = meta.id;
      _statusMessage = null;
    });
    try {
      await widget.bibleService.pinVersionOffline(meta.id);
      setState(() {
        _busyVersionId = null;
        _statusMessage = 'Pinned ${meta.name} (${meta.abbreviation}) for offline access!';
        _isError = false;
      });
    } catch (e) {
      setState(() {
        _busyVersionId = null;
        _statusMessage = 'Failed to pin ${meta.abbreviation}: $e';
        _isError = true;
      });
    }
  }

  Future<void> _activateVersion(String versionId) async {
    setState(() {
      _busyVersionId = versionId;
      _statusMessage = null;
    });
    try {
      await widget.bibleService.loadAndActivateVersion(versionId);
      setState(() {
        _busyVersionId = null;
        _statusMessage = 'Active Bible set to $versionId!';
        _isError = false;
      });
    } catch (e) {
      setState(() {
        _busyVersionId = null;
        _statusMessage = 'Error switching to $versionId: $e';
        _isError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final versions = widget.bibleService.installedVersions;
    final catalog = widget.bibleService.allCatalogVersions;
    final activeId = widget.bibleService.activeVersion?.id;
    final locales = ['all', ...widget.bibleService.availableLocales];

    final query = _catalogSearchController.text.trim().toLowerCase();
    final filteredCatalog = catalog.where((m) {
      if (_selectedLocale != 'all' && m.language.toLowerCase() != _selectedLocale.toLowerCase()) {
        return false;
      }
      if (query.isNotEmpty) {
        final matchesAbbr = m.abbreviation.toLowerCase().contains(query);
        final matchesName = m.name.toLowerCase().contains(query);
        final matchesLang = m.languageName.toLowerCase().contains(query);
        if (!matchesAbbr && !matchesName && !matchesLang) return false;
      }
      return true;
    }).toList();

    return Dialog(
      backgroundColor: colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.borderLight),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: colors.lime.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.auto_stories_rounded,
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
                          'Bible Translations',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                        Text(
                          '114 translations across 40 locales • Online & Offline',
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.textSecondary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded,
                        color: colors.textSecondary, size: 18),
                    tooltip: 'Close',
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Segmented Tab Bar
              Container(
                decoration: BoxDecoration(
                  color: colors.panel,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.borderLight),
                ),
                padding: const EdgeInsets.all(3),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _selectedTabIndex = 0),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: _selectedTabIndex == 0
                                ? colors.card
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                            boxShadow: _selectedTabIndex == 0
                                ? [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.1),
                                      blurRadius: 2,
                                    )
                                  ]
                                : null,
                          ),
                          child: Center(
                            child: Text(
                              'Installed (${versions.length})',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: _selectedTabIndex == 0
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: _selectedTabIndex == 0
                                    ? colors.textPrimary
                                    : colors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _selectedTabIndex = 1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: _selectedTabIndex == 1
                                ? colors.card
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                            boxShadow: _selectedTabIndex == 1
                                ? [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.1),
                                      blurRadius: 2,
                                    )
                                  ]
                                : null,
                          ),
                          child: Center(
                            child: Text(
                              'Explore Catalog (${catalog.length})',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: _selectedTabIndex == 1
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: _selectedTabIndex == 1
                                    ? colors.textPrimary
                                    : colors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Tab 1: Installed Translations
              if (_selectedTabIndex == 0) ...[
                Expanded(
                  child: versions.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.menu_book_rounded,
                                size: 40,
                                color: colors.textSecondary.withValues(alpha: 0.5),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'No Bible translations installed yet',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: colors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Pin translations from the catalog for offline projection, or import a custom .json file below.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 14),
                              ElevatedButton.icon(
                                onPressed: () =>
                                    setState(() => _selectedTabIndex = 1),
                                icon: const Icon(Icons.explore_rounded, size: 15),
                                label: Text(
                                  'Explore Catalog (${catalog.length})',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: colors.lime,
                                  foregroundColor: Colors.black,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          itemCount: versions.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 6),
                          itemBuilder: (context, idx) {
                      final v = versions[idx];
                      final isActive = v.id.toLowerCase() == activeId?.toLowerCase();

                      return Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: isActive
                              ? colors.lime.withValues(alpha: 0.08)
                              : colors.panel,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isActive ? colors.lime : colors.borderLight,
                            width: isActive ? 1.5 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: isActive ? colors.lime : colors.card,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                v.abbreviation,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: isActive
                                      ? Colors.black
                                      : colors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    v.name,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: colors.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    '${v.languageName} • ${v.copyright} • ${v.totalVerses} verses',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: colors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (isActive)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: colors.lime.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  'ACTIVE',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                    color: colors.lime,
                                  ),
                                ),
                              )
                            else
                              TextButton(
                                onPressed: () {
                                  widget.bibleService.setActiveVersion(v.id);
                                  setState(() {});
                                },
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  minimumSize: Size.zero,
                                ),
                                child: const Text('Set Active',
                                    style: TextStyle(fontSize: 11)),
                              ),
                            if (!isActive && versions.length > 1) ...[
                              const SizedBox(width: 4),
                              IconButton(
                                onPressed: () async {
                                  await widget.bibleService
                                      .unpinVersionOffline(v.id);
                                  setState(() {});
                                },
                                icon: Icon(Icons.delete_outline_rounded,
                                    size: 16, color: colors.textSecondary),
                                tooltip: 'Delete translation',
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],

              // Tab 2: Catalog Translations
              if (_selectedTabIndex == 1) ...[
                // Search and Filter Bar
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _catalogSearchController,
                        onChanged: (_) => setState(() {}),
                        style: TextStyle(
                            fontSize: 12, color: colors.textPrimary),
                        decoration: InputDecoration(
                          hintText: 'Search 114 versions (KJV, NIV, French...)',
                          hintStyle: TextStyle(
                              fontSize: 11, color: colors.textSecondary),
                          prefixIcon: Icon(Icons.search_rounded,
                              size: 16, color: colors.textSecondary),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 8),
                          filled: true,
                          fillColor: colors.panel,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                            borderSide: BorderSide(color: colors.borderLight),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: colors.panel,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: colors.borderLight),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _selectedLocale,
                          isDense: true,
                          style: TextStyle(
                              fontSize: 11, color: colors.textPrimary),
                          dropdownColor: colors.card,
                          items: locales
                              .map(
                                (loc) => DropdownMenuItem(
                                  value: loc,
                                  child: Text(
                                    loc == 'all'
                                        ? 'All Locales (${locales.length - 1})'
                                        : loc.toUpperCase(),
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => _selectedLocale = val);
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                Expanded(
                  child: ListView.separated(
                    itemCount: filteredCatalog.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, idx) {
                      final meta = filteredCatalog[idx];
                      final isBusy = _busyVersionId == meta.id;
                      final isInstalled = versions.any((v) =>
                          v.id.toLowerCase() == meta.id.toLowerCase() ||
                          v.abbreviation.toLowerCase() ==
                              meta.abbreviation.toLowerCase());
                      final isActive =
                          meta.id.toLowerCase() == activeId?.toLowerCase();

                      return Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: colors.panel,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: colors.borderLight),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: colors.card,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                meta.abbreviation,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: colors.lime,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    meta.name,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: colors.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    '${meta.languageName} (${meta.language.toUpperCase()}) • ${(meta.fileSize / 1024 / 1024).toStringAsFixed(1)} MB • ${meta.verseCount} verses',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: colors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (isBusy) ...[
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                            ] else if (isActive) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: colors.lime.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  'ACTIVE',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    color: colors.lime,
                                  ),
                                ),
                              ),
                            ] else ...[
                              if (isInstalled)
                                TextButton(
                                  onPressed: () => _activateVersion(meta.id),
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    minimumSize: Size.zero,
                                  ),
                                  child: const Text('Set Active',
                                      style: TextStyle(fontSize: 11)),
                                )
                              else ...[
                                ElevatedButton.icon(
                                  onPressed: () => _pinVersion(meta),
                                  icon: const Icon(Icons.download_rounded,
                                      size: 14),
                                  label: const Text('Pin Offline',
                                      style: TextStyle(fontSize: 10.5)),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: colors.lime,
                                    foregroundColor: Colors.black,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    minimumSize: Size.zero,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                TextButton(
                                  onPressed: () => _activateVersion(meta.id),
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 4),
                                    minimumSize: Size.zero,
                                  ),
                                  child: const Text('Load',
                                      style: TextStyle(fontSize: 10.5)),
                                ),
                              ],
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],

              const SizedBox(height: 10),
              Divider(height: 1, color: colors.borderLight),
              const SizedBox(height: 10),

              // Import Section
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _importPathController,
                      style: TextStyle(fontSize: 11.5, color: colors.textPrimary),
                      decoration: InputDecoration(
                        hintText: 'Import custom .json file path...',
                        hintStyle: TextStyle(
                            fontSize: 11, color: colors.textSecondary),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        filled: true,
                        fillColor: colors.panel,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(6),
                          borderSide: BorderSide(color: colors.borderLight),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: _isImporting ? null : _importFile,
                    icon: _isImporting
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.file_upload_outlined, size: 14),
                    label: const Text('Import', style: TextStyle(fontSize: 11)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.lime,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                    ),
                  ),
                ],
              ),

              if (_statusMessage != null) ...[
                const SizedBox(height: 6),
                Text(
                  _statusMessage!,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _isError ? Colors.redAccent : colors.lime,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

