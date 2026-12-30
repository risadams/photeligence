import React from 'react';
import { photos } from './library';

// Where each photo is on the sheet in src/img/prints.webp, which has eight across and five down.
const spot = Object.fromEntries(
  photos.map(({ id }, at) => [id, { backgroundPosition: `${((at % 8) / 7) * 100}% ${(Math.floor(at / 8) / 4) * 100}%` }]),
);

export const Print = ({ id }) => (
  <span className="print">
    <span className="print__photo" style={spot[id]} />
  </span>
);

/** Three prints on a pale wash. */
export const Stack = ({ ids }) => (
  <span className="stack" aria-hidden="true">
    <span className="dab" />
    {ids.map((id) => (
      <Print key={id} id={id} />
    ))}
  </span>
);
