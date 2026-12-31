# Security

Photeligence reads people's photos, so a leak matters here more than most bugs. If you've found one, thank you.

## Tell us privately

Use [GitHub's private form](https://github.com/risadams/photeligence/security/advisories/new). If you don't have a GitHub account, write to [photeligence@risadams.com](mailto:photeligence@risadams.com) with "Security" in the subject. Please don't open an issue or a pull request about it, because those are public.

Say what you found, how to make it happen, which device and system it was on, and which commit you built. Don't send real photos of people. If the problem only shows with a certain photo, describe it first.

## What happens next

1. You'll hear back within 7 days, saying whether we can make it happen too.
2. We fix it, and tell you if that's going to take more than 90 days.
3. Once the fix is out, we say publicly what was wrong. You're credited by whatever name you like, or not at all.

One person looks after this, and there's no bounty. If you write by email, what happens to it is in [the privacy policy](docs/privacy.md#what-can-reach-us).

## Which versions get fixes

There's no release yet, so fixes go into `main`. Pull the latest and build it again.

## What we most want to hear about

- **Anything leaving the device that shouldn't.** The app has no server. It shares notes about photos through the person's own iCloud, if sharing is on, and never the photos themselves.
- **Face data** that's shared, backed up, or still there after it was deleted. The same goes for anything that "Delete everything" leaves behind and [the privacy policy](docs/privacy.md#how-to-delete-things) doesn't mention.
- **A way to make the app change or delete a photo.** It should only ever add albums.
- **A photo, or a file in iCloud,** that makes the app do something it shouldn't.
- **The website and how it's published**: [the pages](https://risadams.github.io/photeligence/), and [the workflow](.github/workflows/docs.yml) that puts them there.

## What belongs somewhere else

- A wrong guess, or a face matched to the wrong person, is an ordinary bug. [Open an issue](https://github.com/risadams/photeligence/issues/new/choose).
- A hole in Photos, iCloud or Apple's model goes to [Apple](https://security.apple.com). Tell us too if the app makes it worse.
- Something that needs your unlocked device in someone else's hands. They could open Photos.
