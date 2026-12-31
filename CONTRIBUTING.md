# Contributing

Thanks for wanting to help. Photeligence is one person's project, so this page is short and there isn't much process. [The README](README.md#build-it) says how to build it.

You don't have to write code. A clear bug report helps, and so does a fix to [the docs](docs/README.md).

- **Something's broken, or you have an idea:** [open an issue](https://github.com/risadams/photeligence/issues/new/choose).
- **It's about security or someone's privacy:** don't open an issue. [SECURITY.md](SECURITY.md) says where to send it.
- **You'd rather not do it in public:** write to [photeligence@risadams.com](mailto:photeligence@risadams.com).

Everyone here follows the [code of conduct](CODE_OF_CONDUCT.md).

## Before you write code

A small fix can go straight to a pull request. For anything bigger, open an issue first and wait for a reply, so you don't spend a weekend on something that won't go in.

These are settled, and a change that breaks one won't be merged:

- **It never edits or deletes a photo.** The app only adds albums. [A test](Kit/Tests/KitTests/AlbumTests.swift) looks for code that could do more.
- **It asks first.** Nothing goes into Photos until the person says yes, and that includes new photos for an album they already have.
- **Photos are read on the device.** There's no server, no account and no outside service. The only place the app sends anything is the person's own iCloud, and face data doesn't even go there.
- **Face matching stays off** until the person turns it on.

There are no packages from anyone else in the app, so ask before you add one. A model, a font or a list of places has to come with terms that let anyone use it for anything, and it has to be credited in [NOTICE](NOTICE), on [the thanks page](docs/thanks.md) and in the app.

## Make the change

1. Fork the repository and make a branch.
2. Change one thing. Two fixes are easier to look at as two pull requests.
3. Add a test, if it's something `Kit` can test.
4. Run the tests for the part you changed.
5. Open a pull request into `main` that says what's different and why.

Write a commit message as a plain sentence that says what it does, like "Fix the cursor, iPad arrow keys, and shifting photos".

### Tests

| If you changed | Run | It needs |
| :--- | :--- | :--- |
| `Kit`, or anything in `App` | `swift test --package-path Kit` | A Mac with Xcode 27 |
| `tools/PhotoProbe` | `swift test --package-path tools/PhotoProbe` | The same |
| `docs` or `docs-site` | `npm ci`, `npm test` and `npm run build`, in `docs-site` | Node.js 22.12 or later |
| A screen | The tests in `UITests` that cover it | A simulator with particular photos in it. The note at the top of each file says which |

GitHub runs the first three on every pull request that touches those folders, and builds the app for iOS and the Mac. It can't run `UITests`, so say in the pull request whether you did.

If you changed a screen, look at it on an iPhone, an iPad and a Mac, in light and dark, and with larger text. iPad and Mac share theirs.

### Words and colors

- The app talks like a person: contractions, US spelling, no em dashes and no emoji.
- Rose means "tap this" and nothing else. [The README](README.md#the-look) lists the other colors.
- If people will notice the change, update the page in `docs` that covers it.

### Photos

Don't put your own photos, or anyone else's, in an issue, a test or a pull request unless everyone in them is fine with that. Pictures for the docs have [rules of their own](docs-site/README.md#the-photos).

Your Apple team ID belongs in `Config/Local.xcconfig`, which Git ignores. Check that it, your bundle ID and your iCloud container aren't in your change.

## Who owns what

Photeligence is under the [Apache License 2.0](LICENSE). What you send in goes out under the same license, as its section 5 says, and it has to be yours to give. There's nothing to sign.
