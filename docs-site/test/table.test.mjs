// Where the photos on the front page land.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { arrange, clear, wideFrom } from '../src/front/arrange.js';
import { describe, photos, ways } from '../src/front/library.js';

const ids = photos.map(({ id }) => id);
const widths = [320, 390, 768, 999, 1000, 1024, 1239, 1240, 1440, 1920, 2560];
const lay = (width, options = {}) => arrange({ ids, width, top: 720, ...options });
const states = { loose: {}, ...Object.fromEntries(Object.entries(ways).map(([way, albums]) => [way, { albums: albums.map((album) => album.ids) }])), words: { albums: [describe('people').ids], spread: true }, none: { albums: [[]], spread: true } };

for (const [name, options] of Object.entries(states)) {
  test(`${name}: every photo has a place inside the table, at every width`, () => {
    for (const width of widths) {
      const { spots, height, beds } = lay(width, options);
      assert.deepEqual(Object.keys(spots).sort(), [...ids].sort(), `${width}`);
      assert.ok(Object.values(spots).every((spot) => [spot.x, spot.y, spot.w].every(Number.isFinite) && spot.w > 40 && spot.y < height + spot.w), `${width}`);
      assert.ok(beds.every((bed) => bed.x - bed.w / 2 > -20 && bed.x + bed.w / 2 < width + 20), `${width}`);
    }
  });
}

test('nothing in an album covers the words', () => {
  for (const width of widths) {
    for (const [name, options] of Object.entries(states)) {
      const { spots } = lay(width, options);
      for (const [id, spot] of Object.entries(spots).filter(([, one]) => !one.left && name !== 'loose')) {
        const isClear = width >= wideFrom ? Math.abs(spot.x - width / 2) - spot.w / 2 > clear(width) - 80 : spot.y - spot.w * 0.45 > 700;
        assert.ok(isClear, `${id} in ${name} at ${width}`);
      }
    }
  }
});

test('photos that fit no album are left out, and only those', () => {
  const { spots } = lay(1440, states.trips);
  const inTrips = new Set(states.trips.albums.flat());
  assert.deepEqual(ids.filter((id) => spots[id].left), ids.filter((id) => !inTrips.has(id)));
});
