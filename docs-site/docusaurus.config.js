// @ts-check
import { themes } from './src/code-colors.js';
import { pages } from './src/map.js';
import blocks from './src/markdown/blocks.js';
import quotes from './src/markdown/quotes.js';
import tables from './src/markdown/tables.js';
import words from './src/plugins/words.js';

// Where the site is served: a project's own folder on GitHub Pages, unless SITE_URL and BASE_URL
// say otherwise, as they would for a domain of its own.
const url = process.env.SITE_URL || 'https://risadams.github.io';
const baseUrl = process.env.BASE_URL || '/photeligence/';

/** @type {import('@docusaurus/types').Config} */
const config = {
  title: 'Photeligence docs',
  titleDelimiter: '·',
  tagline: 'Your photos, sorted by what’s in them. On your own iPhone, iPad and Mac.',
  favicon: 'img/favicon.png',
  url,
  baseUrl,
  organizationName: 'risadams',
  projectName: 'photeligence',
  trailingSlash: false,

  onBrokenLinks: 'throw',
  onBrokenAnchors: 'throw',
  markdown: {
    // Read .md files as plain Markdown, not MDX: the docs are written for GitHub too.
    format: 'detect',
    // The pages have no front matter, since GitHub would show it as a table above the title.
    // src/map.js has what they'd say.
    async parseFrontMatter(params) {
      const result = await params.defaultParseFrontMatter(params);
      const id = params.filePath.split(/[\\/]/).at(-1).replace(/\.mdx?$/, '');
      const page = pages.find((one) => one.id === id);
      if (!page) {
        throw new Error(`docs/${id}.md isn't on the map. Add it to docs-site/src/map.js where a reader would look for it.`);
      }
      Object.assign(result.frontMatter, { title: page.name, description: page.about });
      return result;
    },
    hooks: { onBrokenMarkdownLinks: 'throw', onBrokenMarkdownImages: 'throw' },
  },

  headTags: [{ tagName: 'link', attributes: { rel: 'apple-touch-icon', href: `${baseUrl}img/apple-touch-icon.png` } }],

  i18n: { defaultLocale: 'en', locales: ['en'] },

  plugins: [words],

  presets: [
    [
      'classic',
      /** @type {import('@docusaurus/preset-classic').Options} */
      ({
        docs: {
          path: '../docs',
          routeBasePath: '/',
          // The list of docs is for GitHub, where the site's front page isn't.
          exclude: ['README.md'],
          sidebarPath: false,
          breadcrumbs: false,
          beforeDefaultRemarkPlugins: [quotes, blocks],
          rehypePlugins: [tables],
        },
        blog: false,
        theme: { customCss: './src/css/custom.css' },
      }),
    ],
  ],

  themeConfig:
    /** @type {import('@docusaurus/preset-classic').ThemeConfig} */
    ({
      image: 'img/social-card.jpg',
      colorMode: { defaultMode: 'light', respectPrefersColorScheme: true },
      tableOfContents: { minHeadingLevel: 2, maxHeadingLevel: 2 },
      prism: { theme: themes.light, darkTheme: themes.dark },
      metadata: [{ name: 'theme-color', content: '#cb0162' }],
    }),
};

export default config;
