import React, { useState } from 'react';
import clsx from 'clsx';
import Link from '@docusaurus/Link';
import { page, pages } from '../map';
import { useRead } from '../read';

// Where to go from here, asked the way the app asks: a suggestion, a reason, and "Not this one",
// which brings another. The wash inks in when you say yes.
export default function Next({ id }) {
  const read = useRead();
  const first = page(id).next;
  const [turnedDown, setTurnedDown] = useState([]);
  const [yes, setYes] = useState();
  const [shown, setShown] = useState(first.map(([one]) => one));

  const reason = (one) => first.find(([other]) => other === one)?.[1] ?? page(one).kicker;
  const spare = (without) => {
    const left = pages.filter((one) => one.id !== id && !shown.includes(one.id) && !without.includes(one.id));
    return (left.find((one) => !read.includes(one.id)) ?? left[0])?.id;
  };
  const no = (one) => {
    const out = [...turnedDown, one];
    // Everything's been turned down once, so start again.
    const other = spare(out) ?? spare([one]);
    setTurnedDown(out);
    setShown(shown.map((each) => (each === one ? other : each)));
  };

  return (
    <section className="next" aria-labelledby="next">
      <p className="hand kicker">two suggestions</p>
      <h2 id="next">
        What <em>next</em>
      </h2>
      <ul aria-live="polite">
        {shown.map((one, at) => (
          <li key={at} className={clsx('proposal', yes === one && 'proposal--yes')}>
            <span className="dab proposal__wash" />
            <h3>{page(one).name}</h3>
            <p className="hand">{reason(one)}</p>
            <Link className="yes" to={`/${one}`} aria-label={`Yes, open ${page(one).name}`} onClick={() => setYes(one)}>
              Yes, open it
            </Link>
            <button type="button" className="text-button" aria-label={`Not ${page(one).name}`} onClick={() => no(one)}>
              Not this one
            </button>
          </li>
        ))}
      </ul>
    </section>
  );
}
