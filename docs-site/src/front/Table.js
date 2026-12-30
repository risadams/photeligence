import React, { useEffect, useLayoutEffect, useRef, useState } from 'react';
import clsx from 'clsx';
import useIsBrowser from '@docusaurus/useIsBrowser';
import { describe, parts, photos, rule, ruleName, ways } from './library';
import { Print } from './Prints';
import { arrange } from './arrange';

const names = { trips: 'Trips and holidays', people: 'People', activities: 'Activities', words: 'In your words', rule: 'By a rule' };
const tries = ['hats', 'orange things', 'Theo, not mountains'];
const everything = photos.map(({ id }) => id);
const count = (n) => `${n} ${n === 1 ? 'photo' : 'photos'}`;
const useSoon = typeof window === 'undefined' ? useEffect : useLayoutEffect;

// Forty photos lying about, and the words in the middle. Pick a way to sort them and they go into
// albums on a pale wash. Say yes to one and its wash inks in, which is what the whole site does.
export default function Table() {
  const table = useRef(null);
  const words = useRef(null);
  const isBrowser = useIsBrowser();
  const [size, setSize] = useState(null);
  const [way, setWay] = useState(null);
  const [yes, setYes] = useState([]);
  const [text, setText] = useState('beach days');
  const [picked, setPicked] = useState({ Where: ['Maine'], When: ['Fall'] });

  useSoon(() => {
    const measure = () => {
      const next = { width: table.current.clientWidth, top: words.current.offsetHeight + 110 };
      setSize((last) => (last?.width === next.width && last?.top === next.top ? last : next));
    };
    const watcher = new ResizeObserver(measure);
    watcher.observe(table.current);
    watcher.observe(words.current);
    measure();
    return () => watcher.disconnect();
  }, []);

  const isAsked = way === 'words' || way === 'rule';
  const heard = way === 'words' ? describe(text) : null;
  const mine = heard?.ids ?? (way === 'rule' ? rule(picked) : []);
  const albums = isAsked ? [{ title: way === 'rule' ? ruleName(picked) : text.trim(), ids: mine }] : (ways[way] ?? []);
  const key = (album) => `${way} ${album.title}`;
  const isYes = (album) => yes.includes(key(album));
  const answer = (album) => setYes(isYes(album) ? yes.filter((one) => one !== key(album)) : [...yes, key(album)]);
  const laid = size && arrange({ ...size, ids: everything, albums: albums.map((album) => album.ids), spread: isAsked });

  return (
    <section className={clsx('table', laid && 'table--laid')} ref={table} style={laid ? { height: laid.height } : undefined} aria-label="Try it">
      <div className="table__words" ref={words}>
        <span className="table__wash" />
        <p className="hand">it’s a big pile, isn’t it</p>
        <h1>
          Your photos, sorted by <em>what’s in them</em>
        </h1>
        <p>Photeligence looks through your library on your own iPhone, iPad or Mac and suggests albums. Nothing goes into Photos until you say yes.</p>
        <div className="ways" role="group" aria-label="Sort these forty photos">
          {Object.entries(names).map(([id, name]) => (
            <button key={id} type="button" className="way" disabled={!isBrowser} aria-pressed={way === id} onClick={() => setWay(way === id ? null : id)}>
              {name}
            </button>
          ))}
        </div>
        {way === 'words' && <Words text={text} onChange={setText} />}
        {way === 'rule' && <Rule picked={picked} onChange={setPicked} />}
        <p className="table__status" role="status">
          {status({ way, text, heard, mine, albums, done: albums.filter(isYes).length, title: albums[0]?.title })}
        </p>
        {isAsked && mine.length > 0 && (
          <button type="button" className="way way--yes" onClick={() => answer(albums[0])}>
            {isYes(albums[0]) ? 'Undo' : 'Yes, make the album'}
          </button>
        )}
      </div>

      {laid?.beds.map((bed, which) => (
        <span key={which} className={clsx('dab bed', isYes(albums[isAsked ? 0 : which]) && 'dab--in')} style={place(bed.x - bed.w / 2, bed.y - bed.h / 2, bed.w, bed.h)} />
      ))}
      <div aria-hidden="true">
        {photos.map(({ id }, at) => {
          const spot = laid?.spots[id];
          return (
            <span
              key={id}
              className={clsx('laid', spot?.left && 'laid--left')}
              style={
                spot && {
                  width: spot.w,
                  zIndex: spot.z,
                  transform: `translate(${spot.x - spot.w / 2}px, ${Math.round(spot.y - spot.w * 0.4)}px) rotate(${spot.turn}deg)`,
                  '--late': `${at * 14}ms`,
                }
              }
            >
              <Print id={id} />
            </span>
          );
        })}
      </div>
      {laid && !isAsked && albums.length > 0 && (
        <ul className="captions" aria-label="Suggested albums">
          {albums.map((album, at) => {
            const bed = laid.beds[at];
            const top = laid.wide ? bed.y + bed.h / 2 - 113 : bed.y - bed.h / 2 + 102;
            return (
              <li key={album.title} className={clsx(isYes(album) && 'is-yes')} style={{ left: bed.x - bed.w / 2 + 12, width: bed.w - 24, top }}>
                <strong>{album.title}</strong>
                <span className="hand">{isYes(album) ? `in Photos, ${count(album.ids.length)}` : album.why}</span>
                <button type="button" className={isYes(album) ? 'text-button' : 'yes'} aria-label={`${isYes(album) ? 'Undo' : 'Yes to'} ${album.title}`} onClick={() => answer(album)}>
                  {isYes(album) ? 'Undo' : 'Yes'}
                </button>
              </li>
            );
          })}
        </ul>
      )}
    </section>
  );
}

