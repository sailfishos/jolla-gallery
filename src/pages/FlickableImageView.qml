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
import com.jolla.gallery 1.0

PagedView {
    id: root

    property bool autoPlay
    property alias viewerOnlyMode: overlay.viewerOnlyMode
    readonly property QtObject player: playerLoader.item ? playerLoader.item.player : null
    readonly property bool playing: player && player.playing
    readonly property Item softKeyMenu: overlay.softKeyMenu
    readonly property bool _currentIsVideo: !!currentItem && !currentItem.isImage
    readonly property bool _currentError: !!currentItem && currentItem.error

    function triggerViewerAction(action, immediately) {
        overlay.triggerAction(action, immediately)
    }

    function _togglePlay() {
        playerLoader.active = true
        player.togglePlay()
    }

    function _focusSlider(event) {
        event.accepted = root.SoftKeys.active && overlay._focusSlider()
    }

    function _focusCurrentItem() {
        if (!root.SoftKeys.active || !currentItem) {
            return false
        }
        currentItem.forceActiveFocus()
        return true
    }

    // A key pages even while a video plays, which locks the swipe. moveTo()
    // changes the current item before moving, so onMovingChanged misses it.
    function _step(delta) {
        if (count > 1) {
            if (player) {
                player.reset()
            }
            moveTo((currentIndex + delta + count) % count)
            currentItem.forceActiveFocus()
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

    Component.onCompleted: if (autoPlay) playerLoader.active = true

    // Up and Down from the slider, which leaves them to its parents.
    Keys.onUpPressed: event.accepted = root._focusCurrentItem()
    Keys.onDownPressed: event.accepted = root._focusCurrentItem()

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
        // Under soft keys Up and Down move between the video and its position slider.
        Keys.onUpPressed: root._focusSlider(event)
        Keys.onDownPressed: root._focusSlider(event)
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
                focus: true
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
                    } else if (!playing && root.SoftKeys.active) {
                        overlay.active = true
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
        // Hiding the overlay takes the key focus from its slider.
        onEnabledChanged: if (!enabled && root.activeFocus) root._focusCurrentItem()
        onCreatePlayer: playerLoader.active = true

        source: currentItem ? currentItem.source : ""
        itemId: currentItem ? currentItem.itemId : ""
        isImage: currentItem ? currentItem.isImage : true
        duration: currentItem ? currentItem.duration : 1
        error: currentItem && currentItem.error

        player: root.player
        anchors.fill: parent
        z: model.count + 100

        // Under soft keys Back closes the viewer.
        Private.DismissButton {
            visible: !root.SoftKeys.active
        }
    }

    FileRemover {
        id: fileRemover
    }
}
