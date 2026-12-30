// Finds pages for the box in the header. It works the way the app does when you describe an album:
// say it however you like, and it shows which words it could use and which it left out.
import { pages } from './map.js';

// A keyboard types ' and the pages say ’, so leave both out. Capitals and accents don't matter.
export const plain = (text) => text.normalize('NFD').replace(/[\u0300-\u036f'’]/g, '').toLowerCase();

// Words that are in every question and say nothing about which page answers it.
const small = new Set(
  'a an the and or of to in on at by for with from is are was were be am it its this that these those i im ive me my we our you your do does did can cant could will wont would should how what whats where wheres when why who which if so there theres have has had get got want please app photeligence make about some any all just isnt doesnt dont not no'.split(' '),
);

const split = (text) => plain(text).match(/[\p{L}\p{N}]+/gu) ?? [];
// "deleting" and "deleted" should find "delete", so compare without the ending.
const stem = (word) => (word.length > 4 ? word.replace(/(ing|ies|ied|ed|es|s|e|y)$/, '') : word.length > 3 ? word.replace(/s$/, '') : word);
const has = (words, start) => words.some((word) => word.startsWith(start) || (start.length > 3 && word.startsWith(stem(start))));

/**
 * @param typed what's in the box
 * @param parts what src/plugins/words.js makes from docs/: each page's sections, with their words.
 *              It arrives after the first look into the box. Until then only names are searched.
 * @returns the pages, best first, with the words that were used and the ones that weren't
 */
export function find(typed, parts = {}, most = 6) {
  const all = split(typed);
  const telling = all.filter((word) => !small.has(word));
  // "Who" or "what it is" is all small words, and might be what someone means.
  const wanted = [...new Set(telling.length > 0 ? telling : all)];
  const places = pages.map((page, order) => ({
    page,
    order,
    name: split(page.name),
    about: split(`${page.about} ${page.also} ${page.kicker}`),
    sections: (parts[page.id] ?? []).map((part) => ({ ...part, titleWords: split(part.title), words: split(part.text) })),
  }));
  const worth = ({ name, about, sections }, word) =>
    (has(name, word) && 12) ||
    (has(about, word) && 7) ||
    (sections.some((part) => has(part.titleWords, word)) && 6) ||
    (sections.some((part) => has(part.words, word)) && 1) ||
    0;

  const understood = wanted.filter((word) => places.some((place) => worth(place, word) > 0));
  const leftOut = wanted.filter((word) => !understood.includes(word));
  const scored = places
    .map((place) => {
      const worths = understood.map((word) => worth(place, word));
      const hits = worths.filter((one) => one > 0).length;
      const says = understood.length > 0 && ` ${place.name.join(' ')}`.includes(` ${all.join(' ')}`) ? 20 : 0;
      return { ...place, hits, score: worths.reduce((sum, one) => sum + one, 0) + says };
    })
    .filter(({ hits }) => hits > 0);
  // Pages with every word, if there are any. Otherwise the ones with the most.
  const best = Math.max(0, ...scored.map(({ hits }) => hits));
  const found = scored
    .filter(({ hits }) => hits === best)
    .sort((a, b) => b.score - a.score || a.order - b.order)
    .slice(0, most)
    .map(({ page, name, about, sections, score }) => {
      // Lead to the section that has the most of what was typed, unless the page is about all of it.
      const named = understood.every((word) => has(name, word) || has(about, word));
      const [section] = sections
        .map((part) => [part, understood.reduce((sum, word) => sum + (has(part.titleWords, word) ? 3 : has(part.words, word) ? 1 : 0), 0)])
        .reduce((a, b) => (b[1] > a[1] ? b : a), [null, 0]);
      const to = !named && section?.anchor ? section : null;
      return { id: page.id, name: page.name, to: `/${page.id}${to ? `#${to.anchor}` : ''}`, about: to ? to.title : page.about, score };
    });
  return { pages: found, understood, leftOut };
}
