import React from 'react';

// Around every page: the brand's filter that gives buttons an inky edge. The CSS uses it as
// url(#wc-edge).
export default function Root({ children }) {
  return (
    <>
      <svg width="0" height="0" style={{ position: 'absolute' }} aria-hidden="true">
        <filter id="wc-edge" x="-20%" y="-20%" width="140%" height="140%">
          <feTurbulence type="fractalNoise" baseFrequency="0.02" numOctaves="3" seed="4" result="noise" />
          <feDisplacementMap in="SourceGraphic" in2="noise" scale="9" />
          <feGaussianBlur stdDeviation="0.5" />
        </filter>
      </svg>
      {children}
    </>
  );
}
