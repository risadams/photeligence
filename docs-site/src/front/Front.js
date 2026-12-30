import React from 'react';
import Link from '@docusaurus/Link';
import useBrokenLinks from '@docusaurus/useBrokenLinks';
import approved from '../../../docs/img/in-photos.webp';
import looking from '../../../docs/img/proposals.webp';
import deciding from '../../../docs/img/one-proposal.webp';
import PageList from '../components/PageList';
import { pages } from '../map';
import { Stack } from './Prints';
import Table from './Table';

const steps = [
  { image: looking, alt: 'The Proposals screen, with a trip to Acadia at the top', title: 'It finds something', words: 'Four days in Maine, going by the dates and places.' },
  { image: deciding, alt: 'The trip opened up, with a button to create the album', title: 'You look it over', words: 'Leave out the blurry ones. Change the name. Or say no.' },
  { image: approved, alt: 'The trip, now an album in Photos', title: 'It’s in Photos', words: 'An ordinary album, on every device you have.' },
];

const four = [
  { id: 'ready-made', ids: ['wreath', 'pumpkins', 'trail'], title: 'It just finds them', words: 'Places you keep going back to, holidays, and things you do a lot.' },
  { id: 'trips', ids: ['camp', 'arch', 'window'], title: 'You went somewhere', words: 'A few days away from home become one album, named and dated.' },
  { id: 'describe', ids: ['sunset', 'surf', 'dogbeach'], title: 'You say it', words: '“Beach days with the dog.” It shows you what it understood.' },
  { id: 'rules', ids: ['snow', 'lift', 'skis'], title: 'You spell it out', words: 'Who, where, when, what, and what to leave out.' },
];

const never = [
  ['Upload your photos', 'Apple’s model on your device does the looking. There’s no server to send them to.'],
  ['Make an album without asking', 'You see every photo first. No yes, no album.'],
  ['Edit or delete a photo', 'It can add albums. That’s the whole list.'],
  ['Share a face', 'Face data stays on the device that made it, and never goes in a backup.'],
  ['Need an account', 'There’s nothing to sign up for and nobody to be.'],
  ['Watch what you do', 'No tracking and no analytics. The app doesn’t know how you use it, and neither do we.'],
];

export default function Front() {
  // So the build knows /#albums is a place.
  useBrokenLinks().collectAnchor('albums');
  return (
    <main>
      <Table />

      <section className="part trick" aria-labelledby="trick">
        <p className="hand kicker">that’s the whole trick</p>
        <h2 id="trick">
          Pale until you <em>say yes</em>
        </h2>
        <ol>
          {steps.map(({ image, alt, title, words }) => (
            <li key={title}>
              <span className="trick__phone">
                <span className="dab" />
                <img src={image} alt={alt} width="660" height="1435" loading="lazy" />
              </span>
              <h3>{title}</h3>
              <p>{words}</p>
            </li>
          ))}
        </ol>
      </section>

      <section className="part start" aria-labelledby="start">
        <div>
          <p className="hand kicker">four short pages</p>
          <h2 id="start">
            Start with a <em>quick look</em>
          </h2>
          <p>
            Trips are ready about as soon as you open it, because dates and places are enough for those. Holidays and activities take longer. It has
            to look at each photo, and you have a lot of photos.
          </p>
        </div>
        <ol>
          {pages
            .filter((page) => page.group === 0)
            .map(({ id, name, about }) => (
              <li key={id}>
                <Link to={`/${id}`}>
                  <strong>{name}</strong>
                  <span>{about}</span>
                </Link>
              </li>
            ))}
        </ol>
      </section>

      <section className="part four" aria-labelledby="four">
        <p className="hand kicker">it suggests, or you ask</p>
        <h2 id="four">
          Four ways to <em>make an album</em>
        </h2>
        <ul>
          {four.map(({ id, ids, title, words }) => (
            <li key={id}>
              <Stack ids={ids} />
              <h3>{title}</h3>
              <p>{words}</p>
              <Link to={`/${id}`}>{pages.find((page) => page.id === id).name}</Link>
            </li>
          ))}
        </ul>
      </section>

      <section className="part never" aria-labelledby="never">
        <p className="hand kicker">on purpose</p>
        <h2 id="never">
          What it’ll <em>never do</em>
        </h2>
        <dl>
          {never.map(([what, why]) => (
            <div key={what}>
              <dt>{what}</dt>
              <dd>{why}</dd>
            </div>
          ))}
        </dl>
        <p>
          The long version is in <Link to="/privacy">What it does with your photos</Link>.
        </p>
      </section>

      <section className="part albums" id="albums" aria-labelledby="albums-title" tabIndex={-1}>
        <p className="hand kicker">a dab inks in when you’ve read the page</p>
        <h2 id="albums-title">
          The docs, <em>in albums</em>
        </h2>
        <div className="albums__list">
          <PageList heading="h3" />
        </div>
      </section>
    </main>
  );
}
