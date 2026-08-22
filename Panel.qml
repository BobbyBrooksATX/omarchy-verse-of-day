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
  property string preferredVersion: Model.DEFAULT_VERSION
  property string pendingReference: ""
  property bool loading: false
  property bool fetchFailed: false
  property string statusNote: ""

  readonly property string verseText: verse.text || ""
  readonly property string verseReference: verse.reference || ""
  readonly property string verseVersion: verse.version || preferredVersion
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
    if (verse.date === today && verse.text !== "" && Model.normalizeVersion(verse.version) === preferredVersion) {
      fetchFailed = false
      statusNote = ""
      return
    }
    cacheReadProc.running = true
    Qt.callLater(function() {
      if (verse.date === today && verse.text !== "" && Model.normalizeVersion(verse.version) === preferredVersion)
        return
      refresh(false)
    })
  }

  function refresh(force) {
    if (fetchProc.running || textProc.running) return
    if (!force && verse.date === Model.todayKey() && verse.text !== ""
        && Model.normalizeVersion(verse.version) === preferredVersion)
      return
    loading = true
    fetchFailed = false
    statusNote = "Fetching today’s verse…"
    pendingReference = ""
    fetchProc.running = true
  }

  function cycleVersion() {
    preferredVersion = Model.nextVersion(preferredVersion)
    persistPrefs()
    statusNote = "Version: " + preferredVersion
    statusClear.start()
    refresh(true)
  }

  function applyVerse(next) {
    if (!next || !next.text) return
    verse = next
    loading = false
    fetchFailed = false
    if (statusNote.indexOf("Version:") !== 0)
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

  function persistPrefs() {
    var payload = Model.prefsPayload(preferredVersion).replace(/'/g, "'\\''")
    prefsWriteProc.command = [
      "bash", "-c",
      "mkdir -p \"$HOME/.local/state/omarchy-votd\" && printf '%s\\n' '" + payload + "' > \"$HOME/.local/state/omarchy-votd/prefs.json\""
    ]
    prefsWriteProc.running = true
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
    Qt.openUrlExternally(Model.bibleComUrl(verseReference, verseVersion))
  }

  // Watch only — never call text()/data() so FileView does not buffer the file.
  // Reads go through size-capped Process below (stat + head -c).
  FileView {
    id: prefsWatch
    path: Quickshell.env("HOME") + "/.local/state/omarchy-votd/prefs.json"
    watchChanges: true
    preload: false
    printErrors: false
    onFileChanged: prefsReadProc.running = true
  }

  FileView {
    id: cacheWatch
    path: Quickshell.env("HOME") + "/.cache/omarchy-votd/today.json"
    watchChanges: true
    preload: false
    printErrors: false
    onFileChanged: cacheReadProc.running = true
  }

  Process {
    id: prefsReadProc
    // Prefs are tiny; refuse anything over 512 bytes.
    command: ["bash", "-c",
      "f=\"$HOME/.local/state/omarchy-votd/prefs.json\"; "
      + "[ -f \"$f\" ] || exit 0; "
      + "s=$(wc -c < \"$f\"); [ \"$s\" -le 512 ] || exit 2; "
      + "head -c 512 \"$f\""]
    stdout: StdioCollector {
      onStreamFinished: {
        var prefs = Model.parsePrefs(text)
        root.preferredVersion = prefs.version
      }
    }
  }

  Process {
    id: cacheReadProc
    // Cache holds one verse JSON; refuse anything over 8 KiB.
    command: ["bash", "-c",
      "f=\"$HOME/.cache/omarchy-votd/today.json\"; "
      + "[ -f \"$f\" ] || exit 0; "
      + "s=$(wc -c < \"$f\"); [ \"$s\" -le 8192 ] || exit 2; "
      + "head -c 8192 \"$f\""]
    stdout: StdioCollector {
      onStreamFinished: {
        var cached = Model.parseCache(text)
        if (cached.text && cached.date === Model.todayKey()
            && Model.normalizeVersion(cached.version) === root.preferredVersion)
          root.verse = cached
      }
    }
  }

  Timer {
    id: statusClear
    interval: 1800
    onTriggered: {
      if (root.statusNote === "Copied" || root.statusNote.indexOf("Version:") === 0)
        root.statusNote = ""
    }
  }

  // Prefetch shortly after shell start so the cache is warm.
  Timer {
    interval: 1200
    running: true
    onTriggered: {
      prefsReadProc.running = true
      Qt.callLater(root.ensureToday)
    }
  }

  // Step 1: YouVersion daily reference (USFM calendar)
  // Cap download (--max-filesize) and pipe (head -c) so StdioCollector cannot grow unbounded.
  Process {
    id: fetchProc
    command: ["bash", "-c",
      "curl -fsS --max-time 12 --max-filesize 65536 -A omarchy-verse-of-day -- "
      + Model.YOUVERSION_VOTD_URL + " | head -c 65536"]
    stdout: StdioCollector {
      onStreamFinished: {
        if (Model.tooLarge(text, Model.MAX_YOUVERSION_BYTES)) {
          root.loading = false
          root.fetchFailed = true
          root.statusNote = "YouVersion response too large"
          return
        }
        var ref = Model.parseYouVersionVotd(text)
        if (!ref) {
          root.loading = false
          root.fetchFailed = true
          root.statusNote = "Couldn’t get today’s YouVersion reference"
          return
        }
        root.pendingReference = ref
        // $1 is the Midvash URL — keeps it out of the shell string body
        textProc.command = ["bash", "-c",
          "curl -fsS --max-time 10 --max-filesize 16384 -A omarchy-verse-of-day -- \"$1\" | head -c 16384",
          "midvash", Model.midvashUrl(ref, root.preferredVersion)]
        textProc.running = true
      }
    }
    onExited: function(code, status) {
      if (code !== 0 && root.loading && !textProc.running) {
        root.loading = false
        root.fetchFailed = true
        root.statusNote = "Offline — try again later"
      }
    }
  }

  // Step 2: Midvash text in preferred version
  Process {
    id: textProc
    stdout: StdioCollector {
      onStreamFinished: {
        if (Model.tooLarge(text, Model.MAX_MIDVASH_BYTES)) {
          root.loading = false
          root.fetchFailed = true
          root.statusNote = "Verse response too large"
          return
        }
        var parsed = Model.parseMidvash(text, Model.todayKey(), root.preferredVersion)
        if (parsed.text) {
          if (!parsed.reference && root.pendingReference)
            parsed.reference = Model.sanitizeDisplayText(root.pendingReference, Model.MAX_REFERENCE_CHARS)
          root.applyVerse(parsed)
        } else {
          root.loading = false
          root.fetchFailed = true
          root.statusNote = "Couldn’t load " + root.preferredVersion + " text"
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

  Process { id: cacheWriteProc }
  Process { id: prefsWriteProc }
  Process { id: copyProc }

  Component.onCompleted: root.close()

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened && root.anchorItem !== null && root.bar !== null
    focusTarget: keyCatcher
    centerOnBar: true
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
        } else if (event.key === Qt.Key_V && (event.modifiers & Qt.ControlModifier)) {
          root.cycleVersion()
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
          textFormat: Text.PlainText
          text: verseReference + " · " + verseVersion
          color: root.barForeground
          opacity: 0.75
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.body
          wrapMode: Text.WordWrap
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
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
            text: verseVersion
            tooltipText: "Cycle ESV → NIV → KJV (Ctrl+V)"
            onPressed: function(b) { if (b === Qt.LeftButton) root.cycleVersion() }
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
          textFormat: Text.PlainText
          text: statusNote
          color: root.barForeground
          opacity: 0.6
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }

        Text {
          width: parent.width
          text: "VOTD calendar via YouVersion · text via Midvash · Escape to close"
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
