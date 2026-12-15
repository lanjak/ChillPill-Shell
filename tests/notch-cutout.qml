// NotchCutout reads appledrm's notch files. Run tests/notch-cutout.sh
// (Quickshell loads types only from the folder of the shell file).
// Prints RESULT lines and quits with 0 when every case passes.
import QtQuick
import Quickshell

ShellRoot {
    id: root
    property int failures: 0

    function check(name, ok) {
        console.log("RESULT " + (ok ? "ok   " : "FAIL ") + name)
        if (!ok) failures++
    }

    // no screenName: no process runs, nothing is read
    NotchCutout { id: notch; logicalWidth: 1512 }

    Component.onCompleted: {
        // MacBook Pro 14 (M4 Pro) at scale 2
        notch.parse("shown\n3024 1964 1328 0 368 63 0 20 74\n")
        check("shown panel is active", notch.active)
        check("cutout x in logical px", notch.cutoutX === 664)
        check("cutout width in logical px", notch.cutoutWidth === 184)
        check("strip height in logical px", notch.stripHeight === 37)

        notch.parse("hidden\n3024 1964 1328 0 368 63 0 20 74\n")
        check("hidden notch is not active", !notch.active && notch.cutoutWidth === 0)

        notch.parse("shown\n")
        check("missing geometry is not active", !notch.active)

        notch.parse("shown\n3024 1964 x 0 368 63 0 20 74\n")
        check("bad geometry is not active", !notch.active)

        notch.parse("")
        check("no connector is not active", !notch.active)

        console.log("RESULT " + (failures === 0 ? "PASS" : "FAIL"))
        Qt.exit(failures === 0 ? 0 : 1)
    }
}
