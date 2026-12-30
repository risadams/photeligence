// Which pages you've read, so their dabs can ink in. It's kept in this browser and goes nowhere.
// Without storage, as in some private windows, it lasts until you close the page.
import { useSyncExternalStore } from 'react';

const key = 'photeligence-docs-read';
const nothing = [];
const listeners = new Set();
let ids;

function load() {
  if (!ids) {
    try {
      const kept = JSON.parse(localStorage.getItem(key));
      ids = Array.isArray(kept) ? kept : nothing;
    } catch {
      ids = nothing;
    }
  }
  return ids;
}

function change(next) {
  ids = next;
  try {
    if (next.length > 0) {
      localStorage.setItem(key, JSON.stringify(next));
    } else {
      localStorage.removeItem(key);
    }
  } catch {
    // Nowhere to keep it.
  }
  listeners.forEach((tell) => tell());
}

const subscribe = (tell) => {
  listeners.add(tell);
  return () => listeners.delete(tell);
};

export const markRead = (id) => load().includes(id) || change([...ids, id]);
export const startOver = () => change(nothing);
/** The ids of the pages read so far. Empty until the page is in a browser. */
export const useRead = () => useSyncExternalStore(subscribe, load, () => nothing);
