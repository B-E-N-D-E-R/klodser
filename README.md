<h1 align="center">Klodser</h1>

<p align="center">
  A calm macOS screensaver where 2×4 bricks drop into random builds,<br>
  and the number of ways to combine them grows with every brick.
</p>

<p align="center">
  <img src="docs/klodser-film.webp" width="760" alt="A build growing brick by brick in a room, changing from black to red, yellow, blue, green, white and then all colours together">
</p>

<p align="center"><a href="#what-you-see">What you see</a> · <a href="#install">Install</a> · <a href="#the-numbers">The numbers</a> · <a href="#how-it-works">How it works</a></p>

## What you see

*Klodser* is Danish for bricks. One brick hangs in an empty room. A second one drops on top of it, then a third, until there are 15. The build turns slowly, floats up out of view, and a new one begins. Each build takes just under a minute and is random.

> **Fun fact:** showing every way to combine 15 bricks, one after the other, would take about 1,600,000,000,000,000,000,000 years. That is more than 100 billion times the age of the universe. Klodser can run non-stop for more than a year before it shows the same build twice.

The caption in the corner always describes the bricks on screen right now:

> This is one of<br>
> **8,274,075,616,387**<br>
> ways to combine 8 bricks

## Six colours, or all of them

Choose the brick colour in the screensaver's options. The room takes a different shade of the same colour, so the bricks stand out. **Multicolour** mixes all six in the light grey room, and bricks that touch never share a colour.

![Bricks in all six colours in the light grey room](docs/multicolour.jpg)

| | | |
|:-:|:-:|:-:|
| ![Black bricks in a dark grey room](docs/black.jpg)<br>Black | ![Red bricks in a red room](docs/red.jpg)<br>Red | ![Yellow bricks in a yellow room](docs/yellow.jpg)<br>Yellow |
| ![Blue bricks in a blue room](docs/blue.jpg)<br>Blue | ![Green bricks in a green room](docs/green.jpg)<br>Green | ![White bricks in a light grey room](docs/white.jpg)<br>White |

## Install

You need a Mac with an Apple chip (M1 or newer) and macOS 14 or newer. Klodser has been tested on macOS 27.

