# Camera Test

Camera Test is an Omarchy Shell bar widget for previewing and verifying connected cameras.

Choose between cameras, mirror the preview, and check live video, resolution, and measured FPS.

## Install

```bash
omarchy plugin add https://github.com/joramser/camera-test.git --enable --yes
```

Click the camera icon on the right side of the bar to open the preview. See the [guide](GUIDE.md) for controls, settings, diagnostics, and local development.

Also available in the [Omarchy plugin directory](https://plugins.omarchy.org/plugin.html?id=joramser.camera-test).

## Remove

```bash
omarchy plugin remove joramser.camera-test --yes
```

## Requirements & Privacy

Uses Omarchy Shell and Qt Multimedia, both provided by Omarchy. Camera access lasts only while the panel is open; frames are never recorded, saved, or transmitted.

## License

[MIT](LICENSE)
