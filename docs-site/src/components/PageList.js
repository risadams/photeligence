import React from 'react';
import clsx from 'clsx';
import Link from '@docusaurus/Link';
import { groups, pages } from '../map';
import { startOver, useRead } from '../read';

// Every page, in its groups. A page's dab of wash is pale until you've read it.
export default function PageList({ here, heading: Heading = 'h2', onPick }) {
  const read = useRead();
  return (
    <>
      {groups.map((group, at) => (
        <section key={group.name} className="album">
          <Heading className="album__name">{group.name}</Heading>
          <p className="hand album__hint">{group.hint}</p>
          <ul>
            {pages
              .filter((page) => page.group === at)
              .map(({ id, name }) => (
                <li key={id}>
                  <Link className="album__page" to={`/${id}`} aria-current={id === here ? 'page' : undefined} onClick={onPick}>
                    <span className={clsx('dab', read.includes(id) && 'dab--in', id === here && 'dab--here')} />
                    <span>
                      {name}
                      {read.includes(id) && <span className="unseen">, read</span>}
                    </span>
                  </Link>
                </li>
              ))}
          </ul>
        </section>
      ))}
      {read.length > 0 && (
        <p className="again">
          {read.length === pages.length ? 'You’ve read the lot. ' : `${read.length} of ${pages.length} read. `}
          <button type="button" className="text-button" onClick={startOver}>
            Start over
          </button>
        </p>
      )}
    </>
  );
}
