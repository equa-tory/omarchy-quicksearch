pragma ComponentBehavior: Bound

import QtQuick
import qs.Commons
import qs.Ui
import "Router.js" as Router

// Quicklink editor. Lives inside the overlay card (no second window). Every
// committed change is pushed straight back to the parent via requestSave so
// there is exactly one writer of quicksearch.json.
Column {
  id: editor

  property bool active: false
  property var engines: []
  property string defaultEngine: ""

  property color menuText: "white"
  property color menuAccent: "#8ab4f8"
  property color menuSelectedBackground: "#22ffffff"

  signal requestSave(var config)
  signal requestClose()

  spacing: Style.space(12)

  // Working copy. Reassigned wholesale so bindings notice.
  property var draft: []
  property string draftDefault: ""
  property int subview: 0          // 0 = list, 1 = form
  property int editIndex: -1
  property string formError: ""

  onActiveChanged: {
    if (active) {
      editor.resetFromProps()
      Qt.callLater(function () { keyCatcher.forceActiveFocus() })
    }
  }
  onSubviewChanged: if (subview === 0) Qt.callLater(function () { keyCatcher.forceActiveFocus() })

  // Grabs keyboard focus whenever the list view is showing (no TextField
  // owns it there) so Esc leaves the editor instead of falling through to
  // the hidden search field.
  Item {
    id: keyCatcher
    width: 0
    height: 0
    Keys.onEscapePressed: function (event) {
      editor.requestClose()
      event.accepted = true
    }
  }

  function resetFromProps() {
    editor.draft = JSON.parse(JSON.stringify(editor.engines || []))
    editor.draftDefault = editor.defaultEngine
    editor.subview = 0
    editor.editIndex = -1
    editor.formError = ""
  }

  function commit() {
    editor.requestSave({ version: 1, defaultEngine: editor.draftDefault, engines: editor.draft })
  }

  function makeDefault(keyword) {
    editor.draftDefault = keyword
    editor.commit()
  }

  function removeAt(index) {
    var next = editor.draft.slice()
    var removed = next.splice(index, 1)[0]
    editor.draft = next
    if (removed && removed.keyword === editor.draftDefault)
      editor.draftDefault = next.length ? next[0].keyword : ""
    editor.commit()
  }

  function openForm(index) {
    editor.editIndex = index
    editor.formError = ""
    if (index >= 0) {
      var e = editor.draft[index]
      keywordField.text = e.keyword || ""
      nameField.text = e.name || ""
      urlField.text = e.url || ""
      iconField.text = e.icon || ""
    } else {
      keywordField.text = ""
      nameField.text = ""
      urlField.text = ""
      iconField.text = ""
    }
    editor.subview = 1
    Qt.callLater(function () { keywordField.forceActiveFocus() })
  }

  function saveForm() {
    var candidate = {
      keyword: keywordField.text.trim().toLowerCase(),
      name: nameField.text.trim(),
      url: urlField.text.trim(),
      icon: iconField.text.trim()
    }
    var others = editor.draft.slice()
    var originalKeyword = editor.editIndex >= 0 ? editor.draft[editor.editIndex].keyword : ""
    var check = Router.validateEngine(candidate, others, originalKeyword)
    if (!check.ok) {
      editor.formError = check.error
      return
    }
    var next = editor.draft.slice()
    if (editor.editIndex >= 0) {
      if (editor.draftDefault === originalKeyword) editor.draftDefault = candidate.keyword
      next[editor.editIndex] = candidate
    } else {
      next.push(candidate)
    }
    editor.draft = next
    if (!editor.draftDefault) editor.draftDefault = candidate.keyword
    editor.subview = 0
    editor.editIndex = -1
    editor.commit()
  }

  // -------------------------------------------------------------- list view

  Column {
    width: parent.width
    spacing: Style.space(10)
    visible: editor.subview === 0

    Row {
      width: parent.width
      Text {
        text: "Quicklinks"
        color: editor.menuText
        font.family: Style.font.family
        font.pixelSize: Style.font.title
        font.weight: Font.DemiBold
        width: parent.width - doneBtn.width
        anchors.verticalCenter: parent.verticalCenter
      }
      Button {
        id: doneBtn
        text: "Done"
        bordered: true
        foreground: editor.menuText
        accent: editor.menuAccent
        onClicked: editor.requestClose()
      }
    }

    Repeater {
      model: editor.draft

      delegate: Rectangle {
        id: row
        required property var modelData
        required property int index
        readonly property bool isDefault: modelData.keyword === editor.draftDefault

        width: editor.width
        implicitHeight: Style.space(40)
        radius: Style.cornerRadius > 0 ? Style.cornerRadius : Style.space(4)
        color: rowHover.hovered ? editor.menuSelectedBackground
                                : Qt.rgba(editor.menuText.r, editor.menuText.g, editor.menuText.b, 0.04)

        HoverHandler { id: rowHover }

        Row {
          anchors.fill: parent
          anchors.leftMargin: Style.space(10)
          anchors.rightMargin: Style.space(6)
          spacing: Style.space(8)

          Text {
            width: Style.space(16)
            text: row.modelData.icon || "󰌹"
            color: editor.menuText
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignHCenter
          }
          Text {
            text: row.modelData.keyword
            color: editor.menuAccent
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.weight: Font.DemiBold
            width: Style.space(56)
            elide: Text.ElideRight
            anchors.verticalCenter: parent.verticalCenter
          }
          Text {
            text: row.modelData.name + (row.isDefault ? "   (default)" : "")
            color: row.isDefault ? editor.menuText : Qt.darker(editor.menuText, 1.4)
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            width: parent.width - Style.space(56 + 16 + 8 * 3) - actions.width
            elide: Text.ElideRight
            anchors.verticalCenter: parent.verticalCenter
          }

          Row {
            id: actions
            spacing: Style.space(2)
            anchors.verticalCenter: parent.verticalCenter

            Button {
              text: row.isDefault ? "" : ""
              tooltipText: "Make default"
              foreground: editor.menuText
              accent: editor.menuAccent
              enabled: !row.isDefault
              onClicked: editor.makeDefault(row.modelData.keyword)
            }
            Button {
              text: ""
              tooltipText: "Edit"
              foreground: editor.menuText
              accent: editor.menuAccent
              onClicked: editor.openForm(row.index)
            }
            Button {
              text: "✕"
              tooltipText: "Delete"
              foreground: editor.menuText
              accent: editor.menuAccent
              enabled: editor.draft.length > 1
              onClicked: editor.removeAt(row.index)
            }
          }
        }
      }
    }

    Button {
      text: "  Add quicklink"
      bordered: true
      foreground: editor.menuText
      accent: editor.menuAccent
      onClicked: editor.openForm(-1)
    }

    Text {
      width: parent.width
      text: "URL template: use {input} where the query goes. Omit it for a plain bookmark. Esc closes."
      wrapMode: Text.WordWrap
      color: Qt.darker(editor.menuText, 1.6)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }
  }

  // -------------------------------------------------------------- form view

  Column {
    width: parent.width
    spacing: Style.space(10)
    visible: editor.subview === 1

    Keys.onEscapePressed: function (event) {
      editor.subview = 0
      editor.editIndex = -1
      event.accepted = true
    }

    Text {
      text: editor.editIndex >= 0 ? "Edit quicklink" : "New quicklink"
      color: editor.menuText
      font.family: Style.font.family
      font.pixelSize: Style.font.title
      font.weight: Font.DemiBold
    }

    component FieldLabel: Text {
      color: Qt.darker(editor.menuText, 1.4)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    FieldLabel { text: "Keyword" }
    TextField {
      id: keywordField
      width: parent.width
      placeholderText: "v"
      foreground: editor.menuText
      accent: editor.menuAccent
      onAccepted: editor.saveForm()
    }

    FieldLabel { text: "Name" }
    TextField {
      id: nameField
      width: parent.width
      placeholderText: "YouTube"
      foreground: editor.menuText
      accent: editor.menuAccent
      onAccepted: editor.saveForm()
    }

    FieldLabel { text: "URL template" }
    TextField {
      id: urlField
      width: parent.width
      placeholderText: "https://www.youtube.com/results?search_query={input}"
      foreground: editor.menuText
      accent: editor.menuAccent
      font.pixelSize: Style.font.bodySmall
      onAccepted: editor.saveForm()
    }

    FieldLabel { text: "Icon glyph (optional)" }
    TextField {
      id: iconField
      width: parent.width
      placeholderText: ""
      foreground: editor.menuText
      accent: editor.menuAccent
      onAccepted: editor.saveForm()
    }

    Text {
      width: parent.width
      visible: editor.formError.length > 0
      text: "⚠  " + editor.formError
      wrapMode: Text.WordWrap
      color: "#e0a030"
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    Row {
      spacing: Style.space(8)
      Button {
        text: "Save"
        bordered: true
        foreground: editor.menuText
        accent: editor.menuAccent
        onClicked: editor.saveForm()
      }
      Button {
        text: "Cancel"
        foreground: editor.menuText
        accent: editor.menuAccent
        onClicked: { editor.subview = 0; editor.editIndex = -1 }
      }
    }
  }
}
