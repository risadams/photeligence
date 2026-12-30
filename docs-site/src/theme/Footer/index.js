import React from 'react';
import Link from '@docusaurus/Link';
import useBaseUrl from '@docusaurus/useBaseUrl';
import mark from '../../img/mark.webp';
import { source } from '../../map';

export default function Footer() {
  return (
    <footer className="foot">
      <img src={mark} alt="" width="36" height="36" />
      <div className="foot__words">
        <p>
          No cookies and no counting. GitHub hosts this site, and <a href="https://docs.github.com/en/pages/getting-started-with-github-pages/what-is-github-pages#data-collection">logs visitors’ IP addresses</a> for security.
          The photos are stock, or a century old, so nobody’s vacation is on show.
        </p>
        <p className="foot__small">
          iPhone, iPad, Mac, iCloud and Apple Intelligence are trademarks of Apple Inc. Photeligence isn’t affiliated with Apple or endorsed by it.
        </p>
      </div>
      <nav aria-label="More">
        {/* A plain link, because on the front page a <Link> scrolls there and leaves the keyboard down here. */}
        <a href={useBaseUrl('/#albums')}>All the pages</a>
        <Link to="/trouble">When something’s wrong</Link>
        <Link to="/thanks">Thanks to</Link>
        <a href={`${source}/issues`}>Report a problem</a>
      </nav>
    </footer>
  );
}
