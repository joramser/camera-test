import QtQuick
import QtMultimedia
import Quickshell
import qs.Commons
import qs.Ui

Panel {
  id: root
  moduleName: "joramser.camera-test"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  property string selectedDeviceId: ""
  property bool receivedFrame: false
  property bool videoStalled: false
  property bool startupTimedOut: false
  property bool resettingCapture: false

  readonly property var devices: mediaDevices.videoInputs
  readonly property bool hasCamera: devices.length > 0
  readonly property int currentDeviceIndex: deviceIndex(selectedDeviceId)
  readonly property var selectedDevice: currentDeviceIndex >= 0 && currentDeviceIndex < devices.length
    ? devices[currentDeviceIndex]
    : mediaDevices.defaultVideoInput
  readonly property string cameraName: hasCamera && currentDeviceIndex >= 0
    ? normalizedCameraName(String(selectedDevice.description))
    : "No camera detected"
  readonly property bool cameraActive: cameraLoader.item
    ? cameraLoader.item.cameraActive === true
    : false
  readonly property string cameraError: cameraLoader.item
    ? String(cameraLoader.item.cameraError || "")
    : ""
  readonly property color contentForeground: bar ? bar.foreground : Color.foreground
  readonly property string contentFontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property bool mirrorPreview: setting("mirrorPreview", true)
  readonly property bool videoLive: receivedFrame && !videoStalled && cameraActive && cameraError === ""
  readonly property bool needsRetry: hasCamera && (cameraError !== "" || startupTimedOut || videoStalled)
  readonly property string statusText: !hasCamera ? "Camera unavailable"
    : cameraError !== "" ? cameraError
    : videoStalled ? "Video stalled - no recent frames"
    : startupTimedOut ? "No video received - try restarting the camera"
    : videoLive ? "LIVE - frames received"
    : "Waiting for video..."

  function deviceIndex(id) {
    for (var i = 0; i < devices.length; ++i) {
      if (String(devices[i].id) === id) return i
    }
    return -1
  }

  function toggleMirrorPreview() {
    var entry = { id: root.moduleName }
    for (var key in root.settings) {
      if (key !== "id") entry[key] = root.settings[key]
    }
    entry.mirrorPreview = !root.mirrorPreview

    root.settings = entry
    if (root.hostWidget && "settings" in root.hostWidget)
      root.hostWidget.settings = entry
    if (root.bar && root.bar.shell && typeof root.bar.shell.updateEntryInline === "function")
      root.bar.shell.updateEntryInline(root.moduleName, entry)
  }

  function resetVideoStatus() {
    startupTimer.stop()
    frameWatchdog.stop()
    receivedFrame = false
    videoStalled = false
    startupTimedOut = false
    preview.clearOutput()
  }

  function restartCapture() {
    // Unload first, then recreate on the next event-loop turn to release V4L2.
    resettingCapture = true
    resetVideoStatus()
    Qt.callLater(function() { root.resettingCapture = false })
  }

  onSelectedDeviceIdChanged: restartCapture()
  onOpenedChanged: {
    if (opened) ensureDevice()
    else resetVideoStatus()
  }

  function normalizedCameraName(description) {
    var separator = description.lastIndexOf(": ")
    if (separator <= 0) return description

    var product = description.substring(0, separator)
    var interfaceName = description.substring(separator + 2)
    if (interfaceName === product) return product

    // V4L2 card names hold 31 bytes plus a terminator. Some UVC devices repeat
    // the product as the interface name, leaving the second copy truncated.
    var isAscii = /^[\x00-\x7f]*$/.test(description)
    if (isAscii && description.length === 31 && interfaceName !== "" && product.indexOf(interfaceName) === 0)
      return product

    return description
  }

  function preferredDeviceIndex() {
    if (!hasCamera) return -1

    var preferred = String(setting("preferredCamera", "")).trim().toLowerCase()
    if (preferred !== "") {
      for (var i = 0; i < devices.length; ++i) {
        if (String(devices[i].description).toLowerCase().indexOf(preferred) !== -1)
          return i
      }
    }

    var defaultId = String(mediaDevices.defaultVideoInput.id)
    for (var j = 0; j < devices.length; ++j) {
      if (String(devices[j].id) === defaultId) return j
    }
    return 0
  }

  function ensureDevice() {
    if (!hasCamera) {
      selectedDeviceId = ""
      resetVideoStatus()
      return
    }
    if (currentDeviceIndex < 0)
      selectedDeviceId = String(devices[preferredDeviceIndex()].id)
  }

  function chooseDevice(delta) {
    if (devices.length < 2) return
    var index = (Math.max(0, currentDeviceIndex) + delta + devices.length) % devices.length
    selectedDeviceId = String(devices[index].id)
  }

  function open() {
    if (root.opened) return
    selectedDeviceId = hasCamera ? String(devices[preferredDeviceIndex()].id) : ""
    resetVideoStatus()
    root.controller.show()
  }

  function close() {
    root.controller.hide()
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open()
  }

  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.barIdentity, direction)
    return false
  }

  MediaDevices {
    id: mediaDevices
    onVideoInputsChanged: root.ensureDevice()
  }

  // Qt's FFmpeg backend can retain a V4L2 descriptor after Camera.active is
  // cleared. Destroy the pipeline so closing the panel always frees the device.
  Loader {
    id: cameraLoader
    active: root.opened && root.currentDeviceIndex >= 0 && !root.resettingCapture
    onLoaded: startupTimer.restart()

    sourceComponent: Component {
      Item {
        property alias cameraActive: camera.active
        property alias cameraError: camera.errorString

        Camera {
          id: camera
          cameraDevice: root.selectedDevice
          active: true
        }

        CaptureSession {
          camera: camera
          videoOutput: preview
        }
      }
    }
  }

  Connections {
    target: preview.videoSink
    function onVideoFrameChanged() {
      if (!root.opened || !cameraLoader.item || root.resettingCapture) return
      // QVideoFrame.isValid() is not exposed to QML. Invalid/empty frames
      // have no video size, so they must not mark the preview as live.
      var size = preview.videoSink.videoSize
      if (size.width <= 0 || size.height <= 0) return
      root.receivedFrame = true
      root.videoStalled = false
      root.startupTimedOut = false
      startupTimer.stop()
      frameWatchdog.restart()
    }
  }

  Timer {
    id: startupTimer
    interval: 10000
    onTriggered: {
      if (root.opened && cameraLoader.item && !root.receivedFrame)
        root.startupTimedOut = true
    }
  }

  Timer {
    id: frameWatchdog
    interval: 3000
    onTriggered: {
      if (root.opened && cameraLoader.item && root.receivedFrame)
        root.videoStalled = true
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    centerOnBar: true
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(680))
    contentHeight: panel.fittedContentHeight(content.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onMoveRequested: function(dx, dy) {
        if (dx !== 0) root.chooseDevice(dx)
      }
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: content
        width: parent.width
        spacing: Style.space(12)

        Item {
          width: parent.width
          height: title.implicitHeight

          Text {
            id: title
            anchors.left: parent.left
            anchors.right: controls.left
            anchors.rightMargin: Style.space(10)
            text: root.cameraName
            textFormat: Text.PlainText
            color: root.contentForeground
            font.family: root.contentFontFamily
            font.pixelSize: Style.font.subtitle
            font.bold: true
            elide: Text.ElideRight

            HoverHandler {
              id: titleHover
            }

            PanelToolTip {
              visible: root.opened && root.hasCamera && title.truncated && titleHover.hovered
              text: root.cameraName
              fontFamily: root.contentFontFamily
            }
          }

          Row {
            id: controls
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            PanelActionButton {
              iconText: root.mirrorPreview ? "\uf205" : "\uf204"
              tooltipText: root.mirrorPreview
                ? "Mirror preview: on (click to turn off)"
                : "Mirror preview: off (click to turn on)"
              foreground: root.contentForeground
              fontFamily: root.contentFontFamily
              onClicked: root.toggleMirrorPreview()
            }

            PanelActionButton {
              enabled: root.devices.length > 1
              opacity: enabled ? 1 : 0.35
              iconText: "\uf053"
              tooltipText: "Previous camera"
              foreground: root.contentForeground
              fontFamily: root.contentFontFamily
              onClicked: root.chooseDevice(-1)
            }

            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: root.hasCamera ? (root.currentDeviceIndex + 1) + " / " + root.devices.length : "0 / 0"
              color: Qt.darker(root.contentForeground, 1.5)
              font.family: root.contentFontFamily
              font.pixelSize: Style.font.caption
            }

            PanelActionButton {
              enabled: root.devices.length > 1
              opacity: enabled ? 1 : 0.35
              iconText: "\uf054"
              tooltipText: "Next camera"
              foreground: root.contentForeground
              fontFamily: root.contentFontFamily
              onClicked: root.chooseDevice(1)
            }
          }
        }

        Rectangle {
          width: parent.width
          height: Math.round(width * 9 / 16)
          radius: Style.cornerRadius
          color: "black"
          clip: true

          VideoOutput {
            id: preview
            anchors.fill: parent
            visible: root.videoLive
            fillMode: VideoOutput.PreserveAspectFit
            mirrored: root.mirrorPreview
          }

          Column {
            visible: !root.videoLive
            anchors.centerIn: parent
            width: parent.width - Style.space(32)
            spacing: Style.space(8)

            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              text: "\uf030"
              color: Qt.rgba(1, 1, 1, 0.45)
              font.family: root.contentFontFamily
              font.pixelSize: Style.font.displayLarge
            }

            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              width: parent.width
              text: !root.hasCamera ? "Connect a camera to begin"
                : root.needsRetry ? root.statusText : "Starting camera..."
              textFormat: Text.PlainText
              horizontalAlignment: Text.AlignHCenter
              wrapMode: Text.Wrap
              color: Qt.rgba(1, 1, 1, 0.7)
              font.family: root.contentFontFamily
              font.pixelSize: Style.font.body
            }
          }
        }

        Item {
          width: parent.width
          height: Math.max(statusLabel.implicitHeight, retryButton.visible ? retryButton.implicitHeight : 0, Style.space(8))

          Rectangle {
            id: statusDot
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(8)
            height: width
            radius: width / 2
            color: root.needsRetry ? "#ff6b6b" : root.videoLive ? "#45d483" : Qt.darker(root.contentForeground, 1.8)
          }

          Text {
            id: statusLabel
            anchors.left: statusDot.right
            anchors.leftMargin: Style.space(8)
            anchors.right: retryButton.visible ? retryButton.left : parent.right
            anchors.rightMargin: retryButton.visible ? Style.space(8) : 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.statusText
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: root.needsRetry ? "#ff6b6b" : Qt.darker(root.contentForeground, 1.35)
            font.family: root.contentFontFamily
            font.pixelSize: Style.font.caption
          }

          PanelActionButton {
            id: retryButton
            visible: root.needsRetry
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            iconText: "\uf01e"
            tooltipText: "Retry camera"
            foreground: root.contentForeground
            fontFamily: root.contentFontFamily
            onClicked: root.restartCapture()
          }
        }
      }
    }
  }
}
