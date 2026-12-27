import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "default.sound-recorder"

  property bool popupOpen: false
  property bool preferencesOpen: false
  property bool recording: false
  property bool stoppingRecording: false
  property bool hasTake: false
  property bool playing: false
  property bool stoppingPlayback: false
  property bool saving: false
  readonly property int maxRecordingSeconds: 7200
  property string statusKey: "ready"
  property string pendingSink: ""
  property string preparationStage: ""
  property string outputPath: ""
  property string uiError: ""
  property string playbackFailure: ""
  property real outputLevel: 0
  property int elapsedSeconds: 0

  readonly property bool verticalLayout: root.vertical
  readonly property var outputSink: Pipewire.defaultAudioSink
  readonly property string homeDir: Quickshell.env("HOME") || "/home"
  readonly property string cacheHome: Quickshell.env("XDG_CACHE_HOME") || (homeDir + "/.cache")
  readonly property string recordingDir: cacheHome + "/omarchy/sound-recorder"
  property string wavPath: ""
  readonly property string defaultOutputDir: homeDir + "/Music/Recordings"

  PersistentProperties {
    id: savedSettings
    reloadableId: "default-sound-recorder"
    property string outputDirectory: root.defaultOutputDir
    property int mp3Bitrate: 192
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  implicitWidth: root.verticalLayout ? barSize : barButton.implicitWidth
  implicitHeight: root.verticalLayout ? barButton.implicitHeight : barSize

  function close() { popupOpen = false }

  function absoluteDirectory(value) {
    var path = String(value || "").trim()
    if (path === "") path = defaultOutputDir
    if (path === "~") path = homeDir
    else if (path.indexOf("~/") === 0) path = homeDir + path.slice(1)
    else if (path.charAt(0) !== "/") path = homeDir + "/" + path
    while (path.length > 1 && path.endsWith("/")) path = path.slice(0, -1)
    return path
  }

  function startRecording() {
    if (recording || recordProc.running || mkdirCacheProc.running || chmodCacheProc.running || mktempProc.running || sinkProc.running) return
    uiError = ""
    hasTake = false
    elapsedSeconds = 0
    wavPath = ""
    outputLevel = 0
    statusKey = "preparing"
    preparationStage = "cleanup"
    cleanupCacheProc.command = [
      "/usr/bin/bash",
      "-c",
      "set -e; d=\"$1\"; [ -d \"$d\" ] || exit 0; [ ! -L \"$d\" ] || exit 2; find \"$d\" -mindepth 1 -maxdepth 1 -type f -name 'current-take.*.wav' -delete; find \"$d\" -mindepth 1 -maxdepth 1 -type l -name 'current-take.*.wav' -delete",
      "omarchy-sound-recorder",
      recordingDir
    ]
    cleanupCacheProc.running = true
  }

  function stopRecording() {
    if (!recording || !recordProc.running || stoppingRecording) return
    stoppingRecording = true
    statusKey = "stopping"
    recordProc.signal(2)
    recordStopTermTimer.running = true
    recordStopKillTimer.running = true
  }

  function cleanupCache(stage) {
    preparationStage = stage
    cleanupCacheProc.command = [
      "/usr/bin/bash",
      "-c",
      "set -e; d=\"$1\"; [ -d \"$d\" ] || exit 0; [ ! -L \"$d\" ] || exit 2; find \"$d\" -mindepth 1 -maxdepth 1 -type f -name 'current-take.*.wav' -delete; find \"$d\" -mindepth 1 -maxdepth 1 -type l -name 'current-take.*.wav' -delete",
      "omarchy-sound-recorder",
      recordingDir
    ]
    cleanupCacheProc.running = true
  }

  function startPlayback() {
    if (!hasTake || recordProc.running || playbackProc.running) return
    uiError = ""
    playbackFailure = ""
    playbackProc.command = ["/usr/bin/mpv", "--no-config", "--no-video", "--really-quiet", "--ao=pipewire", "--", wavPath]
    stoppingPlayback = false
    playbackProc.running = true
    playing = true
    statusKey = "playing"
  }

  function stopPlayback() {
    if (!playbackProc.running) return
    stoppingPlayback = true
    playbackProc.signal(15)
  }

  function nextOutputName() {
    var now = new Date()
    function pad(value, width) {
      var text = String(value)
      while (text.length < width) text = "0" + text
      return text
    }
    return "omarchy-audio-" + now.getFullYear() + "-" + pad(now.getMonth() + 1, 2) + "-" + pad(now.getDate(), 2)
      + "_" + pad(now.getHours(), 2) + "-" + pad(now.getMinutes(), 2) + "-" + pad(now.getSeconds(), 2)
      + "-" + pad(now.getMilliseconds(), 3) + ".mp3"
  }

  function saveTake() {
    if (!hasTake || recording || saving) return
    uiError = ""
    outputPath = absoluteDirectory(savedSettings.outputDirectory) + "/" + nextOutputName()
    saving = true
    statusKey = "saving"
    mkdirOutputProc.command = ["mkdir", "-p", "--", absoluteDirectory(savedSettings.outputDirectory)]
    mkdirOutputProc.running = true
  }

  function displayDuration() {
    var minutes = Math.floor(elapsedSeconds / 60)
    var seconds = elapsedSeconds % 60
    return minutes + ":" + (seconds < 10 ? "0" : "") + seconds
  }

  function followOutputPeak(peak) {
    if (!(peak > 0) || !isFinite(peak)) {
      outputLevel = 0
      return
    }
    var decibels = 60 * Math.log(peak) / Math.LN10
    outputLevel = Math.max(0, Math.min(1, (decibels + 45) / 30))
  }

  PwObjectTracker { objects: root.outputSink ? [root.outputSink] : [] }

  PwNodePeakMonitor {
    node: root.outputSink
    enabled: root.recording && !!root.outputSink
    onPeakChanged: root.followOutputPeak(peak)
  }

  Timer {
    interval: 1000
    repeat: true
    running: root.recording
    onTriggered: {
      root.elapsedSeconds++
      if (root.elapsedSeconds >= root.maxRecordingSeconds)
        root.stopRecording()
    }
  }

  Timer {
    id: recordStopTermTimer
    interval: 5000
    repeat: false
    onTriggered: if (root.recordProc.running) root.recordProc.signal(15)
  }

  Timer {
    id: recordStopKillTimer
    interval: 10000
    repeat: false
    onTriggered: if (root.recordProc.running) root.recordProc.signal(9)
  }

  WidgetButton {
    id: barButton
    anchors.fill: parent
    bar: root.bar
    text: "󰍬"
    active: root.recording
    tooltipText: strings.t(root.recording ? "tooltipRecording" : "tooltip")
    onPressed: function() { root.popupOpen = !root.popupOpen }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(360))
    contentHeight: popup.fittedContentHeight(contentColumn.implicitHeight)

    Column {
      id: contentColumn
      width: parent.width
      spacing: Style.space(10)

      Row {
        width: parent.width
        spacing: Style.space(8)

        Text {
          textFormat: Text.PlainText
          text: strings.t("title")
          color: Commons.Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
          anchors.verticalCenter: parent.verticalCenter
          width: parent.width - preferencesButton.implicitWidth - parent.spacing
          elide: Text.ElideRight
        }

        Button {
          id: preferencesButton
          text: root.preferencesOpen ? strings.t("done") : strings.t("preferences")
          foreground: Commons.Color.foreground
          horizontalPadding: Style.space(8)
          verticalPadding: Style.space(4)
          onClicked: root.preferencesOpen = !root.preferencesOpen
        }
      }

      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: strings.t(root.statusKey) + (root.recording ? "  ·  " + root.displayDuration() : "")
        color: root.uiError !== "" ? Commons.Color.urgent : (root.recording ? Commons.Color.accent : Commons.Color.foreground)
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        elide: Text.ElideRight
      }

      Column {
        visible: root.recording || root.hasTake
        width: parent.width
        spacing: Style.space(3)

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: strings.t("captureSource") + ": " + (root.pendingSink || strings.t("defaultOutput"))
          color: Qt.darker(Commons.Color.foreground, 1.25)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          elide: Text.ElideMiddle
        }

        Row {
          width: parent.width
          Text {
            id: outputLevelLabel
            textFormat: Text.PlainText
            text: strings.t("outputLevel")
            color: Commons.Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
          Text {
            width: parent.width - outputLevelLabel.implicitWidth
            textFormat: Text.PlainText
            text: Math.round(root.outputLevel * 100) + "%"
            color: Commons.Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            horizontalAlignment: Text.AlignRight
          }
        }

        Rectangle {
          width: parent.width
          height: Style.space(5)
          radius: height / 2
          color: Qt.darker(Commons.Color.foreground, 2.5)

          Rectangle {
            width: parent.width * root.outputLevel
            height: parent.height
            radius: height / 2
            color: root.outputLevel > 0.05 ? Commons.Color.accent : Commons.Color.urgent
          }
        }
      }

      Row {
        width: parent.width
        spacing: Style.space(4)

        Button {
          text: strings.t("record")
          iconText: "󰑊"
          foreground: Commons.Color.foreground
          enabled: !root.recording && !root.stoppingRecording && !root.saving && !root.playing
          onClicked: root.startRecording()
        }
        Button {
          text: strings.t("stop")
          iconText: "󰓛"
          foreground: Commons.Color.foreground
          enabled: root.recording && !root.stoppingRecording
          onClicked: root.stopRecording()
        }
        Button {
          text: root.playing ? strings.t("stopPlayback") : strings.t("play")
          iconText: root.playing ? "󰓛" : "󰐊"
          foreground: Commons.Color.foreground
          enabled: root.playing || (root.hasTake && !root.recording && !root.saving)
          onClicked: root.playing ? root.stopPlayback() : root.startPlayback()
        }
      }

      Button {
        width: parent.width
        text: strings.t("save")
        iconText: "󰆓"
        foreground: Commons.Color.foreground
        bordered: true
        enabled: root.hasTake && !root.recording && !root.stoppingRecording && !root.saving
        onClicked: root.saveTake()
      }

      Column {
        visible: root.preferencesOpen
        width: parent.width
        spacing: Style.space(6)

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: strings.t("folder")
          color: Commons.Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }

        TextField {
          id: outputDirectoryField
          width: parent.width
          text: savedSettings.outputDirectory
          placeholderText: root.defaultOutputDir
          foreground: Commons.Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          selectByMouse: true
          onTextEdited: savedSettings.outputDirectory = text
          Keys.onReturnPressed: function(event) { focus = false; event.accepted = true }
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: strings.t("folderHint")
          color: Qt.darker(Commons.Color.foreground, 1.35)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }

        Row {
          width: parent.width
          spacing: Style.space(8)

          Text {
            textFormat: Text.PlainText
            text: strings.t("quality")
            color: Commons.Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            anchors.verticalCenter: parent.verticalCenter
          }

          Button {
            text: String(savedSettings.mp3Bitrate) + " kbps"
            foreground: Commons.Color.foreground
            bordered: true
            onClicked: {
              var choices = [128, 192, 256, 320]
              var index = choices.indexOf(savedSettings.mp3Bitrate)
              savedSettings.mp3Bitrate = choices[(index + 1 + choices.length) % choices.length]
            }
          }
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: strings.t("qualityHint")
          color: Qt.darker(Commons.Color.foreground, 1.35)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }
      }

      Text {
        visible: root.hasTake && root.statusKey !== "saved"
        width: parent.width
        textFormat: Text.PlainText
        text: strings.t("takeReady")
        color: Qt.darker(Commons.Color.foreground, 1.35)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        wrapMode: Text.WordWrap
      }

      Text {
        visible: root.uiError !== ""
        width: parent.width
        textFormat: Text.PlainText
        text: root.uiError === "playbackError" && root.playbackFailure !== ""
          ? root.playbackFailure
          : strings.t(root.uiError)
        color: Commons.Color.urgent
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
        wrapMode: Text.WordWrap
      }
    }
  }

  Process {
    id: cleanupCacheProc
    onExited: function(exitCode) {
      if (root.preparationStage === "cleanup") {
        if (exitCode !== 0) {
          root.statusKey = "error"
          root.uiError = "cacheError"
          root.preparationStage = ""
          return
        }
        root.preparationStage = "mkdir"
        mkdirCacheProc.command = ["/usr/bin/bash", "-c", "set -e; d=\"$1\"; p=\"$d\"; while [ \"$p\" != / ]; do [ ! -L \"$p\" ] || exit 2; p=$(dirname \"$p\"); done; if [ -e \"$d\" ]; then [ -d \"$d\" ] || exit 2; else mkdir -p -- \"$d\"; fi; [ ! -L \"$d\" ] || exit 2; chmod 700 -- \"$d\"", "omarchy-sound-recorder", recordingDir]
        mkdirCacheProc.running = true
      } else if (root.preparationStage === "cleanupSave") {
        root.saving = false
        root.hasTake = false
        root.wavPath = ""
        root.statusKey = "saved"
        root.uiError = ""
        root.preparationStage = ""
      } else if (root.preparationStage === "cleanupError") {
        root.hasTake = false
        root.wavPath = ""
        root.statusKey = "error"
        root.preparationStage = ""
      }
    }
  }

  Process {
    id: mkdirCacheProc
    onExited: function(exitCode) {
      if (root.preparationStage !== "mkdir") return
      if (exitCode !== 0) {
        root.statusKey = "error"
        root.uiError = "cacheError"
        root.preparationStage = ""
        return
      }
      root.preparationStage = "chmod"
      chmodCacheProc.command = ["chmod", "700", "--", root.recordingDir]
      chmodCacheProc.running = true
    }
  }

  Process {
    id: chmodCacheProc
    onExited: function(exitCode) {
      if (root.preparationStage !== "chmod") return
      if (exitCode !== 0) {
        root.statusKey = "error"
        root.uiError = "cacheError"
        root.preparationStage = ""
        return
      }
      root.preparationStage = "mktemp"
      mktempProc.command = ["/usr/bin/mktemp", "--tmpdir=" + root.recordingDir, "current-take.XXXXXX.wav"]
      mktempProc.running = true
    }
  }

  Process {
    id: mktempProc
    stdout: SplitParser {
      onRead: function(line) {
        root.wavPath = String(line).trim()
      }
    }
    onExited: function(exitCode) {
      if (root.preparationStage !== "mktemp") return
      if (exitCode !== 0 || root.wavPath === "") {
        root.statusKey = "error"
        root.uiError = "cacheError"
        root.preparationStage = ""
        return
      }
      root.preparationStage = "sink"
      root.pendingSink = ""
      sinkProc.command = ["pactl", "get-default-sink"]
      sinkProc.running = true
    }
  }

  Process {
    id: sinkProc
    stdout: SplitParser { onRead: function(line) { root.pendingSink = String(line).trim() } }
    onExited: function(exitCode) {
      if (root.preparationStage !== "sink") return
      root.preparationStage = ""
      if (exitCode !== 0 || root.pendingSink === "") {
        root.statusKey = "error"
        root.uiError = "sinkError"
        root.cleanupCache("cleanupError")
        return
      }
      recordProc.command = ["/usr/bin/parec", "--device", root.pendingSink + ".monitor", "--format=s16le", "--rate=48000", "--channels=2", "--file-format=wav", root.wavPath]
      root.recording = true
      root.stoppingRecording = false
      root.statusKey = "recording"
      recordProc.running = true
    }
  }

  Process {
    id: recordProc
    onExited: function(exitCode) {
      recordStopTermTimer.running = false
      recordStopKillTimer.running = false
      var stoppedByUser = root.stoppingRecording
      root.recording = false
      root.stoppingRecording = false
      if (root.preparationStage !== "") root.preparationStage = ""
      if (root.uiError !== "") return
      if (root.statusKey === "recording" || root.statusKey === "stopping") {
        if (stoppedByUser || exitCode === 0) {
          root.hasTake = true
          root.statusKey = "ready"
        } else {
          root.hasTake = false
          root.statusKey = "error"
          root.uiError = "recordingError"
          root.cleanupCache("cleanupError")
        }
      }
    }
  }

  Process {
    id: playbackProc
    stderr: SplitParser {
      onRead: function(line) {
        var detail = String(line).trim()
        if (detail !== "") root.playbackFailure = detail.slice(0, 240)
      }
    }
    onExited: function(exitCode) {
      var stoppedByUser = root.stoppingPlayback
      root.playing = false
      root.stoppingPlayback = false
      if (root.statusKey === "playing") root.statusKey = root.hasTake ? "ready" : "error"
      if (!stoppedByUser && exitCode !== 0 && root.hasTake) {
        if (root.playbackFailure === "") root.playbackFailure = "mpv exited with code " + exitCode
        root.uiError = "playbackError"
      }
    }
  }

  Process {
    id: mkdirOutputProc
    onExited: function(exitCode) {
      if (!root.saving) return
      if (exitCode !== 0) {
        root.saving = false
        root.statusKey = "error"
        root.uiError = "folderError"
        return
      }
      encodeProc.command = ["ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-n", "-i", root.wavPath, "-vn", "-codec:a", "libmp3lame", "-b:a", String(savedSettings.mp3Bitrate) + "k", root.outputPath]
      encodeProc.running = true
    }
  }

  Process {
    id: encodeProc
    onExited: function(exitCode) {
      if (exitCode === 0) {
        root.cleanupCache("cleanupSave")
      } else {
        root.saving = false
        root.statusKey = "error"
        root.uiError = "saveError"
      }
    }
  }
}
