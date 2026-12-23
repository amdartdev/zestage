/// The entrypoint for the **server** environment.
///
/// The [main] method runs during static pre-rendering (`jaspr build`).
library;

import 'package:jaspr/server.dart';
import 'package:jaspr_content/components/callout.dart';
import 'package:jaspr_content/components/code_block.dart';
import 'package:jaspr_content/components/github_button.dart';
import 'package:jaspr_content/components/header.dart';
import 'package:jaspr_content/components/image.dart';
import 'package:jaspr_content/components/sidebar.dart';
import 'package:jaspr_content/components/theme_toggle.dart';
import 'package:jaspr_content/jaspr_content.dart';
import 'package:jaspr_content/theme.dart';

import 'main.server.options.dart';

void main() {
  Jaspr.initializeApp(
    options: defaultServerOptions,
  );

  runApp(
    ContentApp(
      templateEngine: MustacheTemplateEngine(),
      parsers: [
        MarkdownParser(),
      ],
      extensions: [
        HeadingAnchorsExtension(),
        TableOfContentsExtension(),
      ],
      components: [
        Callout(),
        CodeBlock(),
        Image(zoom: true),
      ],
      layouts: [
        DocsLayout(
          header: Header(
            title: 'Zestage',
            logo: '/images/logo.svg',
            items: [
              ThemeToggle(),
              GitHubButton(repo: 'amdartdev/zestage'),
            ],
          ),
          sidebar: Sidebar(
            groups: [
              SidebarGroup(
                title: 'Getting Started',
                links: [
                  SidebarLink(text: 'Welcome to Zestage', href: '/'),
                  SidebarLink(
                    text: '5-Minute Sunday Quickstart',
                    href: '/getting-started/quickstart',
                  ),
                  SidebarLink(
                    text: 'Installation & Portable Mode',
                    href: '/getting-started/installation',
                  ),
                  SidebarLink(text: 'Buy a Zestage License', href: '/license'),
                ],
              ),
              SidebarGroup(
                title: 'Core Workflows',
                links: [
                  SidebarLink(
                    text: 'Bibles & Live Emphasis',
                    href: '/guides/bibles',
                  ),
                  SidebarLink(
                    text: 'Songs, Chords & Catalog',
                    href: '/guides/songs',
                  ),
                  SidebarLink(
                    text: 'Service Plans',
                    href: '/guides/service-plans',
                  ),
                  SidebarLink(
                    text: 'Slide & Sermon Notes Studio',
                    href: '/guides/slide-studio',
                  ),
                  SidebarLink(
                    text: 'Layouts & Backgrounds',
                    href: '/guides/layouts',
                  ),
                ],
              ),
              SidebarGroup(
                title: 'Broadcast & Hardware',
                links: [
                  SidebarLink(
                    text: 'Projector & Multi-Monitor',
                    href: '/broadcast/projector',
                  ),
                  SidebarLink(
                    text: 'OBS Studio & Markdown Output',
                    href: '/broadcast/obs',
                  ),
                  SidebarLink(
                    text: 'Stage Confidence Monitor',
                    href: '/broadcast/stage-monitor',
                  ),
                  SidebarLink(
                    text: 'NDI Output',
                    href: '/broadcast/ndi',
                  ),
                  SidebarLink(
                    text: 'Shortcuts & Deckboard',
                    href: '/broadcast/shortcuts',
                  ),
                ],
              ),
              SidebarGroup(
                title: 'Reference',
                links: [
                  SidebarLink(
                    text: 'Keyboard Shortcuts Cheat Sheet',
                    href: '/reference/shortcuts-cheat-sheet',
                  ),
                  SidebarLink(
                    text: 'Troubleshooting & FAQ',
                    href: '/reference/troubleshooting',
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
      theme: ContentTheme(
        primary: ThemeColor(ThemeColors.emerald.$600, dark: ThemeColors.lime.$400),
        background: ThemeColor(ThemeColors.slate.$50, dark: ThemeColors.zinc.$950),
        colors: [
          ContentColors.quoteBorders.apply(ThemeColors.lime.$500),
        ],
      ),
    ),
  );
}
