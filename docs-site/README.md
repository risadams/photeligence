# The docs site

This folder turns the pages in [`../docs`](../docs) into a website. The pages are plain Markdown that also reads properly on GitHub, so there's one copy of the docs and two places to read it.

It's built with [Docusaurus](https://docusaurus.io/). It needs Node.js 22.12 or later.

## Run it

```sh
npm ci
npm start
```

`npm start` shows the site at `http://localhost:3000/photeligence/` and reloads as you edit a page. To see it as it's published:

```sh
npm run build
npm run serve
```

A build stops on a dead link, a link to a heading that isn't there, a picture that's missing, and a page that isn't on the map.

## The idea

In the app, a suggestion isn't an album until you say yes. The site works the same way: anything suggested lies on a pale wash, and a yes inks it in. That's the albums on the front page, the dab beside each page as you read it, and the two suggestions at the end of a page. Use the wash for that and nothing else.

Which pages someone has read is kept in their browser, in `localStorage`. It isn't sent anywhere, and "Start over" clears it.

## Add or move a page

1. Write the page in `../docs`, with a `# Title` and one paragraph under it. The site dips words in *italics* in a heading in Dusk.
2. Add it to [`src/map.js`](src/map.js), where a reader would look for it. If `npm start` is running, stop it and start it again, since it reads the map only once.
3. Add it to [`../docs/README.md`](../docs/README.md), which is the list for people reading on GitHub.

The search reads the pages themselves. The `also` words in `src/map.js` are for things people might type that the page doesn't say.

## What a page can hold

All of it is ordinary Markdown. [`src/markdown/blocks.js`](src/markdown/blocks.js) turns these into something more on the site:

| To get | Write |
| :--- | :--- |
| Screenshots on a wash, with a handwritten caption | One or two pictures on a line, then a line in italics right under them |
| A note | `> [!NOTE]`, with its title in bold on the next line |
| Something still to be filled in | `[like this]`, as code |

Type straight apostrophes. The site makes them curly.

## The photos

The forty on the front page are one picture, `src/img/prints.webp`: eight across and five down, 360 by 270 each, in the same order as the list in [`src/front/library.js`](src/front/library.js). That list also says when, where, who and what's in each one, and the front page sorts by it. To swap a photo, put the new one in the same place on the sheet and change its line.

[`src/front/photos.json`](src/front/photos.json) says which file on [Wikimedia Commons](https://commons.wikimedia.org) each photo came from, who took it and on what terms, for the front page and for the pictures of the app. The same credits are on [the thanks page](../docs/thanks.md), and a test fails if one is missing.

Three rules for new ones:

- **CC0 or public domain only.** Today's [Unsplash license](https://unsplash.com/license) is fine for a website, but it isn't CC0. The Unsplash photos here are from before it changed in 2017.
- **Nobody recognizable who's alive.** This app sorts faces, and a stranger didn't agree to be the example. Backs, silhouettes and people from the 1800s are fine.
- **Tag what's in the picture**, not what you know about it. The app can't tell either.

The pictures of the app, in `../docs/img`, are the app's own screens showing those photos instead of anyone's library.

## Publishing

[`.github/workflows/docs.yml`](../.github/workflows/docs.yml) builds the site for every pull request that touches the docs. It publishes to GitHub Pages, from a `gh-pages` branch, only when the repository variable `PUBLISH_DOCS` is `true`, and never while the privacy policy still has blanks. To turn publishing on:

1. Fill in the blanks in [`../docs/privacy.md`](../docs/privacy.md). They're the four things in square brackets.
2. In the repository's settings, add the variable `PUBLISH_DOCS` with the value `true`.
3. Run the workflow by hand, or push a change to the docs to `main`. It makes the `gh-pages` branch.
4. Under Pages, choose "Deploy from a branch" and pick `gh-pages`.

The address is set in [`docusaurus.config.js`](docusaurus.config.js) as `url` and `baseUrl`.

## Tests

```sh
npm test
```

They cover the sorting on the front page and where its photos land, the search on the real pages, the Markdown in the table above, and the list for GitHub.
