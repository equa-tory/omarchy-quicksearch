pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Ui
import "Router.js" as Router

// Keyboard-summoned search overlay. The shell mounts this once (keepLoaded)
// and drives it through open()/close()/toggle(); `opened` is what toggle()
// reads to decide direction.
Item {
  id: root

  // Injected by the shell host on load (see shell.qml configure paths).
  property string omarchyPath: ""
  property var shell: null
  property var manifest: null

  property bool opened: false
  property int view: 0            // 0 = search, 1 = editor

  // Normalized config + a one-line problem string when the file is unusable.
  property var cfg: Router.DEFAULT_CONFIG
  property string cfgWarning: ""

  readonly property string configPath: (Quickshell.env("HOME") || "~") + "/.config/omarchy/quicksearch.json"
  readonly property string pluginId: (manifest && manifest.id) ? manifest.id : "io.github.equa-tory.quicksearch"

  // -------------------------------------------------------------- shell API

  function open(payloadJson) {
    var wantsEditor = false
    try {
      var payload = payloadJson ? JSON.parse(payloadJson) : null
      wantsEditor = payload && (payload.view === "editor" || payload.edit === true)
    } catch (e) {
      // A non-JSON payload just means "open the search view".
    }
    root.view = wantsEditor ? 1 : 0
    root.opened = true
    field.text = ""
    if (!wantsEditor) {
      Qt.callLater(function () {
        if (root.opened) {
          field.forceActiveFocus()
          field.selectAll()
        }
      })
    }
  }

  function close() {
    root.opened = false
    root.view = 0
  }

  function dismiss() {
    root.close()
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide(root.pluginId)
  }

  function toggle() {
    if (root.opened) root.dismiss()
    else root.open("{}")
  }

  // ----------------------------------------------------------------- config

  function applyConfig(text) {
    var out = Router.normalizeConfig(text)
    root.cfg = out.config
    root.cfgWarning = out.warning
  }

  // Single writer. Editor changes funnel through here so the file has one
  // owner and the in-memory config updates immediately (before the watcher
  // round-trips).
  function saveConfig(nextConfig) {
    var normalized = Router.normalizeConfig(nextConfig)
    root.cfg = normalized.config
    root.cfgWarning = normalized.warning
    configFile.setText(JSON.stringify(normalized.config, null, 2) + "\n")
  }

  FileView {
    id: configFile
    path: root.configPath
    watchChanges: true
    printErrors: false
    onLoaded: root.applyConfig(text())
    onFileChanged: reload()
    // First run: no file yet. Seed it from the defaults so the user has
    // something to edit, and so the panel isn't stuck on an empty config.
    onLoadFailed: {
      root.applyConfig("")
      configFile.setText(JSON.stringify(Router.DEFAULT_CONFIG, null, 2) + "\n")
    }
  }

  // ----------------------------------------------------------------- launch

  function runSearch(forceDefault) {
    var r = Router.resolve(root.cfg, field.text, forceDefault === true)
    if (r.mode === "empty")
      return
    if (r.mode === "error") {
      root.cfgWarning = r.message
      return
    }
    Quickshell.execDetached(["omarchy", "launch", "browser", r.url])
    field.text = ""
    root.dismiss()
  }

  function prefill(keyword) {
    field.text = keyword + " "
    field.cursorPosition = field.text.length
    field.forceActiveFocus()
  }

  // ------------------------------------------------------------------- view

  PanelWindow {
    id: panel
    visible: root.opened
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.namespace: "omarchy-quicksearch"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore

    Rectangle {
      anchors.fill: parent
      color: Color.menu.scrim
    }

    MouseArea {
      anchors.fill: parent
      onClicked: root.dismiss()
    }

    BorderSurface {
      id: card
      width: Math.min(Style.space(640), panel.width - Style.gapsOut * 4)
      height: contentColumn.implicitHeight + contentTopInset + contentBottomInset
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.top: parent.top
      anchors.topMargin: Math.max(Style.space(80), panel.height * 0.16)
      radius: Style.cornerRadius
      color: Color.menu.background
      borderSpec: Border.surfaceSpec("menu", "border", Color.menu.border, Math.max(1, Style.space(2)))
      padding: Style.spacing.panelPadding

      // Swallow clicks so they don't fall through to the dismiss layer.
      MouseArea { anchors.fill: parent; onClicked: {} }

      Column {
        id: contentColumn
        x: card.contentLeftInset
        y: card.contentTopInset
        width: card.width - card.contentLeftInset - card.contentRightInset
        spacing: Style.space(12)

        // ---------------------------------------------------- search view
        Column {
          width: parent.width
          spacing: Style.space(12)
          visible: root.view === 0

          Row {
            width: parent.width
            spacing: Style.space(10)

            Text {
              text: "󰍉"
              color: Color.menu.selectedText
              font.family: Style.font.family
              font.pixelSize: Style.font.heading
              anchors.verticalCenter: parent.verticalCenter
            }

            Column {
              width: parent.width - Style.space(28)
              spacing: Style.space(1)
              anchors.verticalCenter: parent.verticalCenter

              Text {
                text: "Quicksearch"
                color: Color.menu.text
                font.family: Style.font.family
                font.pixelSize: Style.font.title
                font.weight: Font.DemiBold
              }
              Text {
                text: "Type to search  ·  \"" + root.cfg.defaultEngine + "\" is the default"
                color: Qt.darker(Color.menu.text, 1.5)
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
              }
            }
          }

          TextField {
            id: field
            width: parent.width
            placeholderText: "Search, a keyword like \"v cats\", or a URL…"
            foreground: Color.menu.text
            accent: Color.menu.selectedText
            font.family: Style.font.family
            font.pixelSize: Style.font.subtitle
            maximumLength: 2000

            Keys.onPressed: function (event) {
              var ctrl = (event.modifiers & Qt.ControlModifier) !== 0
              if (event.key === Qt.Key_Escape) {
                if (field.text.length > 0) field.text = ""
                else root.dismiss()
                event.accepted = true
              } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.runSearch(ctrl)
                event.accepted = true
              } else if (ctrl && (event.key === Qt.Key_Comma)) {
                root.view = 1
                event.accepted = true
              }
            }
          }

          // Where Enter will land, resolved live.
          Text {
            width: parent.width
            text: {
              var p = Router.previewText(root.cfg, field.text, false)
              return p.length ? p : " "
            }
            elide: Text.ElideRight
            color: Color.menu.selectedText
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }

          // Quicklink chips — click to prefill "<keyword> ".
          Flow {
            width: parent.width
            spacing: Style.space(6)

            Repeater {
              model: root.cfg.engines

              delegate: Rectangle {
                id: chip
                required property var modelData
                readonly property bool isDefault: modelData.keyword === root.cfg.defaultEngine
                implicitWidth: chipRow.implicitWidth + Style.space(16)
                implicitHeight: chipRow.implicitHeight + Style.space(10)
                radius: Style.cornerRadius > 0 ? Style.cornerRadius : Style.space(4)
                color: chipHover.hovered ? Color.menu.selectedBackground
                                         : Qt.rgba(Color.menu.text.r, Color.menu.text.g, Color.menu.text.b, 0.05)
                border.width: chip.isDefault ? Math.max(1, Style.space(1)) : 0
                border.color: Color.menu.selectedText

                Row {
                  id: chipRow
                  anchors.centerIn: parent
                  spacing: Style.space(6)

                  Text {
                    visible: chip.modelData.icon && chip.modelData.icon.length > 0
                    text: chip.modelData.icon
                    color: Color.menu.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.bodySmall
                    anchors.verticalCenter: parent.verticalCenter
                  }
                  Text {
                    text: chip.modelData.keyword
                    color: Color.menu.selectedText
                    font.family: Style.font.family
                    font.pixelSize: Style.font.bodySmall
                    font.weight: Font.DemiBold
                    anchors.verticalCenter: parent.verticalCenter
                  }
                  Text {
                    text: chip.modelData.name
                    color: Qt.darker(Color.menu.text, 1.4)
                    font.family: Style.font.family
                    font.pixelSize: Style.font.bodySmall
                    anchors.verticalCenter: parent.verticalCenter
                  }
                }

                HoverHandler { id: chipHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.prefill(chip.modelData.keyword) }
              }
            }
          }

          Text {
            width: parent.width
            visible: root.cfgWarning.length > 0
            text: "⚠  " + root.cfgWarning
            wrapMode: Text.WordWrap
            color: "#e0a030"
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }

          Rectangle {
            width: parent.width
            height: Math.max(1, Style.space(1))
            color: Qt.rgba(Color.menu.text.r, Color.menu.text.g, Color.menu.text.b, 0.12)
          }

          Text {
            width: parent.width
            text: "Enter search   ·   Ctrl+Enter force default   ·   Ctrl+,  edit quicklinks   ·   Esc close"
            color: Qt.darker(Color.menu.text, 1.6)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }

        // ---------------------------------------------------- editor view
        Editor {
          width: parent.width
          visible: root.view === 1
          active: root.view === 1
          engines: root.cfg.engines
          defaultEngine: root.cfg.defaultEngine
          menuText: Color.menu.text
          menuAccent: Color.menu.selectedText
          menuSelectedBackground: Color.menu.selectedBackground

          onRequestSave: function (nextConfig) {
            root.saveConfig(nextConfig)
          }
          onRequestClose: {
            root.view = 0
            Qt.callLater(function () { field.forceActiveFocus() })
          }
        }
      }
    }
  }
}
