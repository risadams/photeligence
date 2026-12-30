// The small stand-in for the app on the front page, on the photos that are really there.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { describe, parts, photos, rule, ruleName, ways } from '../src/front/library.js';

const ids = (text) => describe(text).ids;
const all = (test) => photos.filter(test).map((photo) => photo.id);

test('there are forty photos, each with a name of its own', () => {
  assert.equal(photos.length, 40);
  assert.equal(new Set(photos.map(({ id }) => id)).size, 40);
});

test('every album it finds by itself has photos, and no photo is in two trips', () => {
  for (const [way, albums] of Object.entries(ways)) {
    assert.ok(albums.every(({ ids: found }) => found.length >= 2), way);
  }
  const trips = ways.trips.flatMap((trip) => trip.ids);
  assert.equal(new Set(trips).size, trips.length);
});

test('it finds people, places, times and things', () => {
  assert.deepEqual(ids('Annie'), all((photo) => photo.who.includes('Annie')));
  assert.deepEqual(ids('photos from Maine'), all((photo) => photo.state === 'Maine'));
  assert.deepEqual(ids('last trip to NYC'), all((photo) => photo.town === 'New York'));
  assert.deepEqual(ids('October 2026'), all((photo) => photo.date.startsWith('2026-10')));
  assert.deepEqual(ids('dogs'), all((photo) => photo.what.includes('dog')));
});

test('everything named has to fit, except two places or two times', () => {
  assert.deepEqual(ids('beach days with the dog'), ['dogbeach']);
  assert.deepEqual(ids('Theo and Annie'), []);
  assert.deepEqual(ids('Maine or Utah'), all((photo) => ['Maine', 'Utah'].includes(photo.state)));
});

test('what’s left out stays out', () => {
  const theo = ids('Theo, not mountains');
  assert.ok(theo.length > 0 && theo.length < ids('Theo').length);
  assert.ok(!ids('snow without skiing').some((id) => ['skis', 'lift'].includes(id)));
});

test('it says which words it couldn’t use', () => {
  assert.deepEqual(describe('funny photos of Theo').unknown, ['funny']);
  assert.deepEqual(describe('zeppelins'), { ids: [], understood: [], unknown: ['zeppelins'] });
  assert.deepEqual(describe('  '), { ids: [], understood: [], unknown: [] });
});

test('the examples on the page all find something', () => {
  for (const text of ['beach days', 'hats', 'orange things', 'Theo, not mountains']) {
    const found = describe(text);
    assert.ok(found.ids.length >= 2, text);
    assert.deepEqual(found.unknown, [], text);
  }
});

test('a rule takes any name in a row, and every row that has one', () => {
  assert.deepEqual(rule({ Where: ['Maine'], When: ['Fall'] }), ids('Maine in the fall'));
  assert.equal(rule({ Where: ['Maine', 'Utah'] }).length, rule({ Where: ['Maine'] }).length + rule({ Where: ['Utah'] }).length);
  assert.ok(rule({ Where: ['Utah'], 'Leave out': ['Night'] }).length < rule({ Where: ['Utah'] }).length);
  assert.deepEqual(rule({}), []);
  assert.deepEqual(rule({ 'Leave out': ['Night'] }), []);
});

test('every choice in a rule finds something by itself', () => {
  for (const row of ['Who', 'Where', 'When']) {
    for (const name of parts[row]) {
      assert.ok(rule({ [row]: [name] }).length > 0, name);
    }
  }
});

test('a rule names its album', () => {
  assert.equal(ruleName({ Who: ['Theo'], Where: ['Maine', 'Utah'], When: ['Fall'] }), 'Theo in Maine or Utah, fall');
  assert.equal(ruleName({ When: ['Summer'] }), 'summer');
});
