# Haptic Typing

A Mac menu bar app that taps the trackpad's haptic motor while you type. It never uses the speakers: even
the beeps come from the motor.

Inspired by [NO SPEAKER](https://github.com/os6/nospeaker), which showed how far the motor can be driven, and
[Klack](https://tryklack.com).

**[Download for Mac](https://github.com/nassifdu/haptic-typing/releases/latest)** · [Support it](#support) · [@dubisbuilds on X](https://x.com/dubisbuilds)

![The Haptic Typing window: presets on the left, a drawn keyboard, and the wave each key plays](docs/screenshot.png)

## Install

Needs macOS 14 or later and a Force Touch trackpad: a MacBook's, or a Magic Trackpad 2 or newer. Only tested on one
MacBook (Mac17,3, macOS 27.2) so far.

1. Download the disk image from the [latest release](https://github.com/nassifdu/haptic-typing/releases/latest), open
   it and drag Haptic Typing to Applications.
2. Open it. This version isn't notarized by Apple, so macOS blocks it the first time. Go to System Settings > Privacy &
   Security, scroll down and click **Open Anyway**. If you'd rather not, [build it yourself](#build-it).
3. It works inside its own window straight away. To feel typing in every app, click **Open Input Monitoring** and turn on Haptic Typing.

## Use it

There are 35 presets: Keyboards, Materials, Rhythm, Reactive, Boops and beeps, and Tunes. Open the window and type
anything, or click a key on the drawn keyboard.
Keys that do nothing in the current preset are faded, and the drawn trackpad shows the last key's wave.

The settings under the keyboard apply to every preset. **Tap on** chooses key down, key up or both. A preset that was
only written one way gets a softer version of itself for the other.

These shortcuts work in any app:

| Shortcut | |
|---|---|
| ⌃⌥⌘ ← → | Previous or next preset |
| ⌃⌥⌘ H | Haptics on or off |

From the command line: `swift run haptic list`, `swift run haptic play boop knock`, `swift run haptic all`

## Write a preset

Presets live in [Library.swift](Sources/HapticCore/Library.swift), one entry each:

```swift
make(.materials, "knock", "Knock", "door.left.hand.closed", "Knuckles on a door.",
     [hit(42, 5, sine(190, 0.22, 8))])
```

The fourth value is the preset's icon, an [SF Symbol](https://developer.apple.com/sf-symbols/) from macOS 14 or earlier.
`hit` is a thump (strength, length in ms) and can carry tones. `hum` is tones alone, for anything softer than the
lightest thump. `at:` delays a pulse to build patterns, `up:` is the key's release, and `keys:` gives Space, Return,
Delete, modifiers or either hand their own feel. `note` is a pitch that can slide and fade, `chord` is two at once, and
`voices:` gives letters different versions, picked by column, by position in the word, or at random.

What the motor accepts, read from MultitouchSupport on macOS 27.2 and checked by the tests:

- **Thump:** 14 to 70. Presets stop at 62, the level of Apple's own hardest click. Anything under 14 is raised to 14.
- **Tones:** up to five per pulse, at most 10.6 ms each. Longer notes are several pulses back to back.
- **Pitch:** 24,000 Hz divided by a whole number, 94 Hz and up. 400, 500, 600, 667, 800, 889, 1000, 1200, 1333, 1600 and
  2000 Hz all fit, which is an in-tune major pentatonic scale. nospeaker measured the motor loudest near 850 to 1,000 Hz.
- **Felt or heard:** fingertips are most sensitive around 250 Hz and fade out by about 500 Hz. Beeps above that get a
  small thump underneath so there's still something to feel.
- Each call takes about 4 ms.

## Good to know

- **Privacy:** it uses each key's position to pick a feel. Nothing about what you type is stored or sent.
- MultitouchSupport is a private framework, so a macOS update could break this, and it can't go on the App Store.
- The motor is a physical part and makes a faint tap of its own, more so on the heavy presets. The boops and beeps
  are meant to be heard, and they ignore the Mac's volume. The strength slider is their volume.

## Support

Haptic Typing is free. To help it along, star this repository, tell a friend who types a lot, or say hello to
[@dubisbuilds](https://x.com/dubisbuilds) on X, where I post the apps I vibecode. Bugs and preset ideas are welcome in
[Issues](https://github.com/nassifdu/haptic-typing/issues).

## Build it

Needs Xcode.

```bash
./scripts/build.sh run
```

```bash
swift test
```

To make the disk image for a release, set the version in `Resources/Info.plist` and run:

```bash
./scripts/build.sh release
```

With a Developer ID certificate in the keychain it's also signed and notarized. Without one, macOS blocks the app on other
Macs until the user allows it under System Settings > Privacy & Security.
