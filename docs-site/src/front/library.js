// The forty photos on the front page, and the small stand-in for the app that sorts them. The real
// app reads photos with Apple's model. This one was told what's in each picture, so everything here
// is ordinary JavaScript with no page in it, and test/sorter.test.mjs can run it.
//
// Whose photos they are is in photos.json. Most of the dates and places are made up. The arches, New
// York, the striped lighthouse and everyone with a name are where they say, and the people when.

// name | date | place | who | what's in it
const sheet = `
coast|2026-10-04|Acadia National Park, Maine||lighthouse, sea, coast, waves
summit|2026-10-05|Acadia National Park, Maine||hiking, mountains, summit
trail|2026-10-05|Acadia National Park, Maine||hiking, trail, forest, trees, hat, backpack, orange
pond|2026-10-06|Acadia National Park, Maine||boating, canoe, river, trees
foliage|2026-10-06|Acadia National Park, Maine||road, leaves, trees, orange
kayak|2026-10-07|Acadia National Park, Maine||boating, kayak, lake, mountains, orange
arch|2025-05-18|Arches National Park, Utah||hiking, arch, desert, rocks, orange
window|2025-05-18|Arches National Park, Utah||arch, desert, rocks, sunset, orange
stars|2025-05-19|Arches National Park, Utah||arch, stars, night, desert
camp|2025-05-19|Arches National Park, Utah||camping, tent, night
dogbeach|2026-07-12|Outer Banks, North Carolina||beach, sea, sand, dog, running
light|2026-07-12|Outer Banks, North Carolina||lighthouse, clouds, sky
surf|2026-07-13|Outer Banks, North Carolina||beach, sea, surfing, sunset, orange
sunset|2026-07-14|Outer Banks, North Carolina||beach, sea, sunset, sand
city|2026-03-21|New York, New York||city, street, taxi, cars, buildings
ferry|2026-03-22|New York, New York||boat, ferry, sea, statue, sunset, orange
pasta|2026-03-22|New York, New York||food, pasta, dinner, restaurant
skis|2026-01-18|Stowe, Vermont||skiing, snow, mountains
lift|2026-01-18|Stowe, Vermont||skiing, chairlift, snow, mountains, trees
snow|2026-01-19|Stowe, Vermont||snow, trees, forest
tree|2025-12-24|||Christmas, tree, lights
presents|2025-12-24|||Christmas, presents
wreath|2025-12-20|||Christmas, wreath, bow, red
annie1|1903||Annie|portrait, hat
annie2|1900||Annie|portrait
annie3|1889||Annie|tent, dress, hat
theo1|1904||Theo|portrait
theo2|1903|Yosemite National Park, California|Theo|mountains, waterfall, hat
theo3|1910||Theo|portrait
sam1|1907||Sam|portrait
sam2|1907||Sam|window, portrait
sam3|1907||Sam|cat, kitten, garden
fred1|1879||Fred|portrait
fred2|1860||Fred|portrait
fred3|1884|Niagara Falls|Fred|rocks, travel, hat
garden|2025-05-08|||flowers, garden, tulips, orange
dog|2024-11-04|||dog, portrait
cat|2025-02-17|||cat, window
cake|2025-08-03|||birthday, cake, candles, food
pumpkins|2025-10-31|||Halloween, pumpkins, orange`;

const list = (words) => (words ? words.split(', ') : []);

export const photos = sheet.trim().split('\n').map((line) => {
  const [id, date, place, who, what] = line.split('|');
  const [town, state] = list(place);
  const [year, month = 0] = date.split('-').map(Number);
  return { id, date, year, month, town: town ?? '', state: state ?? '', who: list(who), what: list(what) };
});

const months = 'January February March April May June July August September October November December'.split(' ');
const seasons = { spring: [3, 4, 5], summer: [6, 7, 8], fall: [9, 10, 11], autumn: [9, 10, 11], winter: [12, 1, 2] };

const named = (title, why, found) => ({ title, why, ids: found.map((photo) => photo.id) });
const from = (town) => photos.filter((photo) => photo.town === town);
const having = (...things) => photos.filter((photo) => things.some((thing) => photo.what.includes(thing)));
const showing = (name) => photos.filter((photo) => photo.who.includes(name));

/** What the app would come up with by itself, sorted three ways. */
export const ways = {
  trips: [
    named('Acadia, October 2026', 'six photos, four days', from('Acadia National Park')),
    named('Arches, May 2025', 'all from one long weekend', from('Arches National Park')),
    named('Outer Banks, July 2026', 'three days by the sea', from('Outer Banks')),
    named('New York, March 2026', 'two days, far from home', from('New York')),
    named('Stowe, January 2026', 'one snowy weekend', from('Stowe')),
    named('Christmas 2025', 'it looks like Christmas', having('Christmas')),
  ],
  people: ['Annie', 'Theo', 'Sam', 'Fred'].map((name) => named(name, 'the same face', showing(name))),
  activities: [
    named('Hiking', 'boots, trails, a view', having('hiking')),
    named('Boating', 'paddles in the picture', having('boating')),
    named('Skiing', 'skis, or a lift', having('skiing')),
    named('Camping', 'there’s a tent', having('camping', 'tent')),
  ],
};

