import QtQuick
import QtQuick.Shapes
import QtQuick.Particles

// Hintergrund: Glutschimmer und aufsteigende Funken (oder Nordlicht und Eis, Theme.particleStyle), Parallaxe zur Maus.
Item {
    id: root

    // false, wenn das Fenster nicht sichtbar oder minimiert ist: Animationen und Partikel pausieren.
    property bool running: true
    // Mausposition relativ zur Mitte, -1 bis 1.
    property point pointer: Qt.point(0, 0)
    // Funken steigen von unten auf und glühen, Eis fällt von oben (Theme.particleStyle).
    readonly property bool sparks: Theme.sparks
    readonly property url glowSprite: Qt.resolvedUrl("../assets/glow.png")

    Rectangle {
        anchors.fill: parent
        color: Theme.base
    }

    // Ein weicher Farbfleck des Nordlichts, der langsam wandert.
    component AuroraBlob: Shape {
        id: blob
        property color tint
        property real strength: 0.07
        property real driftX: 200
        property real driftY: 120
        property int period: 40000
        property real originX
        property real originY

        width: 1000
        height: 760
        x: originX - width / 2
        y: originY - height / 2
        opacity: strength

        ShapePath {
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: blob.width / 2; centerY: blob.height / 2
                focalX: centerX; focalY: centerY
                centerRadius: blob.width / 2
                GradientStop { position: 0; color: blob.tint }
                GradientStop { position: 0.55; color: Theme.alpha(blob.tint, 0.35) }
                GradientStop { position: 1; color: "transparent" }
            }
            startX: 0; startY: 0
            PathLine { x: blob.width; y: 0 }
            PathLine { x: blob.width; y: blob.height }
            PathLine { x: 0; y: blob.height }
            PathLine { x: 0; y: 0 }
        }

        transform: Translate { id: drift }

        SequentialAnimation {
            running: root.running
            loops: Animation.Infinite
            ParallelAnimation {
                NumberAnimation { target: drift; property: "x"; to: blob.driftX; duration: blob.period; easing.type: Easing.InOutSine }
                NumberAnimation { target: drift; property: "y"; to: blob.driftY; duration: blob.period * 1.3; easing.type: Easing.InOutSine }
            }
            ParallelAnimation {
                NumberAnimation { target: drift; property: "x"; to: -blob.driftX * 0.6; duration: blob.period * 1.1; easing.type: Easing.InOutSine }
                NumberAnimation { target: drift; property: "y"; to: -blob.driftY * 0.5; duration: blob.period * 0.9; easing.type: Easing.InOutSine }
            }
        }
    }

    Item {
        id: aurora
        anchors.fill: parent
        x: root.pointer.x * -6
        y: root.pointer.y * -4

        // Funken: warmer Glutschimmer von unten. Eis: Nordlicht oben.
        AuroraBlob {
            tint: Theme.glowA; strength: root.sparks ? 0.09 : 0.08; period: 46000; driftY: root.sparks ? -60 : 120
            originX: aurora.width * 0.3; originY: aurora.height * (root.sparks ? 1.1 : 0.05)
        }
        AuroraBlob {
            tint: Theme.glowB; strength: root.sparks ? 0.12 : 0.06; driftX: -260; period: 52000; driftY: root.sparks ? -40 : 120
            originX: aurora.width * 0.85; originY: aurora.height * (root.sparks ? 1.05 : 0.3)
        }
        AuroraBlob {
            tint: Theme.glowC; strength: root.sparks ? 0.035 : 0.05; period: 61000; driftY: root.sparks ? -80 : -160
            originX: aurora.width * 0.6; originY: aurora.height * (root.sparks ? 1.2 : 1.0)
        }
    }

    // Eine Partikelebene; Tiefe über Größe, Tempo und Deckkraft (factor: Parallaxe, windX: Neigung in Grad).
    component IceLayer: Item {
        id: iceLayer
        property real factor: 10
        property url sprite: root.glowSprite
        property color tint: Theme.particleFar
        property real particleAlpha: 0.5
        property real rate: 2
        property int life: 30000
        property real size: 6
        property real sizeSpread: 4
        property real speed: 20
        property real spin: 0
        property real windX: 8

        x: -60 + Math.round(root.pointer.x * -factor)
        y: -60 + Math.round(root.pointer.y * -factor)
        width: root.width + 120
        height: root.height + 120
        Behavior on x { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }

        ParticleSystem {
            id: particles
            anchors.fill: parent
            paused: !root.running
        }

        ImageParticle {
            system: particles
            anchors.fill: parent
            source: iceLayer.sprite
            color: iceLayer.tint
            colorVariation: root.sparks ? 0.2 : 0.08
            alpha: iceLayer.particleAlpha
            alphaVariation: iceLayer.particleAlpha * 0.4
            rotationVariation: iceLayer.spin > 0 ? 180 : 0
            rotationVelocityVariation: iceLayer.spin
            entryEffect: ImageParticle.Fade
        }

        Emitter {
            system: particles
            x: 0; y: root.sparks ? iceLayer.height + 20 : -20
            width: iceLayer.width; height: 1
            emitRate: iceLayer.rate
            lifeSpan: iceLayer.life
            // Startet so, als liefe es schon, damit der Bildschirm nicht leer beginnt.
            startTime: iceLayer.life
            size: iceLayer.size
            sizeVariation: iceLayer.sizeSpread
            velocity: AngleDirection { angle: root.sparks ? -90 + iceLayer.windX : 90 - iceLayer.windX; angleVariation: 10; magnitude: iceLayer.speed; magnitudeVariation: iceLayer.speed * 0.35 }
        }

        Wander {
            system: particles
            anchors.fill: parent
            xVariance: iceLayer.speed * 1.4
            pace: iceLayer.speed
        }

    }

    IceLayer { factor: 6; particleAlpha: 0.35; rate: 1.6; life: 60000; size: 5; sizeSpread: 3; speed: 18; windX: 3 }
    IceLayer { factor: 14; particleAlpha: 0.55; rate: 0.9; life: 30000; size: 12; sizeSpread: 5; speed: 34; windX: 6; tint: Theme.particleMid }
    // Vorderste Ebenen: als Eis wenige Schneeflocken und Hexagone, als Funken helle Glutpunkte (wenige gelbliche).
    IceLayer {
        factor: 26; rate: root.sparks ? 0.15 : 0.16; life: 21000; speed: 50; windX: 10; tint: Theme.particleSprite
        sprite: root.sparks ? root.glowSprite : Qt.resolvedUrl("../assets/snowflake.png")
        particleAlpha: root.sparks ? 0.85 : 0.22; size: root.sparks ? 7 : 22; sizeSpread: root.sparks ? 3 : 6; spin: root.sparks ? 0 : 25
    }
    IceLayer {
        factor: 30; rate: root.sparks ? 0.35 : 0.1; life: 19000; speed: 56; windX: 10; tint: Theme.particleSpriteAlt
        sprite: root.sparks ? root.glowSprite : Qt.resolvedUrl("../assets/hexagon.png")
        particleAlpha: root.sparks ? 0.7 : 0.16; size: root.sparks ? 5 : 18; sizeSpread: root.sparks ? 2 : 6; spin: root.sparks ? 0 : 18
    }

    // Abdunklung zum Rand hin, damit die Karten klar lesbar bleiben.
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 1; color: Theme.alpha(Theme.base, 0.55) }
        }
    }
}
