import 'dart:io';
import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/bible_service.dart';

/// Modal dialog for managing installed Bible translations, importing physical
/// JSON translations, and managing the local database catalog.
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
  bool _isImporting = false;
  String? _statusMessage;
  bool _isError = false;

  @override
  void dispose() {
    _importPathController.dispose();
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

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final versions = widget.bibleService.installedVersions;
    final activeId = widget.bibleService.activeVersion?.id;

    return Dialog(
      backgroundColor: colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.borderLight),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 600),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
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
                      Column(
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
                            'Manage physical translations & local catalog',
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded,
                        color: colors.textSecondary, size: 18),
                    tooltip: 'Close',
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Divider(height: 1, color: colors.borderLight),
              const SizedBox(height: 12),

              // Installed Translations List
              Text(
                'INSTALLED TRANSLATIONS (${versions.length})',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),

              Expanded(
                child: ListView.separated(
                  itemCount: versions.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, idx) {
                    final v = versions[idx];
                    final isActive = v.id == activeId;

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
                                    .deleteBibleVersion(v.id);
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

              const SizedBox(height: 12),
              Divider(height: 1, color: colors.borderLight),
              const SizedBox(height: 12),

              // Import Section
              Text(
                'IMPORT PHYSICAL BIBLE FILE (.JSON)',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),

              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _importPathController,
                      style: TextStyle(fontSize: 12, color: colors.textPrimary),
                      decoration: InputDecoration(
                        hintText: 'Enter absolute file path (e.g. C:/bibles/asv.json)',
                        hintStyle: TextStyle(
                            fontSize: 11, color: colors.textSecondary),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 10),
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
                        : const Icon(Icons.file_upload_outlined, size: 16),
                    label: const Text('Import', style: TextStyle(fontSize: 12)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.lime,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                    ),
                  ),
                ],
              ),

              if (_statusMessage != null) ...[
                const SizedBox(height: 8),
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
