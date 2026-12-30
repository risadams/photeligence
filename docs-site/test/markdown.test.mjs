// Runs Markdown through the site's own plugins, with the same parser Docusaurus uses.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import remarkGfm from 'remark-gfm';
import remarkParse from 'remark-parse';
import { unified } from 'unified';
import blocks from '../src/markdown/blocks.js';
import quotes from '../src/markdown/quotes.js';
import tables from '../src/markdown/tables.js';

const parser = unified().use(remarkParse).use(remarkGfm);
const read = (markdown) => {
  const tree = parser.parse(markdown);
  quotes()(tree);
  blocks()(tree);
  return tree.children;
};
const text = (node) => node.value ?? node.children?.map(text).join('') ?? '';
const tag = (node) => (node.data ? [node.data.hName, ...node.data.hProperties.className].join('.') : node.type);

test('apostrophes are curly, except in code', () => {
  const [paragraph] = read("It's `it's`.");
  assert.deepEqual(paragraph.children.map((node) => node.value), ['It’s ', "it's", '.']);
});

test('one picture or two, with their caption, make one figure', () => {
  const nodes = read('![One](img/a.webp)\n*Said by hand*\n\n![One](img/a.webp) ![Two](img/b.webp)\n*Before, and after*\n\n![Wide](img/ipad.webp)\n*On an iPad*');
  assert.deepEqual(nodes.map(tag), ['figure.shot', 'figure.shot', 'figure.shot.shot--wide']);
  assert.deepEqual(nodes.map((node) => node.children.map(tag)), [
    ['div.shot__wash.dab', 'image', 'figcaption.hand'],
    ['div.shot__wash.dab', 'image', 'image', 'figcaption.hand'],
    ['div.shot__wash.dab', 'image', 'figcaption.hand'],
  ]);
  assert.equal(text(nodes[1]), 'Before, and after');
});

test('a paragraph that only ends in italics stays a paragraph', () => {
  assert.deepEqual(read('Tap it. *Twice.*\n\n![Alone](img/a.webp)\n\n*Alone.*').map(tag), ['paragraph', 'paragraph', 'paragraph']);
});

test('a note keeps its words with or without an empty line under the title', () => {
  for (const markdown of ['> [!NOTE]\n> **title**\n> Look *down*.', '> [!NOTE]\n> **title**\n>\n> Look *down*.']) {
    const [note] = read(markdown);
    assert.equal(tag(note), 'aside.note');
    assert.deepEqual(note.children.map(text), ['title', 'Look down.']);
  }
  assert.deepEqual(read('> Only a quote.').map(tag), ['blockquote']);
});

test('something still to be filled in stands out', () => {
  const [paragraph] = read('Write to **`[contact email]`** or press `Return`.');
  assert.equal(paragraph.children[1].children[0].data.hName, 'mark');
  assert.equal(paragraph.children[3].data, undefined);
});

test('a table names its rows, and its cells when there are three columns', () => {
  const word = (value) => ({ type: 'text', value });
  const cells = (tagName, ...values) => ({ tagName: 'tr', properties: {}, children: values.map((value) => ({ tagName, properties: {}, children: [word(value)] })) });
  const table = {
    tagName: 'table',
    properties: {},
    children: [
      { tagName: 'thead', properties: {}, children: [cells('th', 'What', 'Starts as', 'Does')] },
      { tagName: 'tbody', properties: {}, children: [cells('td', 'Match faces', 'Off', 'Groups people')] },
    ],
  };
  tables()({ children: [table] });
  const [name, starts] = table.children[1].children[0].children;
  assert.deepEqual([name.tagName, name.properties], ['th', { scope: 'row', role: 'rowheader' }]);
  assert.deepEqual([starts.tagName, starts.properties], ['td', { role: 'cell', dataName: 'Starts as' }]);
});
