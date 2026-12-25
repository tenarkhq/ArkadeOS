// VM test only: how many Konsole windows are open and how many of them have a
// place in the automatic tiling (T038); the line goes to kwin-probe-log.py.
var consoles = workspace.windowList().filter(function (w) {
    return w.normalWindow && String(w.resourceClass).indexOf("konsole") >= 0;
});
var tiled = consoles.filter(function (w) { return !!w.tile; });
callDBus("org.arkadeos.Probe", "/", "org.arkadeos.Probe", "Log",
    "konsole=" + consoles.length + " tiled=" + tiled.length);
