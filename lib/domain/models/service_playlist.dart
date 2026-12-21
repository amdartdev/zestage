import 'bible_models.dart';
import 'song_models.dart';

import 'package:flutter/foundation.dart';

import '../../settings/models/app_settings.dart';
import 'presentation_deck.dart';
import 'projection_slide.dart';

/// An individual item in the live Sunday Service Order / Playlist.
class PlaylistItem {
  final String id;
  final SlideCategory category;
  final String title;
  final String subtitle;
  final List<ProjectionSlide> slides;
  final String? presentationDeckId;
  final int? songDbId;

  PlaylistItem({
    required this.id,
    required this.category,
    required this.title,
    required this.subtitle,
    required this.slides,
    this.presentationDeckId,
    this.songDbId,
  });

  static int _sectionDividerCounter = 0;

  factory PlaylistItem.fromSong(
    SongItem song, {
    String songFooterFormat = AppSettings.songFooterTitleOnly,
  }) => PlaylistItem(
    id: 'song_${song.id}_${DateTime.now().microsecondsSinceEpoch}',
    category: SlideCategory.song,
    title: song.title,
    subtitle: song.author,
    songDbId: song.dbId ?? int.tryParse(song.id),
    slides: [
      for (var i = 0; i < song.verses.length; i++)
        () {
          final verse = song.verses[i];
          final stanzaLabel = verse.label.trim().isNotEmpty
              ? verse.label.trim()
              : SongVerseItem.labelForTag(
                  verse.tag.trim().isNotEmpty ? verse.tag : 'V${i + 1}',
                );
          return ProjectionSlide(
            id: '${song.id}_${verse.id}',
            category: SlideCategory.song,
            header: stanzaLabel,
            body: verse.rawLyrics,
            footer: AppSettings.formatSongFooter(
              song.title,
              song.author,
              songFooterFormat,
            ),
            stanzaTag: stanzaLabel,
          );
        }(),
    ],
  );

  factory PlaylistItem.fromVerse(BibleVerseItem verse) => PlaylistItem(
    id: 'verse_${verse.id}_${DateTime.now().microsecondsSinceEpoch}',
    category: SlideCategory.bible,
    title: verse.fullHeader,
    subtitle: verse.translationAbbrev,
    slides: [
      ProjectionSlide(
        id: verse.id,
        category: SlideCategory.bible,
        header: verse.reference,
        body: verse.text,
        footer: verse.translationAbbrev,
        verseNumber: verse.verse,
      ),
    ],
  );

  /// Creates a multi-slide scripture cue in the supplied verse order.
  factory PlaylistItem.fromVerses(
    List<BibleVerseItem> verses, {
    String? label,
  }) {
    final first = verses.first;
    final last = verses.last;
    final title =
        label ??
        (verses.length == 1
            ? first.reference
            : first.bookNumber == last.bookNumber &&
                  first.chapter == last.chapter
            ? '${first.reference}-${last.verse}'
            : '${first.reference} - ${last.reference}');
    final translation = first.translationAbbrev;
    final id = 'pl_scripture_${DateTime.now().microsecondsSinceEpoch}';
    return PlaylistItem(
      id: id,
      category: SlideCategory.bible,
      title: '$title ($translation)',
      subtitle:
          '$translation • ${verses.length} ${verses.length == 1 ? "verse" : "verses"}',
      slides: [
        for (final verse in verses)
          ProjectionSlide(
            id: '${id}_${verse.id}',
            category: SlideCategory.bible,
            header: verse.fullHeader,
            body: verse.text,
            footer: verse.translationAbbrev,
            verseNumber: verse.verse,
          ),
      ],
    );
  }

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

  /// Factory constructor to create a playlist item from a [PresentationDeck].
  factory PlaylistItem.fromPresentationDeck(PresentationDeck deck) {
    return PlaylistItem(
      id: 'pl_${deck.id}',
      category: SlideCategory.presentation,
      title: deck.title,
      subtitle: deck.speaker.isNotEmpty
          ? '${deck.speaker} • ${deck.slides.length} slides'
          : '${deck.slides.length} slides',
      slides: deck.slides,
      presentationDeckId: deck.id,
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
    String? presentationDeckId,
    int? songDbId,
  }) {
    return PlaylistItem(
      id: id ?? this.id,
      category: category ?? this.category,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      slides: slides ?? this.slides,
      presentationDeckId: presentationDeckId ?? this.presentationDeckId,
      songDbId: songDbId ?? this.songDbId,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'category': category.name,
    'title': title,
    'subtitle': subtitle,
    'slides': slides.map((s) => s.toJson()).toList(),
    if (presentationDeckId != null) 'presentationDeckId': presentationDeckId,
    if (songDbId != null) 'songDbId': songDbId,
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
      presentationDeckId: json['presentationDeckId'] as String?,
      songDbId: (json['songDbId'] as num?)?.toInt(),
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
        _items[itemIndex] = item.copyWith(slides: newSlides);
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

  /// Advances to the next progressive step, next slide, or next playlist item.
  ProjectionSlide? advanceNext() {
    final item = currentItem;
    if (item == null) return null;

    final current = currentSlide;
    if (current != null &&
        (current.isProgressiveReveal || current.visibleStep > 0) &&
        current.hasBullets &&
        current.visibleStep < current.totalSteps) {
      final updated = current.copyWith(visibleStep: current.visibleStep + 1);
      updateSlide(_currentItemIndex, _currentSlideIndex, updated);
      return currentSlide;
    }

    if (_currentSlideIndex + 1 < item.slides.length) {
      _currentSlideIndex++;
      final next = currentSlide;
      if (next != null &&
          next.hasBullets &&
          next.isProgressiveReveal &&
          next.visibleStep == 0) {
        updateSlide(
          _currentItemIndex,
          _currentSlideIndex,
          next.copyWith(visibleStep: 1),
        );
      }
      notifyListeners();
      return currentSlide;
    } else if (_currentItemIndex + 1 < _items.length) {
      _currentItemIndex++;
      _currentSlideIndex = 0;
      final next = currentSlide;
      if (next != null &&
          next.hasBullets &&
          next.isProgressiveReveal &&
          next.visibleStep == 0) {
        updateSlide(
          _currentItemIndex,
          _currentSlideIndex,
          next.copyWith(visibleStep: 1),
        );
      }
      notifyListeners();
      return currentSlide;
    }
    return null;
  }

  /// Goes back to previous progressive step, previous slide, or previous playlist item.
  ProjectionSlide? advancePrevious() {
    final item = currentItem;
    if (item == null) return null;

    final current = currentSlide;
    if (current != null &&
        (current.isProgressiveReveal || current.visibleStep > 0) &&
        current.hasBullets &&
        current.visibleStep > 1) {
      final updated = current.copyWith(visibleStep: current.visibleStep - 1);
      updateSlide(_currentItemIndex, _currentSlideIndex, updated);
      return currentSlide;
    }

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
