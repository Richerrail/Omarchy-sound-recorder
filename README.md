# Sound Recorder for Omarchy

A bar widget that captures the current default PipeWire output to a temporary WAV, then plays it or exports it as an MP3. Default export folder: `~/Music/Recordings`.

![Sound Recorder for Omarchy](screenshot.png)

Click the bar icon to open Record, Stop, Play, Save MP3 and Preferences. The output folder is editable; MP3 bitrate cycles through 128, 192, 256 and 320 kbps. Temporary captures are stored under the user's cache directory with private permissions.

Dependencies: `parec`, `pactl`, `ffmpeg` with `libmp3lame`, and `mpv` for playback.

Install: cd ~./.config/omarchy/plugins && git clone https://github.com/Richerrail/Omarchy-sound-recorder.git

Change the "Default id" by your own, exemple: id= peter123--­> peter123.sound-recorder in the manisfest.json and in the command to enable:

Enable with:

```sh
omarchy plugin enable "Default id".sound-recorder right
```
