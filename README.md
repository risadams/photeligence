<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/readme/banner-dark.webp">
  <img src=".github/readme/banner-light.webp" alt="Photeligence. Your photos, sorted by what's in them. On your own iPhone, iPad and Mac. Nothing goes into Photos until you say yes.">
</picture>

# Photeligence

Photeligence looks through your photo library on your own iPhone, iPad or Mac and suggests albums: the trip to Maine, everyone's Halloween costumes, every photo of Annie. You look each one over, leave out what doesn't belong, and say yes. Then it's an ordinary album in Photos.

**[Read the docs](https://risadams.github.io/photeligence/)** · [Build it](#build-it) · [What it does with your photos](docs/privacy.md) · [What it doesn't do yet](docs/limits.md)

| It suggests | You decide | Or you ask | Then find it again |
| :---: | :---: | :---: | :---: |
| <img src="docs/img/proposals.webp" width="180" alt="Proposals on an iPhone: three faces waiting for a name, and a trip to Acadia"> | <img src="docs/img/one-proposal.webp" width="180" alt="One proposal, a trip to Acadia, with a button that says Create album with 212 photos"> | <img src="docs/img/describe.webp" width="180" alt="A new album described as beach days with the dog, which 46 photos fit"> | <img src="docs/img/search.webp" width="180" alt="A search for dogs at the beach, with 46 photos"> |

## Why it works this way

Nobody finishes sorting twenty years of photos by hand, and the usual shortcut is to upload the lot to somebody's server. Photeligence uses the model Apple builds into your devices instead.

- **It asks first.** Every suggestion says why those photos belong together, and nothing goes into Photos until you approve it. New photos that fit an album come back as a question.
- **It never edits or deletes a photo.** It only adds albums, and [a test](Kit/Tests/KitTests/AlbumTests.swift) fails if anyone writes code that could do more. Undo an album and its photos stay where they were.
- **There's no account and no server.** Your devices share what they've worked out through your own iCloud, or not at all if you turn that off.
- **Faces are up to you.** Face matching is off until you turn it on, and face data never leaves the device that made it.

## Build it

It's at version 0.1 and isn't on the App Store yet, so for now you build it yourself. You need a Mac with Xcode 27 and [Apple Intelligence](docs/what-you-need.md) turned on.

```sh
git clone https://github.com/risadams/photeligence.git
cd photeligence
open Photeligence.xcodeproj
```

Pick an iPhone or iPad simulator and press Run. You don't need a developer account for that, and there's nothing else to install: the models and the list of places come with the code, which makes the download about 100 MB.

A new simulator has hardly any photos in it. Give it some of yours, with their dates and locations still on them so it can find the trips:

```sh
xcrun simctl addmedia booted ~/Pictures/some-photos/*.jpg
```

### On your own iPhone, iPad or Mac

The device needs iOS 27, iPadOS 27 or macOS 27, and [has to be able to run Apple Intelligence](docs/what-you-need.md#which-devices). The app shares through iCloud, and Apple wants [an active Developer Program membership](https://developer.apple.com/documentation/cloudkit/enabling-cloudkit-in-your-app) for that.

| Setting | Where | Set it to |
| :--- | :--- | :--- |
| `DEVELOPMENT_TEAM` | A new file, `Config/Local.xcconfig`. Git ignores it | Your team ID, as in `DEVELOPMENT_TEAM = ABCDE12345` |
| `PRODUCT_BUNDLE_IDENTIFIER` | The Photeligence target's build settings | An ID of your own. `com.risadams.photeligence` is taken |
| `CLOUD_CONTAINER` | The same place | An iCloud container of your own, like `iCloud.com.example.photos` |

## What it can do

| Feature | What you get |
| :--- | :--- |
| [Ready-made albums](docs/ready-made.md) | Places you keep going back to, holidays, and things you do a lot |
| [Trips](docs/trips.md) | A few days away, gathered up, named and dated |
| [Describe it](docs/describe.md) | Type “beach days with the dog” and watch the count as you go |
| [Build a rule](docs/rules.md) | Exactly who, where, when and what, and what to leave out |
| [People](docs/faces.md) | Name someone once and they get an album |
| [Your calendar](docs/calendar.md) | The recital, the reunion, and what you called them |
| [Tags and search](docs/tags.md) | See what it noted about a photo, fix it, add your own to one or a hundred |
| [Duplicates](docs/duplicates.md) | The same photo saved twice, or four tries at one shot |
| [All your devices](docs/devices.md) | They split the reading and share the answers |

![Proposals on an iPad, with the sidebar open and a trip to Acadia at the top](docs/img/ipad.webp)

It can't read videos, work in the background, or follow a description that isn't in English. It also gets things wrong, which is why it asks. [The whole list](docs/limits.md) is worth a look before you spend an evening on it.

## How it's put together

It's all Swift and SwiftUI, with no packages from anyone else. Dates and places come first because they're quick. Then Apple's model reads each photo, and a second small model has to agree before anything counts as an activity.

| Where | What's in it |
| :--- | :--- |
| [`App`](App) | The app. `Phone` has the iPhone's screens, `Wide` the ones iPad and Mac share, and `Views` what they all use |
| [`Kit/Sources/PhotoReading`](Kit/Sources/PhotoReading) | Reading a photo: Apple's model, with SigLIP 2 for the second opinion |
| [`Kit/Sources/Albums`](Kit/Sources/Albums) | Deciding what belongs together: trips, places, holidays, descriptions, rules, duplicates, tags |
| [`Kit/Sources/Faces`](Kit/Sources/Faces) | Finding faces with Apple's Vision and telling them apart with AuraFace |
| [`Kit/Sources/Sharing`](Kit/Sources/Sharing) | Passing readings and decisions between your devices |
| [`Kit/Data`](Kit/Data), [`Kit/Model`](Kit/Model) | The Python scripts that made the place list and the two models |
| [`UITests`](UITests) | Tests that tap through the app on a simulator |
| [`docs`](docs/README.md), [`docs-site`](docs-site/README.md) | The user docs, and the website made from them |
| [`tools/PhotoProbe`](tools/PhotoProbe/README.md) | A small Mac app that scores the model on your own photos |

### Run the tests

The logic is in `Kit`, and so are most of the tests:

```sh
cd Kit
swift test
```

GitHub runs those on every change to the code, and builds the app for iOS and the Mac. The ones in `UITests` need a simulator with particular photos in it. The note at the top of each file says which. For the website's tests, see [its README](docs-site/README.md#tests).

## The look

A suggestion lies on a pale wash, and your yes inks it in. The app does that, and the docs do it as you read them. The icon is the same ink with a paper P left bare in it, and it's called Dusk.

| Ink | Light | Dark | What it's for |
| :--- | :--- | :--- | :--- |
| Rose | `#CB0162` | `#E24A8A` | Tap this. It never means anything else |
| Sepia | `#8A5A3C` | `#B8875F` | Trips |
| Teal | `#1A5B6E` | `#5BA3B8` | Places |
| Plum | `#6B3A6E` | `#B183B5` | Holidays |
| Ochre | `#8A5C00` | `#D9A13F` | Activities |
| Moss | `#4D7C43` | `#7FAE6A` | People |
| Indigo | `#46508F` | `#97A3DC` | Events |
| Paper | `#FAF6EF` | `#1A1614` | Everything else sits on it |

Words are in Fraunces, counts in JetBrains Mono, and the handwriting is Caveat. It's all in [`App/Theme.swift`](App/Theme.swift).

## Help out

Fixes are welcome, in the code or the docs. [CONTRIBUTING.md](CONTRIBUTING.md) says how, and which things about the app are settled. For anything bigger than a small fix, open an issue first. Everyone here follows the [code of conduct](CODE_OF_CONDUCT.md).

## Say something

Found a bug, or a photo it got hilariously wrong? [Open an issue](https://github.com/risadams/photeligence/issues/new/choose), or write to [photeligence@risadams.com](mailto:photeligence@risadams.com) if you'd rather not do it in public. Screenshots of the app have your photos in them, so look before you post one.

If it's about security or someone's privacy, please don't post it at all. [SECURITY.md](SECURITY.md) says where to send it.

## Thanks

Town names come from [GeoNames](https://www.geonames.org), park outlines from the [National Park Service](https://www.nps.gov), and the two extra models are [SigLIP 2](https://huggingface.co/google/siglip2-base-patch16-224) by Google and [AuraFace](https://huggingface.co/fal/AuraFace-v1) by fal. The photos in these pictures are real, and the people who gave them away are [thanked by name](docs/thanks.md#the-photos).

## License

Photeligence is under the [Apache License 2.0](LICENSE). Use it, change it and share it, as long as you keep the license and the [notices](NOTICE) with it. The name isn't part of the deal, so a version of your own needs one of its own. The parts that came from other people keep [their own licenses](docs/thanks.md).
