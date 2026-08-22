import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "bobby.verse-of-day"
  ipcTarget: "bobby.verse-of-day"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  property bool openedFromHotkey: false
  readonly property var barIdentity: hostWidget || root

  property var verse: Model.emptyVerse()
  property bool loading: false
  property bool fetchFailed: false
  property string statusNote: ""

  readonly property string verseText: verse.text || ""
  readonly property string verseReference: verse.reference || ""
  readonly property string verseVersion: verse.version || ""
  readonly property string barLabel: Model.shortLabel(verseReference)

  function open() {
    openedFromHotkey = false
    root.controller.show()
    ensureToday()
  }

  function openFromHotkey() {
    openedFromHotkey = true
    root.controller.show()
    ensureToday()
  }

  function close() {
    root.controller.hide()
  }

  function toggle() {
    if (root.opened) root.close()
    else root.openFromHotkey()
  }

  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.barIdentity, direction)
    return false
  }

  function ensureToday() {
    var today = Model.todayKey()
    if (verse.date === today && verse.text !== "") {
      fetchFailed = false
      statusNote = ""
      return
    }
    cacheFile.reload()
    Qt.callLater(function() {
      if (verse.date === today && verse.text !== "") return
      refresh(false)
    })
  }

  function refresh(force) {
    if (fetchProc.running) return
    if (!force && verse.date === Model.todayKey() && verse.text !== "") return
    loading = true
    fetchFailed = false
    statusNote = "Fetching today’s verse…"
    fetchProc.running = true
  }

  function applyVerse(next) {
    if (!next || !next.text) return
    verse = next
    loading = false
    fetchFailed = false
    statusNote = ""
    persistCache(next)
  }

  function persistCache(next) {
    var payload = Model.cachePayload(next).replace(/'/g, "'\\''")
    cacheWriteProc.command = [
      "bash", "-c",
      "mkdir -p \"$HOME/.cache/omarchy-votd\" && printf '%s\\n' '" + payload + "' > \"$HOME/.cache/omarchy-votd/today.json\""
    ]
    cacheWriteProc.running = true
  }

  function copyVerse() {
    var clip = Model.clipboardText(verse)
    if (!clip) return
    copyProc.command = ["wl-copy", clip]
    copyProc.running = true
    statusNote = "Copied"
    statusClear.start()
  }

  function openOnline() {
    if (!verseReference) return
    Qt.openUrlExternally(Model.bibleComUrl(verseReference))
  }

  FileView {
    id: cacheFile
    path: Quickshell.env("HOME") + "/.cache/omarchy-votd/today.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var cached = Model.parseCache(text())
      if (cached.text && cached.date === Model.todayKey())
        root.verse = cached
    }
  }

  Timer {
    id: statusClear
    interval: 1800
    onTriggered: if (root.statusNote === "Copied") root.statusNote = ""
  }

  // Prefetch shortly after shell start so the bar label is ready.
  Timer {
    interval: 1200
    running: true
    onTriggered: root.ensureToday()
  }

  Process {
    id: fetchProc
    command: ["curl", "-fsS", "--max-time", "8", Model.API_URL]
    stdout: StdioCollector {
      onStreamFinished: {
        var parsed = Model.parseOurManna(text, Model.todayKey())
        if (parsed.text) {
          root.applyVerse(parsed)
        } else {
          root.loading = false
          root.fetchFailed = true
          root.statusNote = "Couldn’t parse today’s verse"
        }
      }
    }
    onExited: function(code, status) {
      if (code !== 0 && root.loading) {
        root.loading = false
        root.fetchFailed = true
        root.statusNote = "Offline — try again later"
      }
    }
  }

  Process {
    id: cacheWriteProc
  }

  Process {
    id: copyProc
  }

  Component.onCompleted: root.close()

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened && root.anchorItem !== null && root.bar !== null
    focusTarget: keyCatcher
    centerOnBar: true
    // Fixed card width — verse length only changes height (wrapped text), never width
    contentWidth: Style.space(320)
    contentHeight: panel.fittedContentHeight(content.implicitHeight + Style.space(16))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_C && (event.modifiers & Qt.ControlModifier)) {
          root.copyVerse()
          event.accepted = true
        } else if (event.key === Qt.Key_O && (event.modifiers & Qt.ControlModifier)) {
          root.openOnline()
          event.accepted = true
        } else if (event.key === Qt.Key_R && (event.modifiers & Qt.ControlModifier)) {
          root.refresh(true)
          event.accepted = true
        }
      }

      Column {
        id: content
        width: parent.width
        spacing: Style.space(10)

        Text {
          width: parent.width
          text: "Verse of the Day"
          color: root.barForeground
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }

        Text {
          width: parent.width
          visible: verseReference !== ""
          text: verseReference + (verseVersion !== "" ? (" · " + verseVersion) : "")
          color: root.barForeground
          opacity: 0.75
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.body
          wrapMode: Text.WordWrap
        }

        Text {
          width: parent.width
          text: verseText !== "" ? verseText
                : (loading ? "Loading…" : (fetchFailed ? "No verse loaded yet." : "Fetching…"))
          color: root.barForeground
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.body
          wrapMode: Text.WordWrap
          lineHeight: 1.35
        }

        Row {
          spacing: Style.space(8)

          WidgetButton {
            bar: root.bar
            text: "Copy"
            tooltipText: "Copy verse (Ctrl+C)"
            onPressed: function(b) { if (b === Qt.LeftButton) root.copyVerse() }
          }

          WidgetButton {
            bar: root.bar
            text: "Bible.com"
            tooltipText: "Open on Bible.com (Ctrl+O)"
            onPressed: function(b) { if (b === Qt.LeftButton) root.openOnline() }
          }

          WidgetButton {
            bar: root.bar
            text: "Refresh"
            tooltipText: "Fetch again (Ctrl+R)"
            onPressed: function(b) { if (b === Qt.LeftButton) root.refresh(true) }
          }
        }

        Text {
          width: parent.width
          visible: statusNote !== ""
          text: statusNote
          color: root.barForeground
          opacity: 0.6
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }

        Text {
          width: parent.width
          text: "Scripture via OurManna · Escape to close"
          color: root.barForeground
          opacity: 0.45
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }
      }
    }
  }
}
