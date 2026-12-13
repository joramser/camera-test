import QtQuick
import QtQuick.Controls
import QtMultimedia
import qs.Commons
import qs.Commons as Commons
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
  property int frameWidth: 0
  property int frameHeight: 0
  property int sampleFrameCount: 0
  property real sampleStartedAt: 0
  property real measuredFps: -1

  readonly property var devices: mediaDevices.videoInputs
  readonly property bool hasCamera: devices.length > 0
  readonly property var cameraOptions: devices.map(function(device, index) {
    return { value: String(device.id), label: (index + 1) + ". " + normalizedCameraName(String(device.description)) }
  })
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
  readonly property color contentForeground: bar ? bar.foreground : Commons.Color.foreground
  readonly property string contentFontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property bool mirrorPreview: setting("mirrorPreview", true)
  readonly property bool videoLive: receivedFrame && !videoStalled && cameraActive && cameraError === ""
  readonly property bool needsRetry: hasCamera && (cameraError !== "" || startupTimedOut || videoStalled)
  readonly property real previewAspectRatio: frameWidth > 0 && frameHeight > 0 ? frameWidth / frameHeight : 16 / 9
  readonly property string diagnosticsText: frameWidth > 0 && frameHeight > 0
    ? frameWidth + " × " + frameHeight + " · " + (measuredFps < 0 ? "Measuring FPS..." : measuredFps.toFixed(1) + " fps")
    : ""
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
    frameWidth = 0
    frameHeight = 0
    sampleFrameCount = 0
    sampleStartedAt = 0
    measuredFps = -1
    preview.clearOutput()
  }

  function recordFrame(width, height, timestamp) {
    if (width <= 0 || height <= 0) return
    if (!receivedFrame || frameWidth !== width || frameHeight !== height) {
      sampleStartedAt = timestamp
      sampleFrameCount = 0
      measuredFps = -1
    } else {
      sampleFrameCount++
    }
    frameWidth = width
    frameHeight = height
    receivedFrame = true
    videoStalled = false
    startupTimedOut = false
    startupTimer.stop()
    frameWatchdog.restart()
  }

  function updateFrameRate(timestamp) {
    var elapsed = timestamp - sampleStartedAt
    if (elapsed > 0) measuredFps = sampleFrameCount * 1000 / elapsed
    sampleFrameCount = 0
    sampleStartedAt = timestamp
  }

  function fittedPreviewSize(maxWidth, maxHeight) {
    var width = Math.max(1, Math.min(maxWidth, maxHeight * previewAspectRatio))
    return Qt.size(width, width / previewAspectRatio)
  }

  function selectDevice(id) {
    if (deviceIndex(id) < 0) return
    selectedDeviceId = id
  }

  function handleTextKey(text, modifiers) {
    if (!opened || (modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) return
    var key = text.toLowerCase()
    if (key === "m") toggleMirrorPreview()
    else if (key === "r" && hasCamera) restartCapture()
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
    else {
      cameraPicker.close()
      resetVideoStatus()
    }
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
    selectDevice(String(devices[index].id))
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
    onVideoInputsChanged: {
      cameraPicker.close()
      root.ensureDevice()
    }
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
      root.recordFrame(size.width, size.height, Date.now())
    }
  }

  Timer {
    id: fpsTimer
    interval: 1000
    repeat: true
    running: root.opened && root.receivedFrame && !root.resettingCapture
    onTriggered: root.updateFrameRate(Date.now())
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
      if (root.opened && cameraLoader.item && root.receivedFrame) {
        root.videoStalled = true
        root.measuredFps = 0
      }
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
      blocked: cameraPicker.opened
      onMoveRequested: function(dx, dy) {
        if (dx !== 0) root.chooseDevice(dx)
      }
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(text, modifiers) { root.handleTextKey(text, modifiers) }
      onActivateRequested: {
        if (root.hasCamera) cameraPicker.open()
      }

      Column {
        id: content
        width: parent.width
        spacing: Style.space(12)

        Item {
          id: header
          width: parent.width
          height: Math.max(title.implicitHeight, controls.implicitHeight)

          Text {
            id: title
            anchors.left: parent.left
            anchors.right: pickerChevron.left
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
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
              visible: root.opened && root.hasCamera && !cameraPicker.opened && title.truncated && titleHover.hovered
              text: root.cameraName
              fontFamily: root.contentFontFamily
            }

            MouseArea {
              anchors.fill: parent
              enabled: root.hasCamera
              cursorShape: Qt.PointingHandCursor
              onClicked: cameraPicker.opened ? cameraPicker.close() : cameraPicker.open()
            }
          }

          PanelActionButton {
            id: pickerChevron
            anchors.right: controls.left
            anchors.rightMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            enabled: root.hasCamera
            opacity: enabled ? 1 : 0.35
            iconText: "\uf078"
            tooltipText: "Choose camera (Enter)"
            foreground: root.contentForeground
            fontFamily: root.contentFontFamily
            onClicked: cameraPicker.opened ? cameraPicker.close() : cameraPicker.open()
          }

          Popup {
            id: cameraPicker
            x: 0
            y: header.height + Style.space(4)
            width: header.width
            height: Math.min(cameraList.contentHeight + topPadding + bottomPadding,
                             Style.spacing.popupRowHeight * 8 + topPadding + bottomPadding,
                             Math.max(Style.spacing.popupRowHeight, panel.contentHeight - header.height - Style.space(8)))
            padding: Style.space(4)
            focus: true

            background: BorderSurface {
              color: Commons.Color.popups.background
              borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
              radius: Style.cornerRadius
            }

            onOpened: {
              cameraList.currentIndex = Math.max(0, root.currentDeviceIndex)
              cameraList.positionViewAtIndex(cameraList.currentIndex, ListView.Contain)
              cameraList.forceActiveFocus()
            }
            onClosed: {
              if (root.opened) keyCatcher.forceActiveFocus()
            }

            contentItem: ListView {
              id: cameraList
              model: root.cameraOptions
              clip: true
              boundsBehavior: Flickable.StopAtBounds
              ScrollBar.vertical: ScrollBar {}

              function selectCurrent() {
                if (currentIndex < 0 || currentIndex >= root.cameraOptions.length) return
                root.selectDevice(root.cameraOptions[currentIndex].value)
                cameraPicker.close()
              }

              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Escape) cameraPicker.close()
                else if (event.key === Qt.Key_Down || event.text === "j") {
                  currentIndex = Math.min(count - 1, currentIndex + 1)
                  positionViewAtIndex(currentIndex, ListView.Contain)
                } else if (event.key === Qt.Key_Up || event.text === "k") {
                  currentIndex = Math.max(0, currentIndex - 1)
                  positionViewAtIndex(currentIndex, ListView.Contain)
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space)
                  selectCurrent()
                else return
                event.accepted = true
              }

              delegate: Rectangle {
                required property var modelData
                required property int index
                width: cameraList.width
                height: Style.spacing.popupRowHeight
                color: index === cameraList.currentIndex ? Style.hoverFillFor(root.contentForeground, Commons.Color.accent) : "transparent"

                Text {
                  anchors.fill: parent
                  anchors.leftMargin: Style.spacing.controlPaddingX
                  anchors.rightMargin: Style.spacing.controlPaddingX
                  verticalAlignment: Text.AlignVCenter
                  text: modelData.label
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  color: root.contentForeground
                  font.family: root.contentFontFamily
                  font.pixelSize: Style.font.body
                }

                MouseArea {
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onPositionChanged: cameraList.currentIndex = parent.index
                  onClicked: {
                    cameraList.currentIndex = parent.index
                    cameraList.selectCurrent()
                  }
                }
              }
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
                ? "Mirror preview: on (M to turn off)"
                : "Mirror preview: off (M to turn on)"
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
          readonly property real maxPreviewHeight: Math.max(1, Math.min(Style.space(520),
            panel.availableCardHeight > 0
              ? panel.availableCardHeight - panel.verticalContentInset - header.height - statusRow.height
                - (diagnostics.visible ? diagnostics.implicitHeight : 0) - content.spacing * (diagnostics.visible ? 3 : 2)
              : Style.space(520)))
          readonly property size fittedSize: root.fittedPreviewSize(parent.width, maxPreviewHeight)
          anchors.horizontalCenter: parent.horizontalCenter
          width: fittedSize.width
          height: fittedSize.height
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
          id: statusRow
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
            visible: root.hasCamera
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            iconText: "\uf01e"
            tooltipText: "Retry camera (R)"
            foreground: root.contentForeground
            fontFamily: root.contentFontFamily
            onClicked: root.restartCapture()
          }
        }

        Text {
          id: diagnostics
          width: parent.width
          visible: root.diagnosticsText !== ""
          text: root.diagnosticsText
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          color: Qt.darker(root.contentForeground, 1.35)
          font.family: root.contentFontFamily
          font.pixelSize: Style.font.caption
        }
      }
    }
  }
}
