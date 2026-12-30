import React from 'react';
import Link from '@docusaurus/Link';
import { PageMetadata } from '@docusaurus/theme-common';
import { source } from '../../../map';

export default function NotFoundContent() {
  return (
    <main className="lost">
      <PageMetadata title="Nothing fits" />
      <span className="dab lost__wash" />
      <p className="hand kicker">nothing fits yet</p>
      <h1>
        There’s no page <em>here</em>
      </h1>
      <p>It may have moved, or the link may have a typo in it. Unlike the app, this page won’t keep looking.</p>
      <p>
        <Link className="yes" to="/#albums">
          See all the pages
        </Link>
      </p>
      <p>
        If a link in these docs brought you here, <a href={`${source}/issues`}>say which one</a> and it’ll get fixed.
      </p>
    </main>
  );
}
