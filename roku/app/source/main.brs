' Flick Pick for Roku: press PLAY on a VCR to pick a movie from your Plex library, then watch it.
' Plain BrightScript; it talks only to plex.tv and your own Plex server. No AI, nothing to pay for.

sub Main(args as Dynamic)
    ' The title tune, first thing, so it starts with the splash picture (VCR SOUNDS: OFF keeps it quiet).
    ' Kept in a variable here so it plays on to the end.
    tune = invalid
    if CreateObject("roRegistrySection", "RentalRoulette").Read("sound") <> "off"
        tune = CreateObject("roAudioResource", "pkg:/sounds/title.wav")
        if tune <> invalid then tune.Trigger(40)
    end if
    screen = CreateObject("roSGScreen")
    port = CreateObject("roMessagePort")
    screen.SetMessagePort(port)
    scene = screen.CreateScene("MainScene")
    screen.Show()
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
