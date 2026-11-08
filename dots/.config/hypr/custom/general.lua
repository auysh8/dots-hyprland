-- Custom general settings

-- Aurora Borealis Dynamic Glass Blur
hl.config({
    decoration = {
        blur = {
            enabled = true,
            variant = "aurora",
            size = 10,
            passes = 3,
            vibrancy = 0.6,
            contrast = 1.05,
            brightness = 1.0,
            popups = true,
            ignore_opacity = true,
            aurora = {
                speed = 1.2,
                intensity = 1.0
            }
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

