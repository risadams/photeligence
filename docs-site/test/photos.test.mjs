// The photos are real, so somebody took them, and everything on the page that names one has to be right.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import { photos } from '../src/front/library.js';

const read = (file) => readFile(new URL(file, import.meta.url), 'utf8');
const credits = JSON.parse(await read('../src/front/photos.json'));

test('every photo on the front page has a credit', () => {
  const credited = new Set(credits.map(({ id }) => id));
  assert.deepEqual(photos.filter(({ id }) => !credited.has(id)).map(({ id }) => id), []);
});

test('every photo is free for anyone to use', () => {
  assert.deepEqual(credits.filter(({ terms }) => !['CC0', 'public domain'].includes(terms)), []);
});

test('every credit is on the thanks page', async () => {
  const page = await read('../../docs/thanks.md');
  const files = [...page.matchAll(/wiki\/File:([^)\s]+)\)/g)].map(([, file]) => decodeURIComponent(file).replaceAll('_', ' '));
  assert.deepEqual(credits.filter(({ file }) => !files.includes(file)).map(({ file }) => file), []);
});

test('the little piles on the front page are made of photos that exist', async () => {
  const page = await read('../src/front/Front.js');
  const piles = [...page.matchAll(/ids: \[([^\]]+)\]/g)].flatMap(([, ids]) => ids.replaceAll(/['\s]/g, '').split(','));
  assert.ok(piles.length > 0);
  assert.deepEqual(piles.filter((pile) => !photos.some(({ id }) => id === pile)), []);
});