// Words that mean something the pictures were labeled with.
const same = {
  dog: 'dog', dogs: 'dog', puppy: 'dog', cats: 'cat', beaches: 'beach', seaside: 'beach', ocean: 'sea', water: 'sea',
  boats: 'boating', boat: 'boating', canoeing: 'canoe', kayaking: 'kayak', hike: 'hiking', hikes: 'hiking', ski: 'skiing', skis: 'skiing',
  camp: 'camping', tents: 'tent', bikes: 'bike', biking: 'cycling', bicycle: 'cycling', eating: 'food', meals: 'food', birthdays: 'birthday',
  xmas: 'christmas', sunsets: 'sunset', mountain: 'mountains', snowy: 'snow', flower: 'flowers', concerts: 'concert', trees: 'trees', forests: 'forest',
  woods: 'forest', deserts: 'desert', cities: 'city', birds: 'bird', pumpkin: 'pumpkins', leaf: 'leaves',
  nyc: 'new york', acadia: 'acadia national park', yosemite: 'yosemite national park', arches: 'arch', gifts: 'presents', nights: 'night', hats: 'hat',
  surfer: 'surfing', surfers: 'surfing', surf: 'surfing', tulip: 'tulips', portraits: 'portrait', kittens: 'kitten', taxis: 'taxi', car: 'cars', cab: 'taxi', cabs: 'taxi', waterfalls: 'waterfall', rivers: 'river', wreaths: 'wreath', roads: 'road',
};
const plain = new Set('a an the of in at on to my our your with and or from by for me us we i all any photos photo pictures picture pics shots days day trip trips time times things something anything everything everyone some that when was were is where there taken outside outdoors good best'.split(' '));
const people = ['Annie', 'Theo', 'Sam', 'Fred'];

const isSomeone = (photo) => photo.who.length > 0;

function meaning(word) {
  const name = people.find((one) => one.toLowerCase() === word);
  if (name) return { kind: 'who', name, fits: (photo) => photo.who.includes(name) };
  if (['people', 'person', 'anyone', 'anybody', 'faces'].includes(word)) return { kind: 'who', name: 'people', fits: isSomeone };
  if (seasons[word]) return { kind: 'when', name: word, fits: (photo) => seasons[word].includes(photo.month) };
  const month = months.findIndex((one) => one.toLowerCase() === word);
  if (month >= 0) return { kind: 'when', name: months[month], fits: (photo) => photo.month === month + 1 };
  if (/^(18|19|20)\d\d$/.test(word)) return { kind: 'when', name: word, fits: (photo) => photo.year === Number(word) };
  const thing = same[word] ?? word;
  const place = photos.find((photo) => [photo.town, photo.state].some((one) => one.toLowerCase() === thing));
  if (place) {
    const name = [place.town, place.state].find((one) => one.toLowerCase() === thing);
    return { kind: 'where', name, fits: (photo) => photo.town === name || photo.state === name };
  }
  const tag = photos.flatMap((photo) => photo.what).find((one) => one.toLowerCase() === thing);
  if (tag) return { kind: 'what', name: tag, fits: (photo) => photo.what.includes(tag) };
  return null;
}

/**
 * Finds the photos that fit a description.
 * @returns the photos' ids, what was understood, and the words that weren't.
 */
export function describe(text) {
  let words = text.toLowerCase().replace(/[’']s\b/g, '').replace(/[^a-z0-9 ]+/g, ' ').split(/\s+/).filter(Boolean);
  const understood = [];
  const unknown = [];
  let leavingOut = false;
  for (let i = 0; i < words.length; i++) {
    const word = words[i];
    if (['without', 'no', 'not', 'except', 'but'].includes(word)) {
      if (word !== 'but') leavingOut = true;
      continue;
    }
    const pair = meaning(`${word} ${words[i + 1] ?? ''}`.trim());
    const found = (words[i + 1] && pair) || meaning(word);
    if (found && found === pair) i++;
    if (found) {
      if (!understood.some((one) => one.name === found.name)) understood.push({ ...found, out: leavingOut });
      leavingOut = false;
    } else if (!plain.has(word)) unknown.push(word);
  }
  const wanted = understood.filter((one) => !one.out);
  // Two people means both of them. Two places, or two times of the same sort, means either.
  const groups = ['where', 'when'].map((kind) => wanted.filter((one) => one.kind === kind)).filter((group) => group.length);
  const fits = (photo) =>
    wanted.filter((one) => one.kind === 'who' || one.kind === 'what').every((one) => one.fits(photo)) &&
    groups.every((group) => either(group, photo)) &&
    !understood.some((one) => one.out && one.fits(photo));
  return { ids: wanted.length ? photos.filter(fits).map((photo) => photo.id) : [], understood, unknown };
}

function either(group, photo) {
  const years = group.filter((one) => /^\d/.test(one.name));
  const others = group.filter((one) => !/^\d/.test(one.name));
  return [years, others].every((some) => !some.length || some.some((one) => one.fits(photo)));
}

/** The parts of a rule that the front page offers. */
export const parts = {
  Who: ['Annie', 'Theo', 'Sam'],
  Where: ['Maine', 'Utah', 'New York'],
  When: ['Summer', 'Fall', 'Winter'],
  'Leave out': ['People', 'Night'],
};

/** Photos that fit a rule: any of the names in a row, and every row that has one. */
export function rule(picked) {
  const kinds = { Who: 'who', Where: 'where', When: 'when' };
  const rows = Object.keys(kinds).filter((row) => picked[row]?.length);
  if (!rows.length) return [];
  const isOut = { People: isSomeone, Night: (photo) => photo.what.includes('night') };
  return photos
    .filter((photo) => rows.every((row) => picked[row].some((name) => meaning(name.toLowerCase())?.fits(photo))))
    .filter((photo) => !(picked['Leave out'] ?? []).some((name) => isOut[name](photo)))
    .map((photo) => photo.id);
}

/** What a rule's album would be called. */
export function ruleName(picked) {
  const [who, where, when] = ['Who', 'Where', 'When'].map((row) => (picked[row] ?? []).join(' or '));
  return [who, where && (who ? `in ${where}` : where)].filter(Boolean).join(' ') + (when ? `${who || where ? ', ' : ''}${when.toLowerCase()}` : '');
}