const place = (x, y, width, height) => ({ width, height, transform: `translate(${Math.round(x)}px, ${Math.round(y)}px)` });

function status({ way, text, heard, mine, albums, done, title }) {
  const made = 'It’s in Photos. (Well, it would be.)';
  if (way === 'words') {
    if (text.trim() === '') return 'Who, where, when, or what’s in the picture.';
    if (done > 0) return made;
    if (mine.length > 0) return `${count(mine.length)} ${mine.length === 1 ? 'fits' : 'fit'}.${heard.unknown.length > 0 ? ` I left out “${heard.unknown[0]}”.` : ''}`;
    return heard.understood.length > 0 ? 'Nothing fits yet. The real one keeps looking.' : 'There’s nothing in that I can look for.';
  }
  if (way === 'rule') {
    if (done > 0) return made;
    return mine.length > 0 ? `${title}: ${count(mine.length)}.` : 'Nothing fits yet. Try taking something off.';
  }
  if (!way) return 'Go on, sort these forty.';
  if (done === 0) return `${albums.length} suggestions. None of them is an album until you say yes.`;
  return done === albums.length ? 'All of them. Bold.' : `${done} in Photos. The rest can wait.`;
}

function Words({ text, onChange }) {
  return (
    <div className="ask">
      <input aria-label="Describe an album" value={text} onChange={(e) => onChange(e.target.value)} autoComplete="off" />
      <div>
        {tries.map((one) => (
          <button key={one} type="button" className="text-button" onClick={() => onChange(one)}>
            {one}
          </button>
        ))}
      </div>
    </div>
  );
}

function Rule({ picked, onChange }) {
  const flip = (row, name) => {
    const now = picked[row] ?? [];
    onChange({ ...picked, [row]: now.includes(name) ? now.filter((one) => one !== name) : [...now, name] });
  };
  return (
    <div className="rule">
      {Object.entries(parts).map(([row, all]) => (
        <div key={row} role="group" aria-label={row}>
          <span>{row}</span>
          <div>
            {all.map((name) => (
              <button key={name} type="button" className="way" aria-pressed={picked[row]?.includes(name) ?? false} onClick={() => flip(row, name)}>
                {name}
              </button>
            ))}
          </div>
        </div>
      ))}
    </div>
  );
}
