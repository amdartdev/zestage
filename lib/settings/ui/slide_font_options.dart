import 'package:material_ui/material_ui.dart';

import '../../core/fonts/font_manager.dart';

String resolveSlideFontFamily(String current) {
  final available = FontManager().availableFonts;
  final match = available.where(
    (f) => f.family.toLowerCase() == current.toLowerCase(),
  );
  if (match.isNotEmpty) return match.first.family;
  return current;
}

List<DropdownMenuItem<String>> buildSlideFontItems(
  String current, {
  double? itemWidth,
}) {
  final available = FontManager().availableFonts;
  final items = available.map((f) {
    return DropdownMenuItem<String>(
      value: f.family,
      child: SizedBox(
        width: itemWidth,
        child: Text(
          f.displayName,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontFamily: f.family),
        ),
      ),
    );
  }).toList();

  if (!available.any((f) => f.family.toLowerCase() == current.toLowerCase())) {
    items.insert(
      0,
      DropdownMenuItem<String>(
        value: current,
        child: SizedBox(
          width: itemWidth,
          child: Text(current, overflow: TextOverflow.ellipsis),
        ),
      ),
    );
  }
  return items;
}
