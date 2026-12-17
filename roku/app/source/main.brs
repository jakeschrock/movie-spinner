' Flick Pick for Roku: press PLAY on a VCR to pick a movie from your Plex library, then watch it.
' Plain BrightScript; it talks only to plex.tv and your own Plex server. No AI, nothing to pay for.

sub Main(args as Dynamic)
    screen = CreateObject("roSGScreen")
    port = CreateObject("roMessagePort")
    screen.SetMessagePort(port)
    scene = screen.CreateScene("MainScene")
    screen.Show()
    scene.introGo = true ' the intro (the tune, the VCR's display settling on FLICK PICK) starts now
    scene.observeField("exitApp", port)
    while true
        msg = wait(0, port)
        msgType = type(msg)
        if msgType = "roSGScreenEvent"
            if msg.IsScreenClosed() then return
        else if msgType = "roSGNodeEvent"
            if msg.GetField() = "exitApp" and msg.GetData() = true then screen.Close()
        end if
    end while
end sub
