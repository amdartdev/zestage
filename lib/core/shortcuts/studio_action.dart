import 'package:material_ui/material_ui.dart';

/// Categorization for studio keybindings in the settings editor.
enum StudioActionCategory {
  navigation,
  playback,
  formatting,
  broadcast,
  workspace,
}

extension StudioActionCategoryExtension on StudioActionCategory {
  String get label {
    switch (this) {
      case StudioActionCategory.navigation:
        return 'Slide Navigation';
      case StudioActionCategory.playback:
        return 'Panic & Playback Overrides';
      case StudioActionCategory.formatting:
        return 'Live Formatting & Emphasis';
      case StudioActionCategory.broadcast:
        return 'Broadcast & Outputs';
      case StudioActionCategory.workspace:
        return 'Workspace & System';
    }
  }

  IconData get icon {
    switch (this) {
      case StudioActionCategory.navigation:
        return Icons.navigation_rounded;
      case StudioActionCategory.playback:
        return Icons.emergency_rounded;
      case StudioActionCategory.formatting:
        return Icons.format_paint_rounded;
      case StudioActionCategory.broadcast:
        return Icons.cell_tower_rounded;
      case StudioActionCategory.workspace:
        return Icons.dashboard_customize_rounded;
    }
  }
}

/// Strongly-typed actions executable across the Zestage Studio.
enum StudioAction {
  // --- Slide Navigation ---
  nextSlide,
  previousSlide,
  nextItem,
  previousItem,
  firstSlide,
  lastSlide,

  // --- Panic & Playback Overrides ---
  blackout,
  clearText,
  freeze,
  logo,

  // --- Live Formatting & Highlighting ---
  bold,
  italic,
  underline,
  highlightColor1,
  highlightColor2,
  highlightColor3,
  highlightColor4,
  pastorSpotlight,

  // --- Broadcast & Outputs ---
  toggleProjector,
  toggleNdi,
  toggleOverlay,
  presentLive,

  // --- Workspace & Management ---
  globalSearch,
  newPresentation,
  saveServicePlan,
  openSettings,
}

extension StudioActionExtension on StudioAction {
  String get id => name;

  String get label {
    switch (this) {
      case StudioAction.nextSlide:
        return 'Next Slide / Reveal';
      case StudioAction.previousSlide:
        return 'Previous Slide';
      case StudioAction.nextItem:
        return 'Next Playlist Item';
      case StudioAction.previousItem:
        return 'Previous Playlist Item';
      case StudioAction.firstSlide:
        return 'First Slide in Item';
      case StudioAction.lastSlide:
        return 'Last Slide in Item';

      case StudioAction.blackout:
        return 'Blackout (Panic Screen)';
      case StudioAction.clearText:
        return 'Clear Text / Formatting';
      case StudioAction.freeze:
        return 'Freeze Output Frame';
      case StudioAction.logo:
        return 'Show Sanctuary Logo';

      case StudioAction.bold:
        return 'Toggle Bold Formatting';
      case StudioAction.italic:
        return 'Toggle Italic Formatting';
      case StudioAction.underline:
        return 'Toggle Underline Formatting';
      case StudioAction.highlightColor1:
        return 'Highlight Color 1 (Yellow)';
      case StudioAction.highlightColor2:
        return 'Highlight Color 2 (Green)';
      case StudioAction.highlightColor3:
        return 'Highlight Color 3 (Cyan)';
      case StudioAction.highlightColor4:
        return 'Highlight Color 4 (Magenta)';
      case StudioAction.pastorSpotlight:
        return 'Pastor Spotlight (Dim Others)';

      case StudioAction.toggleProjector:
        return 'Toggle Projector Live Output';
      case StudioAction.toggleNdi:
        return 'Toggle NDI Network Stream';
      case StudioAction.toggleOverlay:
        return 'Toggle Lower-Third Overlay';
      case StudioAction.presentLive:
        return 'Present Active Slide';

      case StudioAction.globalSearch:
        return 'Universal Smart Search';
      case StudioAction.newPresentation:
        return 'New Sermon Deck / Slide';
      case StudioAction.saveServicePlan:
        return 'Save (Context-Aware)';
      case StudioAction.openSettings:
        return 'Open Studio Preferences';
    }
  }

