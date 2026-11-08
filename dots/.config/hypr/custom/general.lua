-- Custom general settings

-- Apple / Windows Fluent Acrylic Glass Blur
hl.config({
    decoration = {
        blur = {
            enabled = true,
            variant = "acrylic",
            size = 10,
            passes = 3,
            vibrancy = 0.6,
            contrast = 1.05,
            brightness = 1.0,
            popups = true,
            ignore_opacity = true,
            acrylic = {
                refraction = 0.04,
                aberration = 0.025,
                clarity = 0.0,
                bulb = 48.0
            }
        }
    }
})
