// The build checks the links between the pages on the site. The list for GitHub isn't on it.
import assert from 'node:assert/strict';
import { existsSync } from 'node:fs';
import { readFile, readdir } from 'node:fs/promises';
import { test } from 'node:test';
import { groups, page, pages } from '../src/map.js';

const docs = new URL('../../docs/', import.meta.url);
const read = (file) => readFile(new URL(file, docs), 'utf8');
const linksIn = (markdown) => [...markdown.matchAll(/\]\(([^)\s]+)\)/g)].map(([, to]) => to).filter((to) => !/^(https?:|#)/.test(to));

test('the list for GitHub has every page on the map, and nothing that isn’t there', async () => {
  const listed = linksIn(await read('README.md'));
  assert.deepEqual(listed.filter((to) => to.endsWith('.md') && !to.startsWith('../')), pages.map(({ id }) => `${id}.md`));
  assert.deepEqual(listed.filter((to) => !existsSync(new URL(to, docs))), []);
});

test('every page suggests two others, and is in a group', () => {
  for (const { id, next, group } of pages) {
    assert.ok(groups[group], id);
    assert.equal(new Set(next.map(([to]) => to)).size, 2, id);
    assert.ok(next.every(([to, why]) => to !== id && page(to) && why), id);
  }
});

test('every picture is used, and says what it shows', async () => {
  const all = await Promise.all(pages.map(({ id }) => read(`${id}.md`)));
  const front = await readFile(new URL('../src/front/Front.js', import.meta.url), 'utf8');
  const shots = all.flatMap((markdown) => [...markdown.matchAll(/!\[([^\]]*)\]\(img\/([^)]+)\)/g)]);
  assert.deepEqual(shots.filter(([, alt]) => alt.length < 15), []);
  const used = shots.map(([, , file]) => file).concat([...front.matchAll(/docs\/img\/([\w-]+\.webp)/g)].map(([, file]) => file));
  assert.deepEqual((await readdir(new URL('img/', docs))).filter((file) => !file.startsWith('.') && !used.includes(file)), []);
});
