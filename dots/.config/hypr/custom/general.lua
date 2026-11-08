-- Custom general settings

-- Reset blur variant to standard Kawase blur
hl.config({
    decoration = {
        blur = {
            variant = "kawase",
        }
    }
})

-- Hyprglass Liquid Glass Plugin
pcall(function()
    hl.plugin.load(HOME .. "/Projects/hyprglass/hyprglass.so")
end)

if hl.plugin.hyprglass then
    local hg = hl.plugin.hyprglass

    hg.config({
        enabled = true,
        default_theme = "dark",
        default_preset = "pomme",
        layers = {
            enabled = true,
            mask_threshold = 0.15,
        },
    })

    -- Whitelist layers for liquid glass
    hg.layer("quickshell:dock")
    hg.layer("quickshell:verticalBar")
    hg.layer("quickshell:overview")
    hg.layer("quickshell:spotlight")
    hg.layer("quickshell:sidebarLeft")
    hg.layer("quickshell:sidebarRight")
end

