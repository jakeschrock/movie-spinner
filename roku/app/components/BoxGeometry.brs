' Made by roku/tools/build_assets.py (change BOX_* there and rebuild): the camera BoxPainter paints the
' VHS box with. The box's front is w x h, its spine d deep; size is the painting's.
function boxGeometry() as Object
    return {
        w: 400, h: 700, d: 110
        cos: 0.866025, sin: 0.500000, dist: 3000, eye: 300, camX: 145.705
        ox: 197.528, oy: -270.119, size: [389, 733], shadowPad: 60
    }
end function
