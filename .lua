-- MyHub by primeautodev-max
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/primeautodev-max/lnwj/main/.lua"))()

local BASE = "https://raw.githubusercontent.com/primeautodev-max/lnwj/main"

local CATALOG = {
    {
        name      = "Steal An Egg",
        placeIds  = { 107778070777162 },
        universeId = 10563114921,
        url       = BASE .. "/games/sae.lua",
    },
    -- เพิ่มเกมอื่น:
    -- { name = "Blox Fruits", placeIds = { 2753915549 }, universeId = 0, url = BASE .. "/games/bloxfruits.lua" },
}

-- ตรวจ PlaceId ตรงกับเกมไหน → โหลดทันที
for _, entry in CATALOG do
    for _, pid in entry.placeIds do
        if pid == game.PlaceId then
            loadstring(game:HttpGet(entry.url))()
            return
        end
    end
end

-- ไม่ตรงกับเกมไหน → แสดง Hub เลือกเกม
local Rayfield = loadstring(game:HttpGet("https://sirius.menu/gen2"))()
local window   = Rayfield:CreateWindow({ name = "MyHub", sidebarLayout = false })
local tab      = window:CreateTab({ name = "เกม", icon = "layout-grid" })

for _, entry in CATALOG do
    tab:CreateButton({
        name     = entry.name,
        callback = function()
            loadstring(game:HttpGet(entry.url))()
        end,
    })
end
