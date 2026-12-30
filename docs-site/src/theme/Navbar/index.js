import React from 'react';
import Link from '@docusaurus/Link';
import { useColorMode } from '@docusaurus/theme-common';
import useIsBrowser from '@docusaurus/useIsBrowser';
import Finder from '../../components/Finder';
import { Moon, Sun } from '../../components/icons';
import mark from '../../img/mark.webp';
import { source } from '../../map';

function Light() {
  const { colorMode, setColorMode } = useColorMode();
  // Which one it is isn't known until the page is in a browser.
  const night = useIsBrowser() && colorMode === 'dark';
  return (
    <button type="button" className="light" aria-label="Night" aria-pressed={night} onClick={() => setColorMode(night ? 'light' : 'dark')}>
      {night ? <Sun /> : <Moon />}
    </button>
  );
}

export default function Navbar() {
  return (
    <header className="top">
      <Link className="top__brand" to="/">
        <img src={mark} alt="" width="38" height="38" />
        <span>Photeligence</span>
      </Link>
      <nav aria-label="Main">
        <Link to="/what-it-is">Docs</Link>
        <Link to="/privacy">Privacy</Link>
        <a href={source}>GitHub</a>
      </nav>
      <Finder />
      <Light />
    </header>
  );
}