  String get description {
    switch (this) {
      case StudioAction.nextSlide:
        return 'Advance to the next slide or reveal progressive bullet points on the active presentation.';
      case StudioAction.previousSlide:
        return 'Return to the previous slide in the active item.';
      case StudioAction.nextItem:
        return 'Advance to the next scheduled song or presentation in the service plan.';
      case StudioAction.previousItem:
        return 'Return to the previous item in the service plan.';
      case StudioAction.firstSlide:
        return 'Jump directly to the first slide of the current item.';
      case StudioAction.lastSlide:
        return 'Jump directly to the final slide of the current item.';

      case StudioAction.blackout:
        return 'Instantly black out all live presentation outputs (Projector, NDI, and Stage).';
      case StudioAction.clearText:
        return 'Clear on-screen text or active verse emphasis while keeping the background intact.';
      case StudioAction.freeze:
        return 'Freeze the active live output frame for emergency adjustments.';
      case StudioAction.logo:
        return 'Instantly switch the output to the sanctuary / church logo.';

      case StudioAction.bold:
        return 'Apply bold emphasis to the selected text or active verse span.';
      case StudioAction.italic:
        return 'Apply italic styling to the selected text.';
      case StudioAction.underline:
        return 'Apply underline emphasis to the selected text.';
      case StudioAction.highlightColor1:
        return 'Apply Yellow highlighter marker to selected words.';
      case StudioAction.highlightColor2:
        return 'Apply Green highlighter marker to selected words.';
      case StudioAction.highlightColor3:
        return 'Apply Cyan highlighter marker to selected words.';
      case StudioAction.highlightColor4:
        return 'Apply Magenta highlighter marker to selected words.';
      case StudioAction.pastorSpotlight:
        return 'Dim all unselected verse text to bring maximum visual focus to the emphasized passage.';

      case StudioAction.toggleProjector:
        return 'Start or stop secondary projector monitor projection.';
      case StudioAction.toggleNdi:
        return 'Start or stop the 60fps NDI broadcast output stream on the local network.';
      case StudioAction.toggleOverlay:
        return 'Toggle the transparent OBS Lower-Third Browser Source overlay.';
      case StudioAction.presentLive:
        return 'Push the selected slide in the preview monitor live to the outputs.';

      case StudioAction.globalSearch:
        return 'Focus the search field to find scriptures, songs, or sermon decks instantly.';
      case StudioAction.newPresentation:
        return 'Open Slide Studio to build a new sermon presentation or custom slide deck.';
      case StudioAction.saveServicePlan:
        return 'Save the active editor (deck, song, shader, or layout), or the current service plan.';
      case StudioAction.openSettings:
        return 'Open the studio preferences and hardware tuning dialog.';
    }
  }

  StudioActionCategory get category {
    switch (this) {
      case StudioAction.nextSlide:
      case StudioAction.previousSlide:
      case StudioAction.nextItem:
      case StudioAction.previousItem:
      case StudioAction.firstSlide:
      case StudioAction.lastSlide:
        return StudioActionCategory.navigation;

      case StudioAction.blackout:
      case StudioAction.clearText:
      case StudioAction.freeze:
      case StudioAction.logo:
        return StudioActionCategory.playback;

      case StudioAction.bold:
      case StudioAction.italic:
      case StudioAction.underline:
      case StudioAction.highlightColor1:
      case StudioAction.highlightColor2:
      case StudioAction.highlightColor3:
      case StudioAction.highlightColor4:
      case StudioAction.pastorSpotlight:
        return StudioActionCategory.formatting;

      case StudioAction.toggleProjector:
      case StudioAction.toggleNdi:
      case StudioAction.toggleOverlay:
      case StudioAction.presentLive:
        return StudioActionCategory.broadcast;

      case StudioAction.globalSearch:
      case StudioAction.newPresentation:
      case StudioAction.saveServicePlan:
      case StudioAction.openSettings:
        return StudioActionCategory.workspace;
    }
  }

  /// Whether this action requires modifier keys or should be suppressed when
  /// typing inside an editable text field (e.g. single-letter panic shortcuts 'B', 'C', 'F').
  bool get isSingleKeyUnguarded {
    switch (this) {
      case StudioAction.nextSlide:
      case StudioAction.previousSlide:
      case StudioAction.firstSlide:
      case StudioAction.lastSlide:
      case StudioAction.blackout:
      case StudioAction.clearText:
      case StudioAction.freeze:
      case StudioAction.logo:
      case StudioAction.highlightColor1:
      case StudioAction.highlightColor2:
      case StudioAction.highlightColor3:
      case StudioAction.highlightColor4:
      case StudioAction.pastorSpotlight:
        return true;
      default:
        return false;
    }
  }
}

