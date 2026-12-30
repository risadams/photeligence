import React, { useEffect, useRef } from 'react';
import { useActiveDocContext } from '@docusaurus/plugin-content-docs/client';
import PageList from '../../../components/PageList';

// Every page of the docs, with the list of pages beside it. Under 960 the list is folded away
// above the page.
export default function DocRootLayout({ children }) {
  const { activeDoc } = useActiveDocContext(undefined);
  const fold = useRef(null);
  const beside = useRef(null);
  // The list can be taller than the window, so keep the page you're on in sight.
  useEffect(() => {
    const here = beside.current?.querySelector('[aria-current]');
    if (here && (here.offsetTop < beside.current.scrollTop || here.offsetTop + 60 > beside.current.scrollTop + beside.current.clientHeight)) {
      beside.current.scrollTop = here.offsetTop - beside.current.clientHeight / 2;
    }
  }, [activeDoc.id]);
  return (
    <div className="docs">
      <nav className="pages pages--beside" aria-label="Pages" ref={beside}>
        <PageList here={activeDoc.id} />
      </nav>
      <details className="pages pages--fold" ref={fold}>
        <summary>All the pages</summary>
        <nav aria-label="Pages">
          <PageList here={activeDoc.id} onPick={() => (fold.current.open = false)} />
        </nav>
      </details>
      {children}
    </div>
  );
}
