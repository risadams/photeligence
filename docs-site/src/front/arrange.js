// Where each photo on the front page lies. Sizes in, places out, and nothing about the page itself,
// so test/table.test.mjs can check that nothing lands on the words.

// Forty places to lie loose on the table: how far across and down, in percent, and which way it's
// turned. The first three numbers are for a wide window, the other three for a phone.
const loose = [
  [90.9, 43.2, 5.9, 23, 9.5, -11],
  [21.8, 55.7, -6.9, 36.3, 9.5, 10.5],
  [7.8, 26.7, -11.9, -1.5, 44.6, -9.5],
  [4.5, 82.5, 5, 101.5, 61.9, 6.8],
  [16.2, 25.4, 2, 101.2, 33.2, 9.4],
  [-0.6, 47.7, 2.3, 67.2, 27.1, -5.4],
  [77.8, 80.6, 12.6, 13.5, 9.5, -2],
  [88.2, 28.2, 3.5, 82.5, 73.2, -6.6],
  [95.6, 96, -13.6, 76.2, 9.4, 3.1],
  [80.7, 49.4, -5.2, 16.6, 76.9, 8.2],
  [100.3, 33.6, 12.8, 70.9, 90.5, -3.8],
  [-0.5, 71.3, 12.5, 62.2, 74, -13.5],
  [70, 19.9, -0.5, 59.8, 9.5, 8],
  [4.4, 39.2, 12.3, 97.1, 89.8, 12.5],
  [99.6, 66, 0.2, 62.1, 44.2, -11.3],
  [9.9, 13.7, -9.3, 101.5, 46.7, -14],
  [81.8, 13.9, -0.9, 84.9, 90.5, -1.3],
  [22.2, 75.9, -5.5, 53.9, 59.5, 8.9],
  [12.2, 70.2, 8.9, 82.3, 43.7, 11.1],
  [12.1, 52.6, -5.8, 17.6, 28.2, 2.4],
  [23, 32.2, 11.7, -1.5, 63.7, -0.2],
  [100.2, 82, -8.4, 32.7, 61.3, 1.6],
  [22, 42.6, -7.5, 40.9, 44.9, 8.4],
  [78.4, 64.9, 2, 100.7, 19.6, -8.6],
  [26.6, 23.2, 8.6, 50.5, 27.9, -8.7],
  [77.3, 32.9, -11, 82.5, 27.8, -12],
  [4.1, 60.2, -8.8, 30.1, 89.8, -2.1],
  [100.7, 50.1, -7.3, 40.3, 75.1, 4.3],
  [17.8, 13.5, -3.8, 91.2, 10.1, -1.6],
  [88.5, 83.9, -3.4, -1.5, 21, -2.2],
  [28.8, 13.7, -10.3, 77.2, 58.6, 11.7],
  [74.7, 95.5, 9.6, 20.7, 43.9, -2.8],
  [20.8, 96.3, -1.1, 13.9, 58.7, 14],
  [89.3, 59.2, 12.2, -1.5, 85, -8.9],
  [2.9, 96.3, 7.1, -1.4, 30.9, -5.5],
  [14.2, 85.5, -6.1, 101.4, 77.3, -10.6],
  [2.5, 13.4, -0.9, 51.2, 90.1, 12],
  [94.3, 15.4, 13.9, 33.9, 27.5, 4.4],
  [-0.5, 27.2, -7.4, 47.1, 9.5, 0.6],
  [13.4, 38.7, -6, -1.3, 10, 7.2],
];

// From here up, the photos lie on both sides of the words. Below it, they lie under them.
// custom.css changes at the same two widths.
export const wideFrom = 1000;
const roomyFrom = 1240;
/** Half the width kept clear for the words when there are photos on both sides. */
export const clear = (width) => (width >= roomyFrom ? 400 : 318);
const tilt = [-7, 4, -3, 6, -5, 8, -2, 5];

/**
 * @param ids     every photo there is, forty at most
 * @param width   of the table
 * @param top     how much of a narrow table the words take up
 * @param albums  one list of photo ids for each album. None: the photos lie loose.
 * @param spread  lays a single album out so every photo can be seen
 * @returns the table's height, a bed for each album, and a spot for each photo: its middle, its
 *          width, how far it's turned, how high it lies and whether it's been left out
 */