1. **[Download Klodser.zip](https://github.com/B-E-N-D-E-R/klodser/releases/latest/download/Klodser.zip)** and double-click it to unpack it, if your browser has not already done so.
2. Double-click `Klodser.saver`. System Settings opens and asks whether to install it. Say yes.
3. In System Settings, go to **Wallpaper**, click **Screen Saver…** and choose **Klodser**.
4. Click **Options…** to choose the colour of the bricks.

macOS will probably block Klodser the first time, during step 2 or 3. The next section explains what to do.

### If macOS blocks it

macOS checks everything you download, and warns when the maker is not registered with Apple. Klodser is not, so you will probably see a message that `Klodser.saver` was not opened because Apple could not verify it. To allow it, do this once:

1. Click **Done** in the message, not **Move to Trash**.
2. Open System Settings, click **Privacy & Security** and scroll down until you see that Klodser was blocked.
3. Click **Open Anyway**, confirm, and enter your Mac's password if it asks. The button is there for about an hour after the message. If it is gone, open Klodser again to get it back.
4. Go back to the step you were at and try again. If macOS asks once more, choose to open it.

Only do this for software you trust. All the code is here for anyone to read, and you can also build Klodser yourself, which avoids the message.

### Build it yourself

Open the Terminal app and install Apple's free command line tools with `xcode-select --install`. When they are installed, paste these lines:

```sh
git clone --depth 1 https://github.com/B-E-N-D-E-R/klodser.git
cd klodser
sh mac/build.sh && open mac/build/Klodser.saver
```

`build.sh` downloads the caption font, builds the screensaver and checks a few test frames. The last line opens System Settings, which asks whether to install Klodser.

### Remove it

In the Finder, choose **Go > Go to Folder…**, type `~/Library/Screen Savers` and move `Klodser.saver` to the Trash.

### In a browser

Open [`web/klodser.html`](web/klodser.html) from your copy of the repository in a modern browser. It is a single file and works offline. Move the mouse to show the colour buttons, and press <kbd>F</kbd> for full screen.

## The numbers

The caption shows how many different builds are possible with that many 2×4 bricks, when all are the same colour and joined in one piece. Rotated copies count as the same build.

| Bricks | Ways to combine them |
|--:|--:|
| 2 | 24 |
| 3 | 1,560 |
| 4 | 119,580 |
| 5 | 10,166,403 |
| 6 | 915,103,765 |
| 7 | 85,747,377,755 |
| 8 | 8,274,075,616,387 |
| 9 | 816,630,819,554,486 |
| 10 | 82,052,796,578,652,749 |
| 11 | 8,364,925,094,730,088,313 |
| 12 | 863,071,731,980,723,687,036 |
| 13 | 89,954,228,555,531,380,536,027 |
| 14 | about 9,456,800,000,000,000,000,000,000 |
| 15 | about 1,001,600,000,000,000,000,000,000,000 |

The counts for 2 to 13 bricks are exact and come from [OEIS A112389](https://oeis.org/A112389). The list stops there, so 14 and 15 are estimates, and the caption then says "one of about". They come from a formula fitted to the exact counts:

$$\text{builds}(n) \approx 0.0054558 \times \frac{117.2775^n}{n^{1.5}} \times e^{-0.3747/n + 0.3132/n^2}$$

As a check, a formula of the same kind, fitted without the counts for 12 and 13 bricks, came within 0.002% of the exact count for 13. A separate simulation with random builds agreed with the estimate for 15 to within 0.01%.

## How it works

Everything is rendered in real time, so it stays sharp on large screens.

- **The animation** ([`src/core.js`](src/core.js)) decides which brick lands where and when, and only picks spots where you can see it land. It also lays out the caption. It is plain JavaScript: the browser version runs it directly, and the screensaver runs the same file through JavaScriptCore.
- **The rooms** ([`src/rooms.js`](src/rooms.js)) hold the baked lighting. Each empty room was rendered once in Blender, light by light, and stored as a small grid of spline values per light, so all six rooms fit in 17 KB.
- **The bricks** ([`src/shade.glsl`](src/shade.glsl)) are shaded per pixel: soft shadows between the bricks, small shadows under the studs, light bouncing off the room, and reflections of the lights and the other bricks. One shader file serves both WebGL and Metal.
- **The size** of the bricks is true to life: 31.8 × 15.8 × 9.6 mm, with studs 4.8 mm wide and 1.7 mm high on an 8 mm grid.
- **The floor shadow** is rendered at low resolution and then blurred, which keeps it fast.

### Performance

At 60 FPS, each frame has a budget of 16.7 ms. Measured on a Mac Studio with an M4 Max:

| Resolution | GPU time per frame |
|---|--:|
| 1920 × 1080 | 1.3 ms |
| 3840 × 2160 (4K) | 1.7 ms |
| 5120 × 2880 (5K) | 2.3 ms |

The CPU needs another 0.1 to 0.2 ms. The frame rate is capped at 60 FPS, even on faster displays, and the resolution at 5K. With one display, Klodser uses about 280 MB of memory.

## Project structure

| Folder | Contents |
|---|---|
| [`src`](src) | The animation, the rooms and the shader, shared by both versions |
| [`mac`](mac) | The screensaver itself, in Objective-C and Metal, its build script, and `film.sh`, which renders the film |
| [`web`](web) | The browser version, and `build.py`, which packs it into one file |
| [`tests`](tests) | Tests for the animation, the browser version and the look of both versions, and `shot.js`, which saves single frames |

## Tests

```sh
# builds the screensaver, compares its frames with reference values, measures performance
sh mac/build.sh
# starts and stops the screensaver in invisible windows, checks the preview and the options
# (keep the display awake and unlocked)
mac/build/hostcheck mac/build/Klodser.saver
# checks the numbers, the caption, that no bricks collide and that every landing is visible
node tests/show.js
# tests the browser version on desktop, on a phone and with reduced motion (needs Playwright)
node tests/page.js
```

After a change, run `python3 web/build.py` to rebuild `web/klodser.html`. After a change to the lighting, run `node tests/look.js` to update the reference values the Mac build compares with.

## Credits

- **Idea and direction:** Jens Nørgaard-Offersen
- **Code:** Claude by Anthropic
- **Caption font:** Figtree by Erik Kennedy

## Licence

The code is available under the [MIT License](LICENSE). The caption font is under the [SIL Open Font License](web/font/LICENSE).

## Disclaimer

This is an independent project. It is not affiliated with, sponsored, authorised or endorsed by the LEGO Group. LEGO® is a trademark of the LEGO Group.
