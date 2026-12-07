import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/service_playlist.dart';
import 'package:zestage/domain/models/verse_annotation.dart';

ProjectionSlide fixtureScriptureSlide({
  String id = 'scripture-1',
  String ref = 'John 3:16',
  String body =
      'For God so loved the world, that he gave his only begotten Son.',
  String translation = 'KJV',
  List<VerseAnnotation> annotations = const [],
}) {
  return ProjectionSlide(
    id: id,
    category: SlideCategory.bible,
    header: ref,
    body: body,
    footer: translation,
    background: BackgroundSpec.royalSanctuary,
    annotations: annotations,
  );
}

ProjectionSlide fixtureSongSlide({
  String id = 'song-1',
  String title = 'Amazing Grace',
  String bodyWithChords = '[G]Amazing [D/F#]grace how [Em]sweet the [C]sound',
  String footer = 'CCLI #22025 · Key G',
}) {
  return ProjectionSlide(
    id: id,
    category: SlideCategory.song,
    header: title,
    body: bodyWithChords,
    footer: footer,
    background: BackgroundSpec.royalSanctuary,
  );
}

ProjectionSlide fixtureDeckSlide({
  String id = 'deck-1',
  String header = 'Sermon Outline',
  String body = '1. Faith\n2. Hope\n3. Love',
  String footer = 'Slide 1 of 3',
  String speakerNotes = 'Pause before reading point 3.',
}) {
  return ProjectionSlide(
    id: id,
    category: SlideCategory.custom,
    header: header,
    body: body,
    footer: footer,
    speakerNotes: speakerNotes,
    background: BackgroundSpec.royalSanctuary,
  );
}

VerseAnnotation fixtureAnnotation({
  String id = 'ann-1',
  int startOffset = 0,
  int endOffset = 12,
  Set<EmphasisType> types = const {EmphasisType.markerHighlight},
  DateTime? createdAt,
}) {
  return VerseAnnotation(
    id: id,
    startOffset: startOffset,
    endOffset: endOffset,
    types: types,
    createdAt: createdAt ?? DateTime(2026, 12, 2, 10, 30),
  );
}

ServicePlaylist fixtureServicePlaylist({
  bool includeBible = true,
  bool includeSong = true,
  bool includeDeck = true,
}) {
  final playlist = ServicePlaylist();
  if (includeBible) {
    playlist.addItem(
      PlaylistItem(
        id: 'plan-bible',
        category: SlideCategory.bible,
        title: 'John 3:16',
        subtitle: 'KJV',
        slides: [fixtureScriptureSlide()],
      ),
    );
  }
  if (includeSong) {
    playlist.addItem(
      PlaylistItem(
        id: 'plan-song',
        category: SlideCategory.song,
        title: 'Amazing Grace',
        subtitle: 'Key G',
        slides: [fixtureSongSlide()],
      ),
    );
  }
  if (includeDeck) {
    playlist.addItem(
      PlaylistItem(
        id: 'plan-deck',
        category: SlideCategory.custom,
        title: 'Sermon Outline',
        subtitle: '1 slide',
        slides: [fixtureDeckSlide()],
      ),
    );
  }
  return playlist;
}
