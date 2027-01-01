import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import { pages } from '../src/map.js';
import { sections } from '../src/plugins/words.js';
import { find, plain } from '../src/search.js';

const read = async ({ id }) => [id, sections(await readFile(new URL(`../../docs/${id}.md`, import.meta.url), 'utf8'))];
const parts = Object.fromEntries(await Promise.all(pages.map(read)));
const first = (typed) => find(typed, parts).pages[0]?.id;

test('a page is cut at its headings, without its Markdown', () => {
  const page = '# Get it *running*\n\nTap [it](x.md).\n\n## 1. What you\'ll need\n\n> [!NOTE]\n> **a title**\n\n| A | B |\n| :--- | :--- |\n| `one` | two |\n';
  assert.deepEqual(sections(page), [
    { title: 'Get it running', anchor: '', text: 'Tap it.' },
    { title: '1. What you’ll need', anchor: '1-what-youll-need', text: 'a title A B one two' },
  ]);
});

test('capitals, accents and either kind of apostrophe make no difference', () => {
  assert.equal(plain('What’s NEW, Zoë?'), plain("what's new, zoe?"));
});

test('names work before the words have loaded', () => {
  assert.equal(find('trips').pages[0].to, '/trips');
  assert.deepEqual(find('   ').pages, []);
});

test('questions people would ask find the right page', () => {
  const asked = {
    'how do I turn off face recognition': 'faces',
    'undo an album': 'change-your-mind',
    'does it upload my photos': 'privacy',
    'keyboard shortcuts': 'layout',
    'why is it so slow': 'first-look',
    'which iphone do I need': 'what-you-need',
    'my vacation is missing': 'trips',
    'merge the same person twice': 'naming',
    'without the dog': 'rules',
    'address book': 'contacts',
    'use my calendar events': 'calendar',
    videos: 'limits',
    'icloud storage is full': 'devices',
    'who made the place names': 'thanks',
  };
  assert.deepEqual(Object.fromEntries(Object.keys(asked).map((typed) => [typed, first(typed)])), asked);
});

test('every page can be found by its name, and every heading by its words', () => {
  for (const { id, name } of pages) {
    assert.equal(first(name), id, name);
  }
  for (const [id, all] of Object.entries(parts)) {
    for (const { title } of all) {
      assert.ok(find(title, parts, pages.length).pages.some((page) => page.id === id), `${title} on ${id}`);
    }
  }
});

test('it shows what it understood, and what it left out', () => {
  const { understood, leftOut } = find('delete my zeppelin', parts);
  assert.deepEqual([understood, leftOut], [['delete'], ['zeppelin']]);
  assert.deepEqual(find('zeppelin', parts).pages, []);
});

test('a word has to match the start of a word', () => {
  assert.deepEqual(find('hotos', parts).pages, []);
});
