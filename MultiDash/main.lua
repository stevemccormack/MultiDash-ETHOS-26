local widget = assert(loadfile("SCRIPTS:/MultiDash/widget.lua"))()

local function init()
  system.registerWidget({
    key = "mdash",
    name = "MultiDash",
    title = false,
    create = widget.create,
    paint = widget.paint,
    wakeup = widget.wakeup,
    configure = widget.configure,
    read = widget.read,
    write = widget.write,
    destroy = widget.destroy,
  })
end

return {init = init}
