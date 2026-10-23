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
    final palette = StudioPalette.of(context);
    if (!file.existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('File not found: $path'),
          backgroundColor: palette.emergencyRed,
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
            backgroundColor: palette.deepGreen,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isImporting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Import failed: $e'),
            backgroundColor: palette.emergencyRed,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    return AlertDialog(
      backgroundColor: colors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.borderLight),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: colors.deepGreen,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              Icons.file_upload_outlined,
              color: colors.lime,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            'Import VideoPsalm .vpc Archive',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: colors.textPrimary,
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Select a legacy .vpc songbook package or VideoPsalm uncompressed JSON file to import into the Zestage SQLite library:',
            style: TextStyle(
              fontSize: 12.5,
              color: colors.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _pathController,
            enabled: !_isImporting,
            style: TextStyle(
              fontSize: 13,
              color: colors.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: 'C:\\Path\\To\\Songbook.vpc',
              hintStyle: TextStyle(
                color: colors.textMuted,
                fontSize: 12,
              ),
              filled: true,
              fillColor: colors.card,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: colors.borderLight),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: colors.lime),
              ),
            ),
          ),
          if (_isImporting) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.lime,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Importing package into SQLite...',
                  style: TextStyle(fontSize: 12, color: colors.textSecondary),
                ),
              ],
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isImporting ? null : () => Navigator.of(context).pop(),
          child: Text(
            'Cancel',
            style: TextStyle(color: colors.textSecondary),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: colors.lime,
            foregroundColor: colors.limeDark,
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
