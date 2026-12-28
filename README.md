<h1 align="center">Klodser</h1>

<p align="center">
  A calm macOS screensaver where 2×4 bricks drop into random builds,<br>
  and the number of ways to combine them grows with every brick.
</p>

<p align="center">
  <img src="docs/klodser.jpg" width="760" alt="A build of 15 bricks floating in a room, shown in six vertical bands: black, red, yellow, blue, green and white">
</p>

<p align="center"><a href="#what-you-see">What you see</a> · <a href="#install">Install</a> · <a href="#the-numbers">The numbers</a> · <a href="#how-it-works">How it works</a></p>

*Klodser* is Danish for bricks.

## What you see

One brick hangs in an empty room. A second one drops on top of it, then a third, until there are 15. The build turns slowly, leaves, and a new one begins. Each build takes just under a minute and is picked at random, so you will hardly ever see the same one twice.

The text in the corner is always about the bricks on screen right now:

> This is one of<br>
> **8,274,075,616,387**<br>
> ways to combine 8 bricks

## Six colours, or all of them

Choose the brick colour in the screensaver's settings. The room takes the same colour, and the light in it changes too. **Multicolour** mixes all six in the white room, and bricks that touch never share a colour.

![Bricks in six colours in the white room](docs/multicolour.jpg)

| | | |
|:-:|:-:|:-:|
| ![Black bricks in a black room](docs/black.jpg)<br>Black | ![Red bricks in a red room](docs/red.jpg)<br>Red | ![Yellow bricks in a yellow room](docs/yellow.jpg)<br>Yellow |
| ![Blue bricks in a blue room](docs/blue.jpg)<br>Blue | ![Green bricks in a green room](docs/green.jpg)<br>Green | ![White bricks in a white room](docs/white.jpg)<br>White |

## Install

You need a Mac with Apple silicon, macOS 14 or newer, and Apple's command line tools (`xcode-select --install`).

```sh
git clone https://github.com/B-E-N-D-E-R/klodser.git
cd klodser
sh mac/build.sh
open mac/build/Klodser.saver
```

`build.sh` builds the screensaver, draws a few test pictures and compares them with how they should look. It installs nothing, and downloads only the font for the caption. The last line opens System Settings, which asks whether to install Klodser. Say yes, then pick Klodser in the list of screensavers. The colours are behind the **Options** button.

To remove it, right-click Klodser in the same place and choose Delete.

### In a browser

Open [`web/klodser.html`](web/klodser.html) from your copy of the repository in any modern browser. It is one file that needs no network. Move the mouse for the colour buttons, and press <kbd>F</kbd> for full screen.

## The numbers

The caption shows how many different builds are possible with that many 2×4 bricks, when all have the same colour and hold together as one piece. A build that is only turned around counts as the same one.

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

With the counts for 12 and 13 bricks hidden, a formula of the same kind predicted the one for 13 to within 0.002%. A separate simulation with random builds agreed with the number for 15 to within 0.01%.

## How it works

Everything is drawn live, so it stays sharp on large screens.

- **The show** ([`src/core.js`](src/core.js)) decides which brick lands where and when. It drops each brick onto whatever is below it, and only picks spots where you can see it land. It also lays out the caption. It is plain JavaScript: the web page runs it directly, and the screensaver runs the same file through JavaScriptCore.
- **The rooms** ([`src/rooms.js`](src/rooms.js)) hold the light. Each empty room was rendered once in Blender, lamp by lamp, and stored as a small grid of smooth curves per lamp. That is why six rooms fit in 19 KB.
- **The bricks** ([`src/shade.glsl`](src/shade.glsl)) are shaded for every pixel: soft shadows between the bricks, small shadows under the studs, light that bounces off the room, and reflections of the lamps and of the other bricks. One shader file serves both WebGL and Metal.
- **The size** of the bricks is true to life: 31.8 × 15.8 × 9.6 mm, with studs 4.8 mm wide and 1.7 mm high on an 8 mm grid, and sharp edges.
- **The floor shadow** is worked out in a small picture and then smoothed, which keeps it cheap.

### Speed

At 60 pictures a second there are 16.7 milliseconds for each picture. Measured on a Mac Studio with an M4 Max:

| Screen | Graphics time for a picture |
|---|--:|
| 1920 × 1080 | 1.4 ms |
| 3840 × 2160 (4K) | 1.8 ms |
| 5120 × 2880 (5K) | 2.6 ms |

The processor needs about 0.2 ms more. It never draws more than 60 pictures a second, also on faster screens, and larger screens than 5K get a 5K picture. It uses about 280 MB of memory for one screen, and when the screensaver ends it lets go of everything.

## What is where

| Folder | What is in it |
|---|---|
| [`src`](src) | The show, the rooms and the shader, shared by both versions |
| [`mac`](mac) | The screensaver itself, in Objective-C and Metal, and its build script |
| [`web`](web) | The browser version, and `build.py` that packs it into one file |
| [`tests`](tests) | Checks for the show, the web page and the look of both versions |
| [`tools`](tools) | A script that saves single pictures of the web version |

## Tests

```sh
# builds the screensaver, compares its pictures with the web version, measures the speed
sh mac/build.sh
# runs it in two invisible windows, ends it and starts it again
mac/build/hostcheck mac/build/Klodser.saver
# the numbers, the caption, no brick through another, every landing in sight
node tests/show.js
# uses the web page like a visitor: computer, phone and "less motion" (needs Playwright)
node tests/page.js
```

After a change, `python3 web/build.py` packs `web/klodser.html` again. After a change to the light, `node tests/look.js` writes down the new look for the Mac build to compare with.

## Credits

The caption is set in [Figtree](https://github.com/erikdkennedy/figtree) by Erik Kennedy, under the [SIL Open Font License](web/font/LICENSE).
