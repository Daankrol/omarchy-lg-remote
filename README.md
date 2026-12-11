# LG TV Remote for the Omarchy bar

![The LG TV Remote panel](preview.png)

A bar widget that remote-controls an LG webOS TV (built for an OLED C4) over the TV's local network API. No cloud, no extra packages: `bin/tvctl` is plain Python.

- **Panel:** power, D-pad with OK / back / home / settings / info, playback, volume with mute, one-step − / + buttons and a slider (with a soundbar on HDMI ARC the slider steps there one click at a time), your launcher apps (in the TV's home order) and HDMI inputs, plus a box that types into the TV's on-screen keyboard.
- **Keyboard** while the panel is open: arrows, Enter = OK, Backspace = back, H home, S settings, I info, + / − volume, M mute, P play, K pause, , / . rewind / forward, 0–9 digits, T to type, O to turn on, Esc to close.
- **Turning on** uses Wake-on-LAN, so enable *Settings › General › Devices › Turn on via Wi-Fi* (or "Mobile TV On") on the TV.
- Connects only while the panel is open (and for a minute after). Nothing runs or polls otherwise.

## Install

```
omarchy plugin add https://github.com/Daankrol/omarchy-lg-remote.git --enable
```

Switch the TV on, click the remote icon in the bar, press **Find & pair TV** and accept the prompt on the TV.

Dependencies: `python3` (standard library only) and `ip` (iproute2), both part of Omarchy. The TV and the computer need to be on the same network. Tested with an LG OLED C4 (webOS 24). Other LG webOS TVs use the same API and probably work, but are untested.

## Remove

```
omarchy plugin remove daankrol.lgremote
rm -r ~/.config/lg-remote    # forget the TV and its pairing key
```

## Setup from a terminal (optional)

```
bin/tvctl find            # list TVs on the network
bin/tvctl pair [IP]       # or press "Find & pair TV" in the panel; saves ~/.config/lg-remote/config.json
```

Hotkey: bind `omarchy-shell shell toggle daankrol.lgremote`.

## CLI

```
tvctl status | on | off | key UP ENTER ... | volume up|down|N | mute [on|off]
tvctl apps | inputs | launch APP_ID | input HDMI_1 | type TEXT | toast TEXT | screen on|off
tvctl serve   # commands on stdin, state as JSON lines (used by the widget)
node tests/model.test.js
```

## License

MIT, see [LICENSE](LICENSE).
