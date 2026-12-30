# PhotoProbe

A small Mac test that answers two questions before we build the app: how good are the built-in model's tags on real photos, and how long would a whole library take?

It needs macOS 27, Apple Intelligence turned on, and Xcode 27.

```sh
./run.sh
```

Pick a sample size and press Start. macOS asks for access to Photos the first time, and again after each rebuild.

## What it does

- Samples evenly across the whole library, oldest to newest.
- Reads each photo with Apple's on-device model, and asks the Vision classifier for a second opinion.
- Keeps an activity tag only when SigLIP 2, a second small model, sees it too. The report lists the ones it dropped.
- Samples only photos with a location by default. That skips most saved images, which otherwise crowd out camera photos.
- Uses the copies already on this Mac, and says why when there isn't one. Turn on "Download missing photos from your iCloud" to have Photos fetch the rest. That can use disk space and data.
- Never changes your photos and sends nothing anywhere.

## The report

The report holds your photos, so it's saved outside this repo, in `~/Library/Application Support/PhotoProbe/`, in a folder only you can open. Mark the wrong tags and it keeps score. The summary lines at the top are only counts, so they're safe to share. Delete the folder when you're done.

## The second model

`Kit/Sources/PhotoReading/Resources/siglip2.mlpackage` is the image half of [SigLIP 2](https://huggingface.co/google/siglip2-base-patch16-224) by Google, converted to Core ML and compressed to 4 bits. It's under the Apache 2.0 licence, in `Kit/Model/LICENSE-siglip2.txt`. `Kit/Model/convert.py` makes it again, and is where the wording for each activity lives.

## Without Photos

```sh
swift run -c release PhotoProbe --folder ~/some/images --limit 50 --out /tmp/probe
swift test
```
