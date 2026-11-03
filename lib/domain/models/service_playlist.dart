import 'package:flutter/foundation.dart';

import 'projection_slide.dart';

/// An individual item in the live Sunday Service Order / Playlist.
class PlaylistItem {
  final String id;
  final SlideCategory category;
  final String title;
  final String subtitle;
  final List<ProjectionSlide> slides;

  PlaylistItem({
    required this.id,
    required this.category,
    required this.title,
    required this.subtitle,
    required this.slides,
  });

  static int _sectionDividerCounter = 0;

  /// Factory constructor to create a service schedule section divider item.
  factory PlaylistItem.sectionDivider({
    required String title,
    String subtitle = '',
    String? id,
  }) {
    return PlaylistItem(
      id:
          id ??
          'section_${DateTime.now().microsecondsSinceEpoch}_${_sectionDividerCounter++}',
      category: SlideCategory.section,
      title: title,
      subtitle: subtitle,
      slides: const [],
    );
  }

  bool get isSectionDivider => category == SlideCategory.section;

  ProjectionSlide get primarySlide => slides.isNotEmpty
      ? slides.first
      : const ProjectionSlide(
          id: 'empty',
          category: SlideCategory.custom,
          header: '',
          body: '',
          footer: '',
        );

  PlaylistItem copyWith({
    String? id,
    SlideCategory? category,
    String? title,
    String? subtitle,
    List<ProjectionSlide>? slides,
  }) {
    return PlaylistItem(
      id: id ?? this.id,
      category: category ?? this.category,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      slides: slides ?? this.slides,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'category': category.name,
    'title': title,
    'subtitle': subtitle,
    'slides': slides.map((s) => s.toJson()).toList(),
  };

  factory PlaylistItem.fromJson(Map<String, dynamic> json) {
    return PlaylistItem(
      id: json['id'] as String,
      category: SlideCategory.values.firstWhere(
        (v) => v.name == json['category'],
        orElse: () => SlideCategory.custom,
      ),
      title: json['title'] as String? ?? '',
      subtitle: json['subtitle'] as String? ?? '',
      slides: (json['slides'] as List<dynamic>? ?? const [])
          .map((s) => ProjectionSlide.fromJson(s as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// Manages the live service queue, allowing operators to order songs,
/// scripture readings, announcements, and presentations for immediate cueing.
class ServicePlaylist extends ChangeNotifier {
  String _name;
  final List<PlaylistItem> _items = [];
  int _currentItemIndex = 0;
  int _currentSlideIndex = 0;

  ServicePlaylist({this._name = 'Sunday Service Order'});

  String get name => _name;
  List<PlaylistItem> get items => List.unmodifiable(_items);
  int get currentItemIndex => _currentItemIndex;
  int get currentSlideIndex => _currentSlideIndex;

  PlaylistItem? get currentItem =>
      _items.isNotEmpty && _currentItemIndex < _items.length
      ? _items[_currentItemIndex]
      : null;

  ProjectionSlide? get currentSlide {
    final item = currentItem;
    if (item == null || item.slides.isEmpty) return null;
    if (_currentSlideIndex >= item.slides.length) return item.slides.first;
    return item.slides[_currentSlideIndex];
  }

  void setName(String newName) {
    _name = newName;
    notifyListeners();
  }

  void addItem(PlaylistItem item) {
    _items.add(item);
    notifyListeners();
  }

  void insertItem(int index, PlaylistItem item) {
    _items.insert(index, item);
    notifyListeners();
  }

  void removeItem(int index) {
    if (index >= 0 && index < _items.length) {
      _items.removeAt(index);
      if (_currentItemIndex >= _items.length && _items.isNotEmpty) {
        _currentItemIndex = _items.length - 1;
        _currentSlideIndex = 0;
      }
      notifyListeners();
    }
  }

  void updateItem(int index, PlaylistItem updatedItem) {
    if (index >= 0 && index < _items.length) {
      _items[index] = updatedItem;
      notifyListeners();
    }
  }

  void updateSlide(
    int itemIndex,
    int slideIndex,
    ProjectionSlide updatedSlide,
  ) {
    if (itemIndex >= 0 && itemIndex < _items.length) {
      final item = _items[itemIndex];
      if (slideIndex >= 0 && slideIndex < item.slides.length) {
        final newSlides = List<ProjectionSlide>.from(item.slides);
        newSlides[slideIndex] = updatedSlide;
        _items[itemIndex] = PlaylistItem(
          id: item.id,
          category: item.category,
          title: item.title,
          subtitle: item.subtitle,
          slides: newSlides,
        );
        notifyListeners();
      }
    }
  }

  void reorderItem(int oldIndex, int newIndex) {
    if (oldIndex < newIndex) {
      newIndex -= 1;
    }
    final item = _items.removeAt(oldIndex);
    _items.insert(newIndex, item);
    if (_currentItemIndex == oldIndex) {
      _currentItemIndex = newIndex;
    }
    notifyListeners();
  }

  void selectItem(int itemIndex, {int slideIndex = 0}) {
    if (itemIndex >= 0 && itemIndex < _items.length) {
      _currentItemIndex = itemIndex;
      final item = _items[itemIndex];
      _currentSlideIndex = (slideIndex >= 0 && slideIndex < item.slides.length)
          ? slideIndex
          : 0;
      notifyListeners();
    }
  }

  /// Advances to the next slide or the next playlist item.
  ProjectionSlide? advanceNext() {
    final item = currentItem;
    if (item == null) return null;

    if (_currentSlideIndex + 1 < item.slides.length) {
      _currentSlideIndex++;
      notifyListeners();
      return currentSlide;
    } else if (_currentItemIndex + 1 < _items.length) {
      _currentItemIndex++;
      _currentSlideIndex = 0;
      notifyListeners();
      return currentSlide;
    }
    return null;
  }

  /// Goes back to previous slide or previous playlist item.
  ProjectionSlide? advancePrevious() {
    final item = currentItem;
    if (item == null) return null;

    if (_currentSlideIndex > 0) {
      _currentSlideIndex--;
      notifyListeners();
      return currentSlide;
    } else if (_currentItemIndex > 0) {
      _currentItemIndex--;
      final prevItem = _items[_currentItemIndex];
      _currentSlideIndex = prevItem.slides.isNotEmpty
          ? prevItem.slides.length - 1
          : 0;
      notifyListeners();
      return currentSlide;
    }
    return null;
  }

  void clear() {
    _items.clear();
    _currentItemIndex = 0;
    _currentSlideIndex = 0;
    notifyListeners();
  }

  /// Replaces the name and all items in one notification (used when loading
  /// a saved service plan).
  void replaceWith(String name, List<PlaylistItem> items) {
    _name = name;
    _items
      ..clear()
      ..addAll(items);
    _currentItemIndex = 0;
    _currentSlideIndex = 0;
    notifyListeners();
  }

  Map<String, dynamic> toJson() => {
    'name': _name,
    'items': _items.map((i) => i.toJson()).toList(),
  };

  /// Loads items from [json] into this playlist, replacing current content.
  void loadFromJson(Map<String, dynamic> json) {
    replaceWith(
      json['name'] as String? ?? _name,
      (json['items'] as List<dynamic>? ?? const [])
          .map((i) => PlaylistItem.fromJson(i as Map<String, dynamic>))
          .toList(),
    );
  }
}
