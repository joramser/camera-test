# Camera Test Guide

## Controls

Click the bar's camera icon to open or close the panel.

- **Choose a camera:** click its title or chevron to open the named picker, or use the previous/next arrows. Numbered entries distinguish cameras with identical names.
- **Mirror the preview:** use the toggle beside the camera controls. The choice is saved to plugin settings.
- **Retry:** click the retry icon to release and recreate the capture pipeline.
- **Read a long name:** hover over a truncated camera title to see its full name.

### Keyboard

With the panel focused:

| Key | Action |
| --- | --- |
| Left / Right | Previous / next camera |
| Enter / Space | Open the camera picker |
| M | Toggle mirroring |
| R | Retry the camera |
| Escape | Close the panel |

Inside the picker, use **Up / Down** to move, **Enter / Space** to select, and **Escape** to dismiss it without closing the panel.

## Settings

| Setting | Default | Behavior |
| --- | --- | --- |
| Preferred camera | Empty | Matches part of a device name when opening the panel; falls back to the default camera if no match is found. |
| Mirror preview | On | Mirrors video horizontally; also adjustable in the panel. |

## Video & Diagnostics

The preview adapts to the video's aspect ratio, including 4:3 and portrait, within panel and screen limits.

Below it, diagnostics show delivered frame dimensions and measured incoming FPS. FPS is sampled about once per second from arriving frames and elapsed time, rather than the camera's advertised rate. Switching cameras or retrying resets diagnostics.

| Status | Meaning |
| --- | --- |
| Waiting for video | The selected camera is starting. |
| LIVE | Video frames are arriving. |
| No video received | No frame arrived within 10 seconds of startup. |
| Video stalled | No frame arrived for 3 seconds after video started. |
| Camera unavailable | No camera is connected. |

Camera errors appear in the preview and status area. Try **Retry** to restart capture; if frames resume on their own, live status returns automatically.

Devices are detected while the panel is open. Adding or removing another camera preserves the selected device. If the selected camera disappears, the plugin falls back to the preferred or default camera. Connecting a camera does not require reopening the panel.

## Local Development

From the repository root, validate the plugin:

```bash
omarchy plugin validate .
```

For local development, link the repository into Omarchy's plugin directory, enable it, and restart the shell. Create the link only if that plugin path is not already installed or linked:

```bash
ln -s "$PWD" ~/.config/omarchy/plugins/joramser.camera-test
omarchy plugin enable joramser.camera-test --section right
omarchy restart shell
```

Saved plugin changes should hot-reload. If they do not appear, run `omarchy restart shell` again.
