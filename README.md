# Omarchy Sound Recorder

Omarchy Sound Recorder is a bar widget for recording, previewing, and exporting the audio played through the default PipeWire output.

![Omarchy Sound Recorder](screenshot.png)

## Features

- Record the current default system audio output
- Preview a recording directly from the widget
- Export recordings as MP3 files
- Choose the export folder
- Select an MP3 bitrate of 128, 192, 256, or 320 kbps
- Store temporary WAV captures securely in the user cache directory

The default export location is `~/Music/Recordings`. File names use the capture date and time, for example:

```text
omarchy-audio-2026-12-27_01-42-33-669.mp3
```

## Requirements

- Omarchy
- PipeWire
- Arch Linux packages:
  - `pulseaudio-utils` — provides `parec` and `pactl`
  - `ffmpeg` — creates MP3 files
  - `mpv` — previews recordings

Install the dependencies on Arch Linux with:

```bash
sudo pacman -S pulseaudio-utils ffmpeg mpv
```

`ffmpeg` must include the `libmp3lame` MP3 encoder. It is included in the standard Arch Linux package.

## Installation

1. Create the Omarchy plugin directory if needed:

   ```bash
   mkdir -p ~/.config/omarchy/plugins
   ```

2. Clone the plugin into that directory:

   ```bash
   cd ~/.config/omarchy/plugins
   git clone https://github.com/Richerrail/Omarchy-sound-recorder.git
   ```

3. Enable the plugin on the right side of the Omarchy bar:

   ```bash
   omarchy plugin enable default.sound-recorder right
   ```

The plugin ID is defined by the `id` field in `manifest.json`. Keep the directory name and the manifest ID separate: only the manifest ID is passed to `omarchy plugin enable`.

To enable the widget on the left side instead:

```bash
omarchy plugin enable default.sound-recorder left
```

## Usage

Click the sound recorder icon in the bar to open the widget:

1. **Record** to capture the default PipeWire audio output.
2. **Stop** to end the recording.
3. **Play** to preview the captured audio.
4. **Save MP3** to export the recording.
5. **Preferences** to change the export folder or MP3 bitrate.

Temporary audio is stored at:

```text
$XDG_CACHE_HOME/omarchy/sound-recorder/current-take.wav
```

If `XDG_CACHE_HOME` is not set, Omarchy uses `~/.cache/omarchy/sound-recorder/current-take.wav`.

## Update

```bash
cd ~/.config/omarchy/plugins/Omarchy-sound-recorder
git pull
```

Reload or restart Omarchy after updating the plugin.

## Uninstall

Disable the widget and remove the plugin directory:

```bash
omarchy plugin disable default.sound-recorder
rm -rf ~/.config/omarchy/plugins/Omarchy-sound-recorder
```

## Troubleshooting

### No audio is captured

- Confirm that PipeWire is running.
- Check that the correct device is selected as the default audio output:

  ```bash
  pactl get-default-sink
  ```

- Make sure that another application is playing audio while recording.

### The MP3 export fails

Verify that the required tools are installed:

```bash
command -v parec
command -v pactl
command -v ffmpeg
command -v mpv
```

Then confirm MP3 encoding support:

```bash
ffmpeg -hide_banner -encoders | grep -i libmp3lame
```
