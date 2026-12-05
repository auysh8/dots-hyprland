hl.bind("SUPER + Escape", hl.dsp.exec_cmd("qs -c ii ipc call system-monitor toggle"), { description = "Shell: Toggle system monitor" })
hl.bind("SUPER + ALT + N", hl.dsp.global("quickshell:notesToggle"), { description = "Shell: Toggle notes" })
hl.unbind("SUPER + I")
hl.bind("SUPER + I", hl.dsp.exec_cmd("qs -c ii ipc call settings toggle"), { description = "Shell: Toggle settings" })

-- Close window safely with debounce (prevents closing multiple windows and disarms Quickshell Super-release grab)
local is_closing = false
hl.unbind("SUPER + Q")
hl.bind("SUPER + Q", function()
    if is_closing then return end
    is_closing = true
    hl.dispatch(hl.dsp.global("quickshell:searchToggleReleaseInterrupt"))
    hl.dispatch(hl.dsp.window.close())
    if hl.timer then
        hl.timer(function() is_closing = false end, { timeout = 350, type = "oneshot" })
    else
        is_closing = false
    end
end, { repeating = false, release = false, description = "Window: Close safely" })

-- Launch Terminal safely with debounce (prevents launching duplicate terminals and disarms Overview on Super release)
local is_launching_terminal = false
local function launch_terminal_safely()
    if is_launching_terminal then return end
    is_launching_terminal = true
    hl.dispatch(hl.dsp.global("quickshell:searchToggleReleaseInterrupt"))
    hl.dispatch(hl.dsp.exec_cmd(terminal))
    if hl.timer then
        hl.timer(function() is_launching_terminal = false end, { timeout = 500, type = "oneshot" })
    else
        is_launching_terminal = false
    end
end

hl.unbind("SUPER + T")
hl.bind("SUPER + T", launch_terminal_safely, { repeating = false, release = false, description = "App: Terminal safely" })

hl.unbind("SUPER + Return")
hl.bind("SUPER + Return", launch_terminal_safely, { repeating = false, release = false, description = "App: Terminal safely" })
