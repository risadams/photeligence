import React from 'react';

const line = { fill: 'none', stroke: 'currentColor', strokeWidth: 1.7, strokeLinecap: 'round', strokeLinejoin: 'round' };

export const Moon = () => (
  <svg aria-hidden="true" width="22" height="22" viewBox="0 0 22 22" {...line}>
    <path d="M18 13.2A7.5 7.5 0 0 1 8.8 4a7.5 7.5 0 1 0 9.2 9.2Z" />
  </svg>
);

export const Sun = () => (
  <svg aria-hidden="true" width="22" height="22" viewBox="0 0 22 22" {...line}>
    <circle cx="11" cy="11" r="4" />
    <path d="M11 2.5v2M11 17.5v2M2.5 11h2M17.5 11h2M5 5l1.4 1.4M15.6 15.6 17 17M17 5l-1.4 1.4M6.4 15.6 5 17" />
  </svg>
);

export const Look = () => (
  <svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" {...line}>
    <circle cx="7.5" cy="7.5" r="5" />
    <path d="m11.5 11.5 4 4" />
  </svg>
);
