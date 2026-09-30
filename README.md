# Camera Test

Camera Test is an Omarchy Shell bar widget for previewing and verifying connected cameras.

## Features

- Live camera preview from the Omarchy bar
- Switching between connected cameras with the panel controls or arrow keys
- Named camera picker opened from the camera title
- Delivered frame dimensions and measured incoming frame rate
- Preview aspect ratio adapts to the video within panel and screen limits
- Mirrored preview toggle directly in the panel, saved to plugin settings
- Full camera-name tooltip when the panel title is truncated
- Preferred-camera selection by matching part of the device name
- Live frame, stalled video, and camera error status
- Startup timeout and retry control for cameras that do not produce video
- Camera selection preserved by device ID when connected devices change
- Cleaner display names for UVC devices that repeat their product name

## Install

```bash
omarchy plugin add https://github.com/joramser/camera-test.git --enable --yes
```

View this plugin in the [Omarchy plugin directory](https://plugins.omarchy.org/plugin.html?id=joramser.camera-test).

The widget defaults to the right section of the bar. Click the camera icon to open or close the preview.

Use the toggle beside the camera controls to turn preview mirroring on or off. The choice is saved and also appears in the plugin's **Mirror preview** setting. Hover over a truncated camera title to see its full name.

The status turns live when video frames arrive. If no frame arrives within 10 seconds of starting the camera, or video stops for 3 seconds, the panel shows a diagnostic message and a **Retry camera** button. Retry releases and recreates the capture pipeline. Video that resumes automatically restores the live status.

Connected cameras are detected while the panel is open. Adding or removing another camera preserves the selected device; if the selected camera disappears, the plugin falls back to the preferred or default camera.

Click the camera title or its chevron to choose a camera by name. The numbered list corresponds to the camera counter and helps distinguish devices with identical names. The preview adapts to the arriving video's aspect ratio, including 4:3 and portrait video, while staying within the available panel space.

Below the status, diagnostics show the delivered frame dimensions and the observed incoming frame rate. FPS is sampled about once per second using the number of frames actually received and the elapsed time; it is not the camera's advertised frame rate. Diagnostics reset when switching cameras or retrying.

## Keyboard Controls

With the panel focused:

| Key | Action |
| --- | --- |
| Left / Right | Previous / next camera |
| Enter / Space | Open the named camera picker |
| M | Toggle preview mirroring |
| R | Retry the selected camera |
| Escape | Close the panel |

Inside the camera picker, use Up / Down to move, Enter / Space to select, and Escape to dismiss the picker without closing the panel.

## Remove

```bash
omarchy plugin remove joramser.camera-test --yes
```

## Requirements And Privacy

Camera Test requires Omarchy Shell and Qt Multimedia, both provided by Omarchy. It has no additional package, service, network, installer, or elevated-privilege requirements.

The plugin accesses the camera selected through Qt Multimedia while its panel is open. It does not record, save, or transmit camera frames. Closing the panel destroys the capture pipeline and releases the camera device.

## Development

Validate the plugin from its repository root:

```bash
omarchy plugin validate .
```

For local development, link the repository into Omarchy's plugin directory and restart the shell:

```bash
ln -s "$PWD" ~/.config/omarchy/plugins/joramser.camera-test
omarchy plugin enable joramser.camera-test --section right
omarchy restart shell
```

## License

[MIT](LICENSE)
