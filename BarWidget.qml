import QtQuick
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "bobby.verse-of-day"

  // Fixed footprint so Acts 1:21 and 1 Corinthians 1:10 take the same bar space.
  readonly property int pillSize: Style.bar.iconSlot

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ("bar" in target) target.bar = root.bar
    if ("settings" in target) target.settings = root.settings
    if ("anchorItem" in target) target.anchorItem = button
    if ("hostWidget" in target) target.hostWidget = root
  }

  function togglePanel() {
    if (panelLoader.item && panelLoader.item.toggle) panelLoader.item.toggle()
  }

  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false

  function open() {
    if (panelLoader.item && panelLoader.item.openFromHotkey) panelLoader.item.openFromHotkey()
    else if (panelLoader.item && panelLoader.item.open) panelLoader.item.open()
  }

  function close() {
    if (panelLoader.item && panelLoader.item.close) panelLoader.item.close()
  }

  function closeForPopoutSwitch() {
    if (panelLoader.item) panelLoader.item.closeForPopoutSwitch()
  }

  implicitWidth: pillSize
  implicitHeight: pillSize
  width: pillSize
  height: pillSize
  clip: true

  onBarChanged: {
    injectPanel()
    // close on attach — never leave a layershell card parked on the bar
    close()
  }
  onSettingsChanged: injectPanel()

  Component.onCompleted: close()

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  BarIconButton {
    id: button
    anchors.centerIn: parent
    width: root.pillSize
    height: root.pillSize
    bar: root.bar
    // Cross icon — reference/verse live in the centered panel
    text: "\u271D"
    slotSize: root.pillSize
    tooltipText: panelLoader.item && panelLoader.item.verseReference !== ""
                 ? ("Verse of the Day — " + panelLoader.item.verseReference)
                 : "Verse of the Day"

    onPressed: function(b) {
      if (!root.bar) return
      if (b === Qt.RightButton) {
        if (panelLoader.item && panelLoader.item.copyVerse) panelLoader.item.copyVerse()
      } else if (b === Qt.MiddleButton) {
        if (panelLoader.item && panelLoader.item.refresh) panelLoader.item.refresh(true)
      } else {
        root.togglePanel()
      }
    }
  }
}