export function arrange({ ids, width, top = 0, albums = [], spread = false }) {
  const wide = width >= wideFrom;
  const words = clear(width);
  // The table grows if the words need more room than it has.
  const tall = Math.max(840, top - 20);
  const middleY = tall / 2 - 20;
  const spots = {};
  const put = (id, x, y, w, turn, z, left = false) => {
    spots[id] ??= { x: Math.round(x), y: Math.round(y), w: Math.round(w), turn, z, left };
  };

  if (!albums.length) {
    const height = wide ? tall : top + Math.max(430, width * 0.62);
    const w = wide ? Math.min(158, 96 + width * 0.04) : Math.max(92, width * 0.15);
    ids.forEach((id, i) => {
      const [x, y, turn, x2, y2, turn2] = loose[i];
      if (wide) {
        // Keep the gap for the words the same width however wide the window is.
        const side = x < 50 ? -1 : 1;
        const out = Math.abs(x - 50) / 50;
        const inside = (words / 720) * 0.98;
        const far = out <= inside ? out * 720 : words + ((out - inside) / (1 - inside)) * (width / 2 - words);
        put(id, width / 2 + side * far, -44 + (y / 100) * 830 + (tall - 840) / 2, w, turn, i);
      } else put(id, (x2 / 100) * width, top + 20 + (y2 / 100) * (height - top - 50), w, turn2, i);
    });
    return { wide, height, beds: [], spots };
  }

  const beds = [];
  let height;
  if (spread) {
    const [found] = albums;
    if (wide) {
      height = tall;
      const room = width / 2 - words - 20;
      const across = room > 330 ? 3 : room > 210 ? 2 : 1;
      const w = Math.min(150, room / across - 14);
      for (const side of [-1, 1]) {
        const mine = found.filter((_, i) => i % 2 === (side < 0 ? 0 : 1));
        const rows = Math.ceil(mine.length / across) || 1;
        const step = Math.min(w * 0.75 + 22, 640 / rows);
        const middle = width / 2 + side * (words + room / 2 + 4);
        const start = middleY - ((rows - 1) * step) / 2;
        if (mine.length) beds.push({ x: middle, y: middleY, w: room + 10, h: rows * step + 90 });
        mine.forEach((id, i) => {
          const row = Math.floor(i / across);
          const inRow = Math.min(across, mine.length - row * across);
          put(id, middle + ((i % across) - (inRow - 1) / 2) * (w + 12), start + row * step, w, tilt[i % 8] / 2, 50 + i);
        });
      }
    } else {
      const across = Math.max(3, Math.floor(width / 150));
      const w = Math.min(150, (width - 56) / across - 10);
      const step = w * 0.75 + 18;
      const rows = Math.max(2, Math.ceil(found.length / across));
      const deep = rows * step + 40;
      height = top + deep + 90;
      if (found.length) beds.push({ x: width / 2, y: top + 10 + deep / 2, w: width - 16, h: deep + 20 });
      found.forEach((id, i) => {
        const row = Math.floor(i / across);
        const inRow = Math.min(across, found.length - row * across);
        put(id, width / 2 + ((i % across) - (inRow - 1) / 2) * (w + 10), top + 30 + step / 2 + row * step, w, tilt[i % 8] / 2, 50 + i);
      });
    }
  } else {
    const n = albums.length;
    const cells = [];
    if (wide) {
      height = tall;
      const left = Math.ceil(n / 2);
      const room = width / 2 - words;
      for (let i = 0; i < n; i++) {
        const isLeft = i < left;
        const rows = isLeft ? left : n - left;
        const row = isLeft ? i : i - left;
        const deep = Math.min(300, 770 / rows);
        cells.push({ x: width / 2 + (isLeft ? -1 : 1) * (words + room / 2 - 6), y: middleY + (row - (rows - 1) / 2) * deep, w: Math.min(room - 12, 320), h: deep - 12 });
      }
    } else {
      const across = Math.max(2, Math.floor(width / 230));
      const wide1 = (width - 16) / across;
      for (let i = 0; i < n; i++) cells.push({ x: 8 + wide1 * ((i % across) + 0.5), y: top + 20 + 262 * (Math.floor(i / across) + 0.5), w: wide1 - 8, h: 254 });
      height = top + 40 + 262 * Math.ceil(n / across) + 60;
    }
    cells.forEach((cell, i) => {
      beds.push(cell);
      const shown = albums[i].slice(0, 5);
      const w = Math.min(cell.h > 260 ? 132 : 112, cell.w * (cell.w < 200 ? 0.56 : 0.44));
      const gap = Math.min(34, (cell.w - w - 40) / Math.max(1, shown.length - 1));
      albums[i].forEach((id, k) => {
        const at = Math.min(k, 4);
        put(id, cell.x + (at - (shown.length - 1) / 2) * gap, cell.y - cell.h / 2 + 14 + w * 0.4 + (at % 2) * 4, w, tilt[(i + k) % 8], 50 + i * 12 + k);
      });
    });
  }

  // Whatever isn't in an album lies along the bottom edge, half off the table.
  const rest = ids.filter((id) => !spots[id]);
  const w = wide ? 104 : 72;
  rest.forEach((id, i) => put(id, ((i + 0.5) / rest.length) * width, height - 6 + (i % 3) * 6, w, tilt[i % 8], i, true));
  return { wide, height, beds, spots };
}
