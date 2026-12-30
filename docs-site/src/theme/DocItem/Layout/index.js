import React, { useEffect, useRef, useState } from 'react';
import { useDoc } from '@docusaurus/plugin-content-docs/client';
import MDXContent from '@theme/MDXContent';
import Next from '../../../components/Next';
import { page } from '../../../map';
import { markRead } from '../../../read';

// How far down the page you are, from 0 to 1. The page's dab in the list fills with it, and at the
// end of the page it stays filled.
function useProgress(id, article) {
  useEffect(() => {
    const root = document.documentElement;
    let waiting = 0;
    const look = () => {
      waiting = 0;
      const box = article.current?.getBoundingClientRect();
      if (!box) {
        return;
      }
      const done = Math.min(1, Math.max(0, (window.innerHeight - box.top) / box.height));
      // A page that fits in the window hasn't been read just because it opened.
      const isScrolled = window.scrollY > 40 || box.bottom < window.innerHeight * 0.8;
      root.style.setProperty('--read', isScrolled ? done : 0);
      if (isScrolled && done >= 0.98) {
        markRead(id);
      }
    };
    const later = () => {
      waiting ||= requestAnimationFrame(look);
    };
    later();
    window.addEventListener('scroll', later, { passive: true });
    window.addEventListener('resize', later);
    return () => {
      cancelAnimationFrame(waiting);
      window.removeEventListener('scroll', later);
      window.removeEventListener('resize', later);
      root.style.removeProperty('--read');
    };
  }, [id, article]);
}

function OnThisPage({ toc }) {
  const [here, setHere] = useState();
  useEffect(() => {
    const heads = toc.map(({ id }) => document.getElementById(id)).filter(Boolean);
    const look = () => setHere(heads.filter((head) => head.getBoundingClientRect().top < window.innerHeight * 0.35).at(-1)?.id);
    look();
    window.addEventListener('scroll', look, { passive: true });
    return () => window.removeEventListener('scroll', look);
  }, [toc]);
  if (toc.length < 2) {
    return null;
  }
  return (
    <nav className="on-page" aria-label="On this page">
      <p className="hand">on this page</p>
      <ul>
        {toc.map(({ id, value }) => (
          <li key={id}>
            {/* The heading as it's written, with its italics. It comes from the page's own Markdown. */}
            <a href={`#${id}`} aria-current={here === id ? 'true' : undefined} dangerouslySetInnerHTML={{ __html: value }} />
          </li>
        ))}
      </ul>
    </nav>
  );
}

export default function DocItemLayout({ children }) {
  const { metadata, toc } = useDoc();
  const article = useRef(null);
  useProgress(metadata.id, article);
  return (
    <>
      <main>
        <article className="doc" ref={article}>
          <p className="hand kicker">{page(metadata.id).kicker}</p>
          <MDXContent>{children}</MDXContent>
        </article>
        <Next key={metadata.id} id={metadata.id} />
      </main>
      <OnThisPage toc={toc} />
    </>
  );
}
