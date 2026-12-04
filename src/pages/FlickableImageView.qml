// SPDX-FileCopyrightText: 2012-2023 Jolla Ltd.
// SPDX-FileCopyrightText: 2019 Open Mobile Platform LLC.
// SPDX-FileCopyrightText: 2025 Jolla Mobile Ltd
//
// SPDX-License-Identifier: BSD-3-Clause

import QtQuick 2.0
import Sailfish.Silica 1.0
import Sailfish.Silica.private 1.0 as Private
import QtMultimedia 5.0
import Sailfish.Gallery 1.0
import Sailfish.Ambience 1.0
import com.jolla.gallery 1.0

PagedView {
    id: root

    property bool autoPlay
    property alias viewerOnlyMode: overlay.viewerOnlyMode
    readonly property QtObject player: playerLoader.item ? playerLoader.item.player : null
    readonly property bool playing: player && player.playing
    readonly property bool _currentIsVideo: !!currentItem && !currentItem.isImage
    readonly property bool _currentError: !!currentItem && currentItem.error

    function triggerViewerAction(action, immediately) {
        overlay.triggerAction(action, immediately)
    }

    function _togglePlay() {
        playerLoader.active = true
        player.togglePlay()
    }

    function _step(delta) {
        if (interactive) {
            moveTo((currentIndex + delta + count) % count)
        }
    }

    SoftKeys.center: SoftKeyAction {
        text: {
            if (!root._currentIsVideo || root._currentError) {
                return ""
            } else if (root.playing) {
                //% "Pause"
                return qsTrId("gallery-la-softkey_pause")
            }
            //% "Play"
            return qsTrId("gallery-la-softkey_play")
        }
        enabled: root._currentIsVideo && !root._currentError
        onTriggered: root._togglePlay()
    }

    // The Options menu, carrying the actions of the buttons hidden under soft keys.
    readonly property Item menu: ContextMenu {
        MenuItem {
            //% "Delete"
            text: qsTrId("gallery-me-delete")
            visible: overlay.deletingAllowed
            onClicked: overlay.remove()
        }

        MenuItem {
            //% "Share"
            text: qsTrId("gallery-me-share")
            visible: overlay.sharingAllowed
            onClicked: overlay.triggerAction("share")
        }

        MenuItem {
            //% "Edit"
            text: qsTrId("gallery-me-edit")
            visible: overlay.editingAllowed
            onClicked: overlay.triggerAction("edit")
        }

        MenuItem {
            //% "Details"
            text: qsTrId("gallery-me-details")
            visible: overlay.localFile
            onClicked: pageStack.animatorPush("Sailfish.Gallery.DetailsPage",
                                              { "source": overlay.source, "isImage": overlay.isImage })
        }

        MenuItem {
            id: ambienceEntry

            property bool _creating

            //% "Create ambience"
            text: qsTrId("gallery-me-create_ambience")
            visible: overlay.ambienceAllowed
            enabled: !_creating
            onClicked: {
                _creating = true
                Ambience.create(overlay.source, function (ambienceId) {
                    pageStack.animatorPush("com.jolla.gallery.ambience.AmbienceSettingsDialog",
                                           { "contentId": ambienceId })
                    ambienceEntry._creating = false
                })
            }
        }

        MenuItem {
            //% "Back 10 seconds"
            text: qsTrId("gallery-me-skip_back")
            visible: root._currentIsVideo && !root._currentError
            enabled: !player || player.position !== 0
            onClicked: overlay.seekBackward()
        }

        MenuItem {
            //% "Forward 10 seconds"
            text: qsTrId("gallery-me-skip_forward")
            visible: root._currentIsVideo && !root._currentError
            enabled: !player || player.position !== player.duration
            onClicked: overlay.seekForward()
        }
    }

    Component.onCompleted: if (autoPlay) playerLoader.active = true

    interactive: count > 1 && !(!overlay.active && playing)

    property Item previousItem
    onMovingChanged: {
        if (moving) {
            previousItem = currentItem
        } else if (player && previousItem != currentItem) {
            player.reset()
        }
    }

    delegate: Loader {
        readonly property url source: model.url
        readonly property bool isImage: model.mimeType.indexOf("image/") == 0
        readonly property string itemId: model.itemId !== undefined ? model.itemId : ""
        readonly property int duration: model.duration !== undefined ? model.duration : 1
        readonly property bool isCurrentItem: PagedView.isCurrentItem
        readonly property bool playing: root.playing && isCurrentItem
        readonly property bool error: item && item.error

        // Delay Poster creation until we're in playing state. Without this when auto playing
        // poster will blink at the beginning.
        active: !autoPlay
        onPlayingChanged: {
            if (autoPlay && playing) {
                active = true
            }
        }

        width: root.width
        height: root.height
        sourceComponent: isImage ? imageComponent : videoComponent

        // Left and Right page through the items as a drag does; the overlay's buttons
        // lie outside the item, so they keep the arrow keys for moving between them.
        Keys.onLeftPressed: root._step(-1)
        Keys.onRightPressed: root._step(1)
        asynchronous: !isCurrentItem

        Component {
            id: imageComponent

            ImageViewer {
                onZoomedChanged: overlay.active = !zoomed
                onClicked: {
                    if (zoomed) {
                        zoomOut()
                    } else {
                        overlay.active = !overlay.active
                    }
                }

                source: model.url
                active: isCurrentItem
                contentRotation: -model.orientation
                viewMoving: root.moving
            }
        }

        Component {
            id: videoComponent

            VideoPoster {
                onClicked: overlay.active = !overlay.active
                onDoubleClicked: overlay.seekForward()
                onTogglePlay: root._togglePlay()

                source: model.url
                mimeType: model.mimeType
                playing: player && player.playing
                loaded: player && player.loaded
                busy: autoPlay && player && !player.hasVideo && !player.hasError
                onBusyChanged: if (!busy) { busy = false } // remove binding

                contentWidth: root.width
                contentHeight: root.height
                overlayMode: overlay.active
            }
        }
    }

    Loader {
        id: playerLoader

        parent: root.contentItem
        z: -1
        active: false
        width: root.width
        height: root.height
        sourceComponent: GalleryVideoOutput {
            player: GalleryMediaPlayer {
                autoPlay: root.autoPlay
                active: currentItem && !currentItem.isImage && Qt.application.active
                source: (currentItem && !currentItem.isImage) ? currentItem.source : ""
                onPlayingChanged: {
                    if (playing && overlay.active) {
                        // go fullscreen for playback if triggered via Play icon.
                        overlay.active = false
                    }
                }
                onLoadedChanged: if (loaded) playerLoader.anchors.centerIn = currentItem
                onDisplayError: root.currentItem.item.displayError()
            }
        }
    }

    GalleryOverlay {
        id: overlay

        onRemove: {
            var source = overlay.source
            //: Delete an image
            //% "Deleting"
            remorseAction(qsTrId("gallery-la-deleting"), function() {
                fileRemover.deleteFiles([source])
                if (source === overlay.source) pageStack.pop()
            })
        }
        onEdited: window.startPage.showImage([image])
        onCreatePlayer: playerLoader.active = true

        source: currentItem ? currentItem.source : ""
        itemId: currentItem ? currentItem.itemId : ""
        isImage: currentItem ? currentItem.isImage : true
        duration: currentItem ? currentItem.duration : 1
        error: currentItem && currentItem.error

        player: root.player
        anchors.fill: parent
        z: model.count + 100

        // The Options entries carry the buttons' actions, and Back closes the viewer.
        Binding {
            target: overlay.detailsButton
            property: "visible"
            value: false
            when: root.SoftKeys.active
        }

        Binding {
            target: overlay.topFade
            property: "visible"
            value: false
            when: root.SoftKeys.active
        }

        // The column holding the toolbar and the video slider. Hidden by opacity,
        // because the entries read what is allowed from its buttons' visible.
        Binding {
            target: overlay.toolbar.parent
            property: "opacity"
            value: 0.0
            when: root.SoftKeys.active
        }

        Binding {
            target: overlay.toolbar.parent
            property: "enabled"
            value: false
            when: root.SoftKeys.active
        }

        Private.DismissButton {
            visible: !root.SoftKeys.active
        }
    }

    FileRemover {
        id: fileRemover
    }
}
