import 'package:material_ui/material_ui.dart';
import '../../../core/theme/studio_theme.dart';

/// Modal dialog for choosing custom colors for procedural shader stops.
///
/// Provides curated worship stage lighting presets, RGB channel sliders,
/// and hex code input for no-code customization.
class ShaderColorPickerDialog extends StatefulWidget {
  final Color initialColor;
  final String title;

  const ShaderColorPickerDialog({
    super.key,
    required this.initialColor,
    this.title = 'Select Color',
  });

  static Future<Color?> show({
    required BuildContext context,
    required Color initialColor,
    String title = 'Select Color',
  }) {
    return showDialog<Color>(
      context: context,
      builder: (context) => ShaderColorPickerDialog(
        initialColor: initialColor,
        title: title,
      ),
    );
  }

  @override
  State<ShaderColorPickerDialog> createState() => _ShaderColorPickerDialogState();
}

class _ShaderColorPickerDialogState extends State<ShaderColorPickerDialog> {
  late Color _currentColor;
  late TextEditingController _hexController;

  static const List<Color> _curatedBases = [
    Color(0xFF020B14),
    Color(0xFF070B12),
    Color(0xFF0B0F19),
    Color(0xFF020C1B),
    Color(0xFF180A04),
    Color(0xFF1A0B2E),
    Color(0xFF0D1117),
    Color(0xFF000000),
  ];

  static const List<Color> _curatedAmbients = [
    Color(0xFF0A2540),
    Color(0xFF1E1B4B),
    Color(0xFF1E293B),
    Color(0xFF381507),
    Color(0xFF064E3B),
    Color(0xFF3B0764),
    Color(0xFF1F2937),
    Color(0xFF334155),
  ];

  static const List<Color> _curatedAccents = [
    Color(0xFF00D4B2),
    Color(0xFF38BDF8),
    Color(0xFFFBBF24),
    Color(0xFFF59E0B),
    Color(0xFFA78BFA),
    Color(0xFFF43F5E),
    Color(0xFF10B981),
    Color(0xFFFFFFFF),
  ];

  @override
  void initState() {
    super.initState();
    _currentColor = widget.initialColor;
    _hexController = TextEditingController(text: _formatHex(_currentColor));
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  String _formatHex(Color color) {
    return (color.toARGB32() & 0x00FFFFFF)
        .toRadixString(16)
        .padLeft(6, '0')
        .toUpperCase();
  }

  void _updateColor(Color newColor) {
    setState(() {
      _currentColor = newColor;
      _hexController.text = _formatHex(newColor);
    });
  }

  void _onHexSubmitted(String val) {
    final cleaned = val.replaceAll('#', '').trim();
    if (cleaned.length == 6) {
      final parsed = int.tryParse(cleaned, radix: 16);
      if (parsed != null) {
        setState(() {
          _currentColor = Color(0xFF000000 | parsed);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    final r = ((_currentColor.toARGB32() >> 16) & 0xFF).toDouble();
    final g = ((_currentColor.toARGB32() >> 8) & 0xFF).toDouble();
    final b = (_currentColor.toARGB32() & 0xFF).toDouble();

    return Dialog(
      backgroundColor: colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.borderLight),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: _currentColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white38, width: 1.5),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        widget.title.toUpperCase(),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.0,
                          color: colors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, size: 18, color: colors.textSecondary),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Swatches: Bases
              _buildSwatchSection('SANCTUARY BASES', _curatedBases, colors),
              const SizedBox(height: 12),

              // Swatches: Ambient
              _buildSwatchSection('AMBIENT MIDS', _curatedAmbients, colors),
              const SizedBox(height: 12),

              // Swatches: Accents
              _buildSwatchSection('RADIANT ACCENTS', _curatedAccents, colors),
              const SizedBox(height: 16),

              const Divider(height: 1, color: Colors.white10),
              const SizedBox(height: 14),

              // RGB Channel Sliders
              _buildRgbSlider('R', r, const Color(0xFFEF4444), (val) {
                _updateColor(Color.fromARGB(255, val.round(), g.round(), b.round()));
              }, colors),
              _buildRgbSlider('G', g, const Color(0xFF10B981), (val) {
                _updateColor(Color.fromARGB(255, r.round(), val.round(), b.round()));
              }, colors),
              _buildRgbSlider('B', b, const Color(0xFF3B82F6), (val) {
                _updateColor(Color.fromARGB(255, r.round(), g.round(), val.round()));
              }, colors),

              const SizedBox(height: 10),

              // Hex Code Input
              Row(
                children: [
                  Text(
                    'HEX #',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'monospace',
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _hexController,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(6),
                          borderSide: BorderSide(color: colors.borderLight),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(6),
                          borderSide: BorderSide(color: colors.borderLight),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(6),
                          borderSide: BorderSide(color: colors.lime),
                        ),
                      ),
                      onSubmitted: _onHexSubmitted,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // Actions
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text('Cancel', style: TextStyle(color: colors.textSecondary)),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(_currentColor),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.lime,
                      foregroundColor: colors.limeDark,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    ),
                    child: const Text('Apply Color', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSwatchSection(String label, List<Color> swatchList, StudioPalette colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: swatchList.map((c) {
            final isSelected = c.toARGB32() == _currentColor.toARGB32();
            return InkWell(
              onTap: () => _updateColor(c),
              borderRadius: BorderRadius.circular(6),
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isSelected ? colors.lime : Colors.white24,
                    width: isSelected ? 2.0 : 1.0,
                  ),
                ),
                child: isSelected
                    ? Icon(Icons.check, size: 14, color: c.computeLuminance() > 0.5 ? Colors.black : Colors.white)
                    : null,
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildRgbSlider(
    String label,
    double value,
    Color activeColor,
    ValueChanged<double> onChanged,
    StudioPalette colors,
  ) {
    return Row(
      children: [
        SizedBox(
          width: 16,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: activeColor,
            ),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderThemeData(
              activeTrackColor: activeColor,
              inactiveTrackColor: colors.borderLight,
              thumbColor: activeColor,
              trackHeight: 2.5,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
            ),
            child: Slider(
              value: value,
              min: 0,
              max: 255,
              onChanged: onChanged,
            ),
          ),
        ),
        SizedBox(
          width: 28,
          child: Text(
            value.round().toString(),
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 10,
              fontFamily: 'monospace',
              color: colors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

