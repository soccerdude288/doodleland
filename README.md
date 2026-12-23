# Doodleland

<img src="Doodleland/Doodleland/Assets.xcassets/AppIcon.appiconset/icon-1024.png" width="96" alt="Doodleland app icon">

An iPad coloring app for little kids. Tap a picture, pick a color and scribble. In
Little mode, the color stays inside the lines on its own.

It's a personal project, not an App Store app.

## What it does

- **29 pages to color** in six themes: animals, food, cars, sea, space and dinosaurs.
- **Eight tools:** crayon, pencil, marker, paint, rainbow, glitter, fill and eraser.
  There are 12 colors, three sizes and an undo button.
- **Two modes.** Little mode keeps each stroke inside the shape where it started. Big
  mode lets you color anywhere.
- **Make a page.** Draw a new page with a finger and a few stamps, or turn a photo into
  line art.
- **Stickers and a gallery.** Finishing a page earns a sticker, and the art goes into My
  Art. Half-colored pages are saved and picked up again later.
- **A grown-up check.** Switching to Big mode or adding a photo asks a multiplication
  question first. It slows a young child down. It isn't real security.

## How it's built

Swift, SwiftUI and Core Graphics, for iPadOS 17 and later, landscape only. There are no
third-party packages, and no image or sound files apart from the app icon.

- **Pages are vector paths.** `Pages.swift` describes each picture as a list of regions,
  and `Geometry.swift` turns SVG-style path strings into shapes.
- **Coloring is raster.** `ColoringEngine.swift` draws strokes into a bitmap and clips
  them to the current region.
- **"Done" is forgiving.** A brushed region counts once a little over half of it is
  covered. Most pages are finished at 85% of their regions; pages with three or fewer
  need them all. These rules are in `EngineLogic.swift`, away from the drawing code, so
  they can be tested.
- **Photos become pages** by shrinking the photo, turning it black and white with an
  automatic (Otsu) threshold, and closing small gaps so the fill tool doesn't leak.
- **Sound is synthesized.** `Audio.swift` generates the effects and music while the app
  runs.

## Privacy

The app makes no network requests and doesn't use the camera or microphone. Photos come
from Apple's photo picker, so the app only sees the picture that was chosen. Pages, art
and stickers stay in the app's own storage on the iPad.

## Build and test

You need a recent Xcode (16 or later). Open `Doodleland/Doodleland.xcodeproj`, choose an
iPad simulator and run.

To use a real iPad, copy `Doodleland/Config/Local.example.xcconfig` to
`Doodleland/Config/Local.xcconfig` and fill in your own bundle ID and Apple team ID. Git
ignores that file.

To run the unit and UI tests, use an iPad simulator you have installed:

```sh
xcodebuild test -project Doodleland/Doodleland.xcodeproj -scheme Doodleland \
  -destination 'platform=iOS Simulator,name=iPad (A16)'
```

The unit tests cover path parsing, clipping, flood fill, progress rules and saving. The
UI tests tap through the main screens.

## Limits

- Busy or dark photos make messy pages. Simple pictures with clear outlines work best.
- Pages you draw or import can't be deleted in the app yet.
- Leaving the page maker without saving loses the drawing.
- There is no way to share or export finished art.

## License

[MIT](LICENSE)
