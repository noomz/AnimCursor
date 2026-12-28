# AnimCursor

Turn your Mac's pointer into a small animated friend. It walks where you point, waves when you right-click and naps when you stop.

![Mochi, Snow, Anya, Biscuit, Mali, Puff and Twinkle in both looks](docs/characters.png)

- **Really 3D.** Characters turn, look around and walk toward you or away from you.
- **Two looks.** Choose Soft toy or Cartoon.
- **Bring a friend.** Two characters can walk together.
- **Paw prints.** Turn on **Settings > General > Leave paw prints** and cats and dogs leave a fading trail.
- **Use your own art.** Drop in a PNG or a GIF, and the app makes it move.
- **Stays out of your way.** Characters step aside so that they never sit on the point you click.
- **Free and open source.** No account and no tracking. The only network use is the update check, and the app asks first.

AnimCursor needs macOS 14 or later. It does not need Accessibility or Screen Recording access.

## Install

1. Download the `.dmg` file from the [latest release](https://github.com/noomz/AnimCursor/releases/latest).
2. Open it, then drag AnimCursor to Applications.

The app is signed and notarized by Apple. It has no Dock icon. Look for the pointer icon in the menu bar.

### Build from source

You need Xcode 16 or later.

```sh
git clone https://github.com/noomz/AnimCursor.git
cd AnimCursor
scripts/build-app.sh
open build/AnimCursor.app
```

## What they do

| You | They |
|---|---|
| Move | Follow the pointer |
| Click | Pat with a paw |
| Right-click | Stand up and wave |
| Hold and drag | Hold on to the pointer |
| Scroll | Knead |
| Shake the pointer | Get dizzy |
| Stop for a moment | Cats wash their face |
| Stop for a while | Fall asleep |

To play, choose **Throw Yarn Ball** from the menu bar icon. You can knock the ball along with the pointer.

By default, the character replaces the pointer, and a dot marks the exact point where clicks land. To keep your pointer, open **Settings > General** and choose **Walks beside the pointer**.

## The characters

Mochi, Biscuit the dog, Puff the cloud and Twinkle the star are made up. Snow and Anya are real cats. Mali is a Khao Manee, a white Thai cat with one blue eye and one amber eye.

## Use your own character

Open **Settings** and drop a file on the **Characters** tab:

| File | Result |
|---|---|
| PNG | The app moves the picture for you: it hops, squashes, sways and spins. |
| GIF or animated PNG | Your animation plays when the character is idle. The app adds the other moves. |
| `.animcursor` folder | You draw some or all of the moods, from up to eight directions. |

[Make a character](docs/CHARACTERS.md) describes the folder format. [Examples/Snowy.animcursor](Examples/Snowy.animcursor) is a complete one to copy.

## Know the limits

macOS has no public way to hide the pointer while another app is in front. AnimCursor uses a private system call for that. As a result:

- AnimCursor cannot be in the Mac App Store.
- A future macOS version can remove the call. In that case, the character walks beside the pointer.

If AnimCursor quits or crashes, macOS shows your pointer again.

## Contribute

| Folder | Contents |
|---|---|
| `Sources/AnimCursorCore` | Movement, moods, poses and the sprite format |
| `Sources/AnimCursorToys` | The 3D characters: one Metal shader and its renderer |
| `Sources/AnimCursor` | The app: overlay, menu and settings |
| `Sources/animcursor-art` | Draws the icon, the picture above, the example and the website's pictures |
| `site` | The website, [animcursor.noomz.space](https://animcursor.noomz.space) |

Run the tests with `swift test`. After you change a character, run `swift run animcursor-art moods moods.png` to see it in every mood, and `swift run animcursor-art all` to update the pictures. [Update the website](docs/RELEASING.md#update-the-website) covers the pictures in `site`.

Send only art that you made or that you may share under CC0.

## License

The code is under the [MIT License](LICENSE). The characters' designs and the example pack are in the public domain under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). Updates use [Sparkle](https://sparkle-project.org).
