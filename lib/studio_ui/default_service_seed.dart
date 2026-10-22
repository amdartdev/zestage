import '../domain/models/projection_slide.dart';
import '../domain/models/service_playlist.dart';

/// Populates [playlist] with initial Sunday Morning worship service items
/// (Call to Worship, Worship Songs, Scripture Reading, and Sermon).
void seedDefaultPlaylist(ServicePlaylist playlist) {
  // 1. Opening Call to Worship
  playlist.addItem(
    PlaylistItem(
      id: 'item_call_to_worship',
      category: SlideCategory.custom,
      title: 'Call to Worship',
      subtitle: '1 slide',
      slides: const [
        ProjectionSlide(
          id: 'ctw_1',
          category: SlideCategory.custom,
          header: 'Welcome to Worship',
          body:
              'Grace to you and peace from God our Father\nand the Lord Jesus Christ.\nPraise the Lord with all your heart!',
          footer: 'Presiding Pastor • Order of Service',
          stanzaTag: 'WELCOME',
        ),
      ],
    ),
  );

  // 2. Great Are You Lord (4 sections)
  playlist.addItem(
    PlaylistItem(
      id: 'item_great_are_you_lord',
      category: SlideCategory.song,
      title: 'Great Are You Lord',
      subtitle: '4 slides',
      slides: const [
        ProjectionSlide(
          id: 'gayl_v1',
          category: SlideCategory.song,
          header: 'Great Are You Lord — Verse 1',
          body:
              'You give life, You are love\nYou bring light to the darkness',
          footer: 'David Leonard, Jason Ingram, Leslie Jordan • Key: G',
          stanzaTag: 'VERSE 1',
        ),
        ProjectionSlide(
          id: 'gayl_c',
          category: SlideCategory.song,
          header: 'Great Are You Lord — Chorus',
          body: "It's Your breath in our lungs\nSo we pour out our praise",
          footer: 'David Leonard, Jason Ingram, Leslie Jordan • Key: G',
          stanzaTag: 'CHORUS',
        ),
        ProjectionSlide(
          id: 'gayl_v2',
          category: SlideCategory.song,
          header: 'Great Are You Lord — Verse 2',
          body: 'You give hope, You restore\nEvery heart that is broken',
          footer: 'David Leonard, Jason Ingram, Leslie Jordan • Key: G',
          stanzaTag: 'VERSE 2',
        ),
        ProjectionSlide(
          id: 'gayl_b',
          category: SlideCategory.song,
          header: 'Great Are You Lord — Bridge',
          body:
              'And all the earth will shout Your praise\nOur hearts will cry, these bones will sing',
          footer: 'David Leonard, Jason Ingram, Leslie Jordan • Key: G',
          stanzaTag: 'BRIDGE',
        ),
      ],
    ),
  );

  // 3. Psalm 23:1-6
  playlist.addItem(
    PlaylistItem(
      id: 'item_psalm_23',
      category: SlideCategory.bible,
      title: 'Psalm 23:1–6',
      subtitle: 'ESV • 3 slides',
      slides: const [
        ProjectionSlide(
          id: 'ps23_1',
          category: SlideCategory.bible,
          header: 'Psalm 23:1-2 (ESV)',
          body:
              'The LORD is my shepherd; I shall not want.\nHe makes me lie down in green pastures.\nHe leads me beside still waters.',
          footer: 'English Standard Version • Public Domain',
          stanzaTag: 'PSALM 23:1-2',
        ),
        ProjectionSlide(
          id: 'ps23_2',
          category: SlideCategory.bible,
          header: 'Psalm 23:3-4 (ESV)',
          body:
              'He restores my soul.\nHe leads me in paths of righteousness for his name\'s sake.\nEven though I walk through the valley of the shadow of death, I will fear no evil.',
          footer: 'English Standard Version • Public Domain',
          stanzaTag: 'PSALM 23:3-4',
        ),
        ProjectionSlide(
          id: 'ps23_3',
          category: SlideCategory.bible,
          header: 'Psalm 23:5-6 (ESV)',
          body:
              'You prepare a table before me in the presence of my enemies;\nyou anoint my head with oil; my cup overflows.\nSurely goodness and mercy shall follow me all the days of my life.',
          footer: 'English Standard Version • Public Domain',
          stanzaTag: 'PSALM 23:5-6',
        ),
      ],
    ),
  );

  // 4. Goodness of God
  playlist.addItem(
    PlaylistItem(
      id: 'item_goodness_of_god',
      category: SlideCategory.song,
      title: 'Goodness of God',
      subtitle: '5 slides',
      slides: const [
        ProjectionSlide(
          id: 'gog_v1',
          category: SlideCategory.song,
          header: 'Goodness of God — Verse 1',
          body:
              'I love You, Lord\nFor Your mercy never fails me\nAll my days, I\'ve been held in Your hands',
          footer: 'Bethel Music • Key: Ab',
          stanzaTag: 'VERSE 1',
        ),
        ProjectionSlide(
          id: 'gog_c',
          category: SlideCategory.song,
          header: 'Goodness of God — Chorus',
          body:
              'All my life You have been faithful\nAll my life You have been so, so good\nWith every breath that I am able\nI will sing of the goodness of God',
          footer: 'Bethel Music • Key: Ab',
          stanzaTag: 'CHORUS',
        ),
      ],
    ),
  );

  // 5. Sermon Message
  playlist.addItem(
    PlaylistItem(
      id: 'item_sermon',
      category: SlideCategory.custom,
      title: 'Walking in His Presence',
      subtitle: 'Pastor James',
      slides: const [
        ProjectionSlide(
          id: 'sermon_1',
          category: SlideCategory.custom,
          header: 'Walking in His Presence',
          body:
              'Key Principle 1: Abiding Daily in the Secret Place\n"He who dwells in the shelter of the Most High will abide in the shadow of the Almighty."',
          footer: 'Pastor James • Morning Sermon',
          stanzaTag: 'SERMON',
        ),
      ],
    ),
  );
}
