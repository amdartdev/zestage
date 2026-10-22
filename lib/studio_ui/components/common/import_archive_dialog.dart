import 'dart:io';
import 'package:flutter/material.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/bible_service.dart';
import '../../../data/importers/vpc_importer.dart';

/// Modal dialog for browsing and importing legacy VideoPsalm (.vpc) archives.
class ImportArchiveDialog extends StatefulWidget {
  final LibraryRepository repository;
  final BibleService bibleService;
  final VoidCallback onImportSuccess;

  const ImportArchiveDialog({
    super.key,
    required this.repository,
    required this.bibleService,
    required this.onImportSuccess,
  });

  static Future<void> show({
    required BuildContext context,
    required LibraryRepository repository,
    required BibleService bibleService,
    required VoidCallback onImportSuccess,
  }) {
    return showDialog(
      context: context,
      builder: (ctx) => ImportArchiveDialog(
        repository: repository,
        bibleService: bibleService,
        onImportSuccess: onImportSuccess,
      ),
    );
  }

  @override
  State<ImportArchiveDialog> createState() => _ImportArchiveDialogState();
}

class _ImportArchiveDialogState extends State<ImportArchiveDialog> {
  final TextEditingController _pathController = TextEditingController();
  bool _isImporting = false;

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  Future<void> _handleImport() async {
    final path = _pathController.text.trim();
    if (path.isEmpty) return;

    final file = File(path);
    if (!file.existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('File not found: $path'),
          backgroundColor: StudioColors.emergencyRed,
        ),
      );
      return;
    }

    setState(() => _isImporting = true);

    try {
      final result = await VpcImporter.importFile(
        file: file,
        database: widget.repository.database,
        bibleService: widget.bibleService,
      );

      if (mounted) {
        Navigator.of(context).pop();
        widget.onImportSuccess();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Successfully imported "${result.title}" (${result.itemCount} items)',
            ),
            backgroundColor: StudioColors.deepGreen,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isImporting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Import failed: $e'),
            backgroundColor: StudioColors.emergencyRed,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: StudioColors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: StudioColors.borderLight),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: StudioColors.deepGreen,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.file_upload_outlined,
              color: StudioColors.lime,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          const Text(
            'Import VideoPsalm .vpc Archive',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: StudioColors.textPrimary,
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Select a legacy .vpc songbook package or VideoPsalm uncompressed JSON file to import into the Zestage SQLite library:',
            style: TextStyle(
              fontSize: 12.5,
              color: StudioColors.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _pathController,
            enabled: !_isImporting,
            style: const TextStyle(
              fontSize: 13,
              color: StudioColors.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: 'C:\\Path\\To\\Songbook.vpc',
              hintStyle: const TextStyle(
                color: StudioColors.textMuted,
                fontSize: 12,
              ),
              filled: true,
              fillColor: StudioColors.card,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: StudioColors.borderLight),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: StudioColors.lime),
              ),
            ),
          ),
          if (_isImporting) ...[
            const SizedBox(height: 14),
            const Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: StudioColors.lime,
                  ),
                ),
                SizedBox(width: 10),
                Text(
                  'Importing package into SQLite...',
                  style: TextStyle(fontSize: 12, color: StudioColors.textSecondary),
                ),
              ],
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isImporting ? null : () => Navigator.of(context).pop(),
          child: const Text(
            'Cancel',
            style: TextStyle(color: StudioColors.textSecondary),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: StudioColors.lime,
            foregroundColor: StudioColors.limeDark,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          onPressed: _isImporting ? null : _handleImport,
          child: const Text(
            'Import Now',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}
