import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../data/database/bible_service.dart';
import '../../../data/services/service_plan_asset_verifier.dart';

/// Resolution outcome when prompting the user regarding missing Bible translations.
enum MissingTranslationResolution {
  downloadInstalled,
  loadAnyway,
  cancel,
}

/// Modal dialog prompting the user when a service plan references Bible translations
/// not currently installed on the local system.
class MissingTranslationsDialog extends StatefulWidget {
  final List<MissingTranslation> missing;
  final BibleService bibleService;

  const MissingTranslationsDialog({
    super.key,
    required this.missing,
    required this.bibleService,
  });

  /// Displays the missing translations modal prompt and returns the user's resolution.
  static Future<MissingTranslationResolution> show({
    required BuildContext context,
    required List<MissingTranslation> missing,
    required BibleService bibleService,
  }) async {
    final result = await showDialog<MissingTranslationResolution>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => MissingTranslationsDialog(
        missing: missing,
        bibleService: bibleService,
      ),
    );
    return result ?? MissingTranslationResolution.cancel;
  }

  @override
  State<MissingTranslationsDialog> createState() =>
      _MissingTranslationsDialogState();
}

class _MissingTranslationsDialogState extends State<MissingTranslationsDialog> {
  bool _isDownloading = false;
  String _downloadStatus = '';

  Future<void> _handleDownloadAll() async {
    setState(() {
      _isDownloading = true;
      _downloadStatus = 'Preparing downloads...';
    });

    try {
      for (int i = 0; i < widget.missing.length; i++) {
        final item = widget.missing[i];
        final idOrCode = item.metadata?.id ?? item.code;
        setState(() {
          _downloadStatus =
              'Downloading ${item.displayName} (${i + 1}/${widget.missing.length})...';
        });
        await widget.bibleService.pinVersionOffline(idOrCode);
      }

      if (mounted) {
        Navigator.of(context).pop(MissingTranslationResolution.downloadInstalled);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Download failed: $e. Loading plan with warnings.'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
        Navigator.of(context).pop(MissingTranslationResolution.loadAnyway);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    const warningAmber = Color(0xFFF59E0B);

    return Dialog(
      backgroundColor: colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.borderLight),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 600),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: warningAmber.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: warningAmber.withValues(alpha: 0.4),
                      ),
                    ),
                    child: const Icon(
                      Icons.warning_amber_rounded,
                      color: warningAmber,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Missing Bible Translations',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'This service plan references ${widget.missing.length} Bible translation${widget.missing.length > 1 ? 's' : ''} not currently installed on this computer.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: colors.textSecondary,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // List of Missing Translations
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: widget.missing.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final item = widget.missing[index];
                    final meta = item.metadata;
                    final lang = meta?.languageName ?? 'Unknown language';
                    final affectedCount = item.affectedItemIndices.length;

                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.subPanel,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: colors.borderLight),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.menu_book_rounded,
                            size: 18,
                            color: colors.textSecondary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        item.displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: colors.textPrimary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.card,
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(
                                          color: colors.borderLight,
                                        ),
                                      ),
                                      child: Text(
                                        item.abbreviation,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.bold,
                                          color: colors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '$lang • Used in $affectedCount service item${affectedCount > 1 ? 's' : ''}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: colors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: warningAmber.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'Not Downloaded',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: warningAmber,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),

              if (_isDownloading) ...[
                Row(
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _downloadStatus,
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],

              // Actions Footer
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton(
                      onPressed: _isDownloading
                          ? null
                          : () => Navigator.of(context).pop(
                                MissingTranslationResolution.cancel,
                              ),
                      child: Text(
                        'Cancel',
                        style: TextStyle(color: colors.textSecondary),
                      ),
                    ),
                    OutlinedButton(
                      onPressed: _isDownloading
                          ? null
                          : () => Navigator.of(context).pop(
                                MissingTranslationResolution.loadAnyway,
                              ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.textPrimary,
                        side: BorderSide(color: colors.borderLight),
                      ),
                      child: const Text('Load Anyway'),
                    ),
                    ElevatedButton(
                      onPressed: _isDownloading ? null : _handleDownloadAll,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.lime,
                        foregroundColor: colors.limeDark,
                      ),
                      child: const Text(
                        'Download & Install',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
