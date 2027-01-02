local mods, cache = {}, {}
local function import(n)
  if cache[n] == nil then cache[n] = mods[n]() or true end
  return cache[n]
end
mods["autostop"] = function()
local env = getgenv()
local UI = import("ui")
local core = import("core")
local invoke, stats = core.invoke, core.stats

-- "Berhenti otomatis": minutes since AUTO/UPGRADE came on, or money earned this session
task.spawn(function()
    local since
    while env.JuraganUIDestroy == UI.Destroy do
        if UI.get("AUTO") or UI.get("UPGRADE") then
            since = since or os.clock()
            local minutes, target = UI.get("Setelah", 0), UI.get("Duit mencapai", 0)
            if UI.get("Berhenti otomatis") and ((minutes > 0 and os.clock() - since >= minutes * 60)
                or (target > 0 and stats.income >= target * 1000000)) then
                UI.set("AUTO", false)
                UI.set("UPGRADE", false)
            end
        else
            since = nil
        end
        task.wait(1)
    end
end)

end
mods["core"] = function()
local env = getgenv()
local UI = import("ui")

-- detailed request log: arguments, raw reply, and what changed in the state
local function ser(value, depth)
    if type(value) == "string" then return string.format("%q", value) end
    if type(value) ~= "table" then return tostring(value) end
    if depth >= 3 then return "{...}" end
    local parts = {}
    for k, v in pairs(value) do
        if #parts >= 20 then table.insert(parts, "...") break end
        table.insert(parts, tostring(k) .. "=" .. ser(v, depth + 1))
    end
    return "{" .. table.concat(parts, ", ") .. "}"
end

local function flatten(value, path, out, depth)
    if type(value) ~= "table" or depth >= 5 then
        out[path] = type(value) == "table" and "{...}" or tostring(value)
        return out
    end
    for k, v in pairs(value) do flatten(v, path .. "." .. tostring(k), out, depth + 1) end
    return out
end

local baseline = {} -- top-level state key -> last value received
local PARTIAL = { Rooms = true, Lots = true } -- replies may carry only some entries
local function changes(state)
    local list = {}
    for key, value in pairs(state) do
        local old = baseline[key]
        if old ~= nil and key ~= "Version" then
            local before = flatten(old, tostring(key), {}, 0)
            local after = flatten(value, tostring(key), {}, 0)
            for path, v in pairs(after) do
                if before[path] ~= v then table.insert(list, path .. ": " .. tostring(before[path]) .. " -> " .. v) end
            end
            if not PARTIAL[key] then
                for path, v in pairs(before) do
                    if after[path] == nil then table.insert(list, path .. ": " .. v .. " -> hilang") end
                end
            end
        end
    end
    table.sort(list)
    return list
end

local repeats = {} -- request signature -> successes in a row with an unchanged state
local function trace_request(seconds, reply, action, args)
    local ok, result, state = reply[1], reply[2], reply[3]
    if action == "State" and ok and type(state) == "table" then
        for key, value in pairs(state) do baseline[key] = value end
        return
    end
    local signature = tostring(action) .. " " .. ser(args, 0)
    local line = string.format("REQ %s | %.2fs | ok=%s | result=%s", signature, seconds, tostring(ok),
        string.sub(ser(result, 0), 1, 500))
    if type(state) ~= "table" then
        UI.trace(line .. " | state=" .. tostring(state))
        return
    end
    local list = changes(state)
    for key, value in pairs(state) do baseline[key] = value end
    local shown = table.concat(list, "; ", 1, math.min(#list, 25))
    if #list > 25 then shown ..= "; +" .. (#list - 25) .. " lagi" end
    UI.trace(line .. " | berubah=" .. (#list > 0 and shown or "TIDAK ADA"))
    if result and #list == 0 then
        repeats[signature] = (repeats[signature] or 0) + 1
        if repeats[signature] >= 3 then
            UI.trace("!! ULANG " .. signature .. " x" .. repeats[signature] .. ", dibalas sukses tapi state tidak berubah")
        end
    else
        repeats[signature] = nil
    end
end

-- both halves share one request queue: the server answers bare nil to overlapping calls
local busy = false
local function invoke(remote, ...)
    while busy do task.wait(0.05) end
    busy = true
    local started = os.clock()
    local reply = table.pack(pcall(remote.InvokeServer, remote, ...))
    busy = false
    local good, err = pcall(trace_request, os.clock() - started, reply, ...)
    if not good then UI.trace("TRACE error: " .. tostring(err)) end
    return table.unpack(reply, 1, reply.n)
end

env.JKStats = { party = 0, income = 0, spent = 0, Tagih = 0, Repair = 0, Calon = 0, since = os.clock() }
local stats = env.JKStats
UI.state.stats = stats

return { invoke = invoke, stats = stats }

end
mods["icons"] = function()
return {
        ["Tagih"] = "16,75,16,25,18,13,23,9,29,8,69,8,76,12,80,19,80,80,79,84,76,85,64,79,48,88,32,79,19,85,16,83,16,75|44,44,32,44|56,28,32,28",
        ["Repair"] = "15,64,37,48,40,22,47,13,54,10,72,10,59,29,65,36,69,36,86,24,84,46,80,52,74,56,48,59,31,82,25,86,17,85,11,79,10,71,15,64",
        ["Calon"] = "12,82,15,72,25,59,40,54,56,56|72,62,72,86|84,74,60,74|60,26,58,33,54,39,48,42,40,42,34,39,30,33,28,26,30,19,34,13,40,10,48,10,54,13,58,19,60,26",
        ["Maling"] = "17,17,30,11,48,8,66,11,81,19,78,33,84,52,82,64,75,74,61,81,48,88,25,77,16,68,12,55,18,34,15,21,17,17|51,30,55,37,64,41,58,49,59,58,57,60,48,56,42,59,37,59,38,49,32,41,41,37,47,28,51,30",
        ["Sampah kamar"] = "75,65,78,24,18,24,23,82,30,87,45,88,70,86,74,80,75,65|64,24,84,24|64,24,58,10,48,8,38,10,32,24|64,24,32,24|12,24,32,24|38,44,38,68|58,44,58,68",
        ["Sampah halaman"] = "31,63,28,47,35,36,42,31,67,23,80,12,84,44,77,64,72,69,58,75,49,76,40,73|12,84,15,76,20,69,28,64,53,55,68,40",
        ["Paket"] = "48,88,25,80,13,72,12,28|48,88,71,80,83,72,84,28|48,88,48,45|33,39,13,28,13,23,22,19,48,8,74,19,84,26,74,33,49,44,33,39|24,48,32,52|68,16,28,36",
        ["Tur tamu"] = "74,82,72,74,67,67,60,62,48,60,36,62,29,67,24,74,22,82|61,37,60,42,55,48,45,50,37,44,35,34,41,26,51,24,59,30,61,37|22,34,20,24,24,18,30,14,38,15|74,34,76,24,72,18,66,14,58,15|88,72,83,59,72,52|8,72,13,59,24,52",
        ["Nimbrung"] = "88,52,82,69,74,78,63,83,43,84,30,81,20,86,13,86,12,83,15,71,8,54,9,36,18,20,33,11,57,10,74,16,85,30,88,52|35,58,61,58|35,38,49,38",
        ["Pesta"] = "17,57,28,33,35,28,42,32,62,52,68,62,59,70,23,86,14,88,9,85,8,80,17,57|26,42,54,70|18,62,34,78|64,32,76,20|86,24,89,24|87,24,89,24|82,53,85,53|83,53,85,53|71,9,74,9|72,9,74,9|43,13,46,13|44,13,46,13|57,8,57,17,52,24|88,39,79,39,72,44",
        ["Beranda"] = "12,48,13,73,18,83,31,86,74,85,80,82,83,73,83,35,57,14,46,10,39,14,16,32,13,37,12,48",
        ["Kerjaan"] = "8,34,8,68,12,80,24,84,60,84,78,83,85,78,88,68,88,34|34,26,36,14,48,12,60,14,62,26|16,26,80,26,87,31,85,43,75,50,24,50,15,47,9,40,9,31,16,26|40,50,41,59,48,62,55,59,56,50",
        ["Upgrade"] = "72,46,58,30,48,22,38,30,24,46|72,74,58,58,48,50,38,58,24,74",
        ["Kondisi"] = "16,39,33,40,38,37,40,19,36,13,19,12,14,15,12,33,16,39|60,39,77,40,82,37,84,19,80,13,63,12,58,15,56,33,60,39|16,83,33,84,38,81,40,63,36,57,19,56,14,59,12,77,16,83|60,83,77,84,82,81,84,63,80,57,63,56,58,59,56,77,60,83",
        ["Log"] = "32,28,64,28|32,44,48,44|52,86,52,71,56,64,63,60,78,60|80,53,79,22,77,15,73,11,66,9,48,8,30,9,23,11,17,19,16,35,16,73,22,84,34,88,53,87,78,62,80,53",
        ["Setelan"] = "16,42,11,33,16,25,28,23,37,18,43,9,52,8,61,18,68,23,78,23,82,26,85,33,80,43,80,52,84,60,85,64,80,72,68,73,60,78,54,87,44,88,36,78,28,73,18,73,15,70,11,63,16,52,16,42|62,48,57,59,51,62,40,59,34,48,40,37,51,34,61,42,62,48",
        ["Lantai"] = "35,13,14,23,12,27,14,31,47,46,68,38,83,30,84,26,82,23,51,8,35,13|83,44,84,48,80,52,48,66,16,52,12,48,13,44|82,65,84,69,80,75,48,88,16,75,12,69,14,65",
        ["Taman"] = "31,63,28,47,35,36,42,31,67,23,80,12,84,44,77,64,72,69,58,75,49,76,40,73|12,84,15,76,20,69,28,64,53,55,68,40",
        ["Kamar"] = "72,80,78,78,80,72,80,22,76,17,72,16|16,27,17,80,23,83,53,88,58,85,60,81,60,25,59,12,56,9,51,8,20,14,16,19,16,27|45,48,48,48|46,48,48,48",
        ["Barang"] = "48,88,25,80,13,72,12,28|48,88,71,80,83,72,84,28|48,88,48,45|33,39,13,28,13,23,22,19,48,8,74,19,84,26,74,33,49,44,33,39|24,48,32,52|68,16,28,36",
        ["Fasilitas"] = "64,40,79,45,83,49,84,88|32,36,44,36|32,52,44,52|48,88,48,70,40,68,29,70,28,88|8,88,88,88|12,88,12,18,14,10,20,8,56,18,63,22,64,88",
        ["Staf"] = "74,82,72,74,67,67,60,62,48,60,36,62,29,67,24,74,22,82|61,37,60,42,55,48,45,50,37,44,35,34,41,26,51,24,59,30,61,37|22,34,20,24,24,18,30,14,38,15|74,34,76,24,72,18,66,14,58,15|88,72,83,59,72,52|8,72,13,59,24,52",
        ["Lahan baru"] = "10,48,11,24,18,14,31,10,65,10,78,14,84,20,86,54,85,72,78,82,65,86,31,86,20,84,14,78,11,69,10,48|48,32,48,64|64,48,32,48",
        ["naik"] = "72,60,58,44,48,36,38,44,24,60",
        ["turun"] = "72,36,58,52,48,60,38,52,24,36",
        ["i_auto"] = "76,51,69,59,46,73,34,78,28,77,23,73,20,65,21,28,24,22,28,19,39,20,72,39,76,45,76,51",
        ["i_up"] = "72,60,58,44,48,36,38,44,24,60",
        ["i_turbo"] = "21,45,49,9,52,8,55,10,56,42,59,44,73,44,76,49,47,87,44,88,41,85,40,54,37,52,23,52,20,49,21,45",
        ["i_afk"] = "48,32,48,48,56,56|88,48,84,65,73,79,57,87,39,87,23,79,12,65,8,48,12,31,23,17,39,9,57,9,73,17,84,31,88,48",
        ["i_stop"] = "38,61,55,62,60,59,62,41,58,35,41,34,36,37,34,55,38,61|88,48,84,65,73,79,57,87,39,87,23,79,12,65,8,48,12,31,23,17,39,9,57,9,73,17,84,31,88,48",
        ["i_job"] = "8,34,8,68,12,80,24,84,60,84,78,83,85,78,88,68,88,34|34,26,36,14,48,12,60,14,62,26|16,26,80,26,87,31,85,43,75,50,24,50,15,47,9,40,9,31,16,26|40,50,41,59,48,62,55,59,56,50",
        ["i_chat"] = "88,52,82,69,74,78,63,83,43,84,30,81,20,86,13,86,12,83,15,71,8,54,9,36,18,20,33,11,57,10,74,16,85,30,88,52|35,58,61,58|35,38,49,38",
        ["i_hold"] = "15,64,37,48,40,22,47,13,54,10,72,10,59,29,65,36,69,36,86,24,84,46,80,52,74,56,48,59,31,82,25,86,17,85,11,79,10,71,15,64",
        ["i_bell"] = "62,72,58,82,48,86,38,82,34,72|77,72,19,72,13,68,13,62,19,53,21,32,25,22,37,12,48,10,64,15,74,27,77,53,84,64,82,70,77,72",
        ["i_log"] = "32,28,64,28|32,44,48,44|52,86,52,71,56,64,63,60,78,60|80,53,79,22,77,15,73,11,66,9,48,8,30,9,23,11,17,19,16,35,16,73,22,84,34,88,53,87,78,62,80,53",
        ["i_view"] = "86,44,87,50,72,67,61,73,48,76,29,70,9,51,9,45,24,29,35,23,48,20,67,26,86,44|60,48,55,38,46,36,38,41,36,50,41,58,50,60,58,55,60,48",
        ["i_lock"] = "88,48,85,64,81,70,70,81,56,87,40,87,26,81,15,70,9,56,9,40,15,26,26,15,40,9,56,9,70,15,81,26,87,40,88,48|48,52,55,48,56,42,52,37,46,36,41,40,40,46,44,51,48,52|48,52,48,64",
        ["antre"] = "12,56,13,64,16,68,20,71,28,72,68,72,76,71,80,68,83,64,84,56|24,56,72,56|24,40,72,40|24,24,72,24",
        ["jam"] = "16,12,80,12|16,84,80,84|24,12,24,20,25,24,27,29,31,34,38,40,48,48,58,40,65,34,69,29,71,24,72,20,72,12|24,84,24,76,25,72,27,67,31,62,38,56,48,48,58,56,65,62,69,67,71,72,72,76,72,84",
        ["wifi"] = "32,58,38,54,44,52,52,52,58,54,64,58|22,46,29,42,37,39,44,37,52,37,59,39,67,42,74,46|8,34,19,27,30,22,42,19,54,19,66,22,77,27,88,34|42,72,45,77,51,77,54,72,51,67,45,67,42,72",
        ["cek"] = "8,48,12,65,23,79,39,87,57,87,73,79,84,65,88,48,84,31,73,17,57,9,39,9,23,17,12,31,8,48|32,50,42,60,64,36",
        ["beres"] = "36,12,60,12,60,24,36,24,36,12|64,16,76,16,76,52|32,16,20,16,20,84,48,84|32,44,64,44|32,60,44,60|56,76,64,84,84,64",
        ["lolos"] = "24,28,26,35,30,41,36,44,44,44,50,41,54,35,56,28,54,21,50,15,44,12,36,12,30,15,26,21,24,28|12,84,16,71,23,61,31,56,41,53,49,53,56,56,60,60|56,76,64,84,84,64",
        ["tolak"] = "24,28,26,35,30,41,36,44,44,44,50,41,54,35,56,28,54,21,50,15,44,12,36,12,30,15,26,21,24,28|12,84,16,71,23,61,31,56,41,53,49,53,56,56,60,60|64,64,84,84|84,64,64,84",
        ["riwayat"] = "40,28,42,35,46,41,52,44,60,44,66,41,70,35,72,28,70,21,66,15,60,12,52,12,46,15,42,21,40,28|28,76,31,66,40,59,52,55,64,55,76,59,85,66,88,76,86,83,80,84,36,84,30,83,28,76|32,44,24,42,20,36,20,28,24,22,32,20|20,56,12,62,8,68,8,74,10,78,16,80",
        ["aturan"] = "12,20,40,20|40,12,40,28|56,20,84,20|12,48,44,48|60,40,60,56|60,48,84,48|12,76,32,76|32,68,32,84|48,76,84,76",
        ["geser"] = "16,28,56,28|72,28,80,28|64,16,64,40|16,68,24,68|40,68,80,68|32,56,32,80",
        ["orang"] = "32,28,34,35,38,41,44,44,52,44,58,41,62,35,64,28,62,21,58,15,52,12,44,12,38,15,34,21,32,28|16,84,19,70,28,59,41,53,55,53,68,59,77,70,80,84",
        ["ekspor"] = "48,60,48,12|28,32,48,12,68,32|16,56,16,76,18,82,24,84,72,84,78,82,80,76,80,56",
        ["impor"] = "48,12,48,60|28,40,48,60,68,40|16,56,16,76,18,82,24,84,72,84,78,82,80,76,80,56",
        ["reset"] = "12,48,22,73,47,84,73,74,84,49,74,24,50,12,24,21,12,32|12,12,12,32,32,32",
        ["mati"] = "48,12,48,48|25,25,16,44,21,65,37,78,59,78,75,65,80,44,71,25",
        ["tutup"] = "24,24,72,72|72,24,24,72",
        ["pilih"] = "20,48,40,68,76,28",
        ["p_Normal"] = "12,48,16,64,26,76,40,83,56,83,70,76,80,64,84,48,80,32,70,20,56,13,40,13,26,20,16,32,12,48|32,48,64,48",
        ["p_Hemat"] = "20,76,21,62,25,49,31,39,40,31,51,25,64,21,80,20,79,36,75,49,70,59,63,67,54,72,43,75,32,76|20,80,52,48",
        ["p_Gaspol"] = "52,8,16,56,44,56,40,88,80,36,52,36,52,8",
        ["p_Ditinggal AFK"] = "80,60,69,64,57,64,45,59,37,51,32,39,32,27,36,16,25,28,21,44,25,59,37,71,52,75,68,71,80,60,80,60",
        ["p_Semua"] = "16,16,40,16,40,40,16,40,16,16|56,16,80,16,80,40,56,40,56,16|16,56,40,56,40,80,16,80,16,56|56,56,80,56,80,80,56,80,56,56",
        ["p_Kamar saja"] = "12,76,12,24|12,60,84,60,84,76|84,60,84,52,82,46,78,42,72,40,44,40,44,60",
        ["p_Fasilitas saja"] = "32,12,64,12,76,44,20,44,32,12|48,44,48,84|32,84,64,84",
        ["p_Jangan disentuh"] = "12,48,16,64,26,76,40,83,56,83,70,76,80,64,84,48,80,32,70,20,56,13,40,13,26,20,16,32,12,48|24,24,72,72",
        ["Kasur"] = "12,76,12,24|12,60,84,60,84,76|84,60,84,52,82,46,78,42,72,40,44,40,44,60|28,40,30,40",
        ["Lemari"] = "20,12,76,12,76,80,20,80,20,12|48,12,48,80|36,44,36,52|60,44,60,52|28,80,28,88|68,80,68,88",
        ["Meja"] = "12,32,84,32|20,32,20,80|76,32,76,80|20,52,76,52",
        ["Pendingin"] = "48,8,48,88|16,28,80,68|80,28,16,68|36,16,48,24,60,16|36,80,48,72,60,80",
        ["Mandi"] = "16,48,80,48,80,60,78,68,74,74,68,78,60,80,36,80,28,78,22,74,18,68,16,60,16,48|24,48,24,20,26,14,32,12,38,14,40,20|28,80,24,88|68,80,72,88",
        ["Interior"] = "32,12,64,12,76,44,20,44,32,12|48,44,48,84|32,84,64,84",
        ["Eksterior"] = "12,44,48,12,84,44|20,40,20,84,76,84,76,40|40,84,40,60,56,60,56,84",
}

end
mods["main"] = function()
-- Juragan Kost: spy + auto sambut + auto upgrade, UI sendiri
local env = getgenv()
if env.SpyUnload then pcall(env.SpyUnload) end
if env.AutoUpgradeUnload then pcall(env.AutoUpgradeUnload) end

local UI = import("ui")

if env.JuraganUIDestroy then pcall(env.JuraganUIDestroy) end
if shared.__HyclonUI then pcall(shared.__HyclonUI) end
env.JuraganUIDestroy = UI.Destroy
UI.createWindow(function()
    if env.HyclonPerfUnload then pcall(env.HyclonPerfUnload) end
    if env.SpyUnload then pcall(env.SpyUnload) end
    if env.AutoUpgradeUnload then pcall(env.AutoUpgradeUnload) end
    UI.Destroy()
end)
import("core")

task.spawn(import("spy"))
task.spawn(import("upgrade"))
import("town")
import("kawasan")
import("autostop")
import("performa")

end
mods["performa"] = function()
local env = getgenv()
local UI = import("ui")
local core = import("core")
local invoke, stats = core.invoke, core.stats

-- performance mode: client-side only, every changed property is restored on switch off or unload
do
    if env.HyclonPerfUnload then pcall(env.HyclonPerfUnload) end
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local Lighting = game:GetService("Lighting")
    local saved, generation, shadows = {}, 0, nil

    local function hide(obj, property, hidden)
        local old = obj[property]
        -- already hidden values are not recorded, so a second pass cannot overwrite the original
        if old ~= hidden then
            obj[property] = hidden
            table.insert(saved, { obj, property, old })
        end
    end

    local function hide_npc(model)
        for _, d in ipairs(model:GetDescendants()) do
            pcall(function()
                if d:IsA("BasePart") then hide(d, "LocalTransparencyModifier", 1)
                elseif d:IsA("Decal") then hide(d, "Transparency", 1)
                elseif d:IsA("BillboardGui") or d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam") then
                    hide(d, "Enabled", false)
                elseif d:IsA("Humanoid") then hide(d, "DisplayDistanceType", Enum.HumanoidDisplayDistanceType.None)
                end
            end)
        end
    end

    local function sweep(id)
        local stack, visited = { workspace }, 0
        while id == generation and #stack > 0 do
            for _, obj in ipairs(table.remove(stack):GetChildren()) do
                if id ~= generation then return end
                if obj:IsA("Model") and (obj:FindFirstChildOfClass("Humanoid") or obj:FindFirstChildOfClass("AnimationController")) then
                    if not Players:GetPlayerFromCharacter(obj) then hide_npc(obj) end
                elseif obj:IsA("Model") or obj:IsA("Folder") then
                    table.insert(stack, obj)
                end
                visited += 1
                if visited % 30 == 0 then task.wait() end
            end
        end
    end

    local function restore()
        generation += 1
        for i = #saved, 1, -1 do
            local entry = saved[i]
            pcall(function() entry[1][entry[2]] = entry[3] end)
        end
        table.clear(saved)
        if shadows ~= nil then Lighting.GlobalShadows = shadows shadows = nil end
    end

    local function set_performance(on)
        restore()
        if not on then return end
        local id = generation
        shadows = Lighting.GlobalShadows
        Lighting.GlobalShadows = false
        while id == generation do
            local ok, err = pcall(sweep, id)
            if not ok then warn("[hub] mode performa: " .. tostring(err)) end
            task.wait(5) -- new NPCs appear over time
            for i = #saved, 1, -1 do
                if not saved[i][1].Parent then table.remove(saved, i) end
            end
        end
    end

    local function set_rendering_off(off)
        local ok, err = pcall(function() RunService:Set3dRenderingEnabled(not off) end)
        if not ok then warn("[hub] matikan render 3D gagal: " .. tostring(err)) end
    end

    env.HyclonPerfUnload = function()
        restore()
        set_rendering_off(false)
        env.HyclonPerfUnload = nil
    end

    UI.on("Mode performa", set_performance)
    UI.on("Matikan render 3D", set_rendering_off)
end

end
mods["spy"] = function()
local env = getgenv()
local UI = import("ui")
local core = import("core")
local invoke, stats = core.invoke, core.stats

local function start_spy()
    -- Luau | Roblox executor (mobile) | remote spy, log shown in UI only
    local CFG = { max_depth = 5, max_keys = 60, max_log = 300, max_rows = 80, keywords = { "ktp", "uv", "asli", "palsu" } }
    local GUI_NAME = "KtpSpyGui"

    local env = getgenv()
    if env.RemoteSpyUnload then pcall(env.RemoteSpyUnload) end
    if env.SpyUnload then pcall(env.SpyUnload) end

    local player = game:GetService("Players").LocalPlayer
    local gui_root = gethui and gethui() or player:WaitForChild("PlayerGui")

    -- leftovers from earlier versions of this spy only
    for _, child in ipairs(gui_root:GetChildren()) do
        if child:IsA("ScreenGui") and (child.Name == GUI_NAME or child.Name == "RemoteSpyGui"
            or (child.Name == "ScreenGui" and child.DisplayOrder == 999999)) then
            child:Destroy()
        end
    end

    local active, paused = true, false
    local logs, rows, connections = {}, {}, {}
    local seen_text, seen_at = nil, 0
    local count = 0
    local status, toggle_auto
    local auto, log_paused = false, false
    local S = UI.state
    local job_on = S.job_on -- per-job switches of AUTO
    local turbo, paying = false, false
    local wrap = newcclosure or function(f) return f end

    local function ser(v, depth)
        local t = typeof(v)
        if t == "string" then return string.format("%q", v) end
        if t == "Instance" then return "<" .. v:GetFullName() .. ">" end
        if t ~= "table" then return tostring(v) end
        if depth >= CFG.max_depth then return "{...}" end
        if rawget(v, "Cash") and rawget(v, "Version") then
            return "<state v" .. tostring(v.Version) .. " waiting=" .. tostring(v.Waiting) .. ">"
        end
        local parts = {}
        for k, val in pairs(v) do
            if #parts >= CFG.max_keys then table.insert(parts, "...") break end
            table.insert(parts, "[" .. ser(k, depth + 1) .. "]=" .. ser(val, depth + 1))
        end
        return "{" .. table.concat(parts, ", ") .. "}"
    end

    -- hooks run on game threads that cannot touch the UI: they only queue
    local queue = {}
    local function add(tag, remote, packed)
        if not active or paused or #queue >= CFG.max_log then return end
        table.insert(queue, { tag, remote, packed })
    end

    local verdict
    local MONTHS = { Januari = 1, Februari = 2, Maret = 3, April = 4, Mei = 5, Juni = 6,
        Juli = 7, Agustus = 8, September = 9, Oktober = 10, November = 11, Desember = 12 }

    local function date_key(text)
        local d, m, y = tostring(text):match("^(%d+) (%a+) (%d+)$")
        if not d or not MONTHS[m] then return nil end
        return tonumber(y) * 10000 + MONTHS[m] * 100 + tonumber(d)
    end

    -- city codes and the lying answers, straight from the game's config
    local cities, lies = {}, {}
    local ok_people, people = pcall(function()
        return require(game:GetService("ReplicatedStorage").Shared.Config.Applicants)
    end)
    if ok_people then
        for _, city in ipairs(people.Cities) do cities[city[1]] = city[2] end
        for _, job in ipairs(people.Jobs) do
            lies[job.Work[2]], lies[job.Hours[2]] = true, true
        end
        for _, text in ipairs(people.Move.Odd) do lies[text] = true end
    end

    local function has_lie(value)
        if type(value) == "string" then return lies[value] == true end
        if type(value) == "table" then
            for _, inner in pairs(value) do
                if has_lie(inner) then return true end
            end
        end
        return false
    end

    local ask_action, lie_found = "Ask", false -- Ask {Key} -> {Answer, QuestionsLeft}
    local QUESTIONS = { "Work", "Hours", "Move" }

    local function judge(applicant)
        local card, look = applicant.Card, applicant.Look
        if type(card) ~= "table" or type(look) ~= "table" then return end
        local flags = {}
        if card.Photo and card.Photo.User ~= look.User then table.insert(flags, "FOTO") end
        local expiry, today = date_key(card.Expiry), date_key(applicant.Today)
        if expiry and today and expiry < today then table.insert(flags, "MASA BERLAKU") end
        if card.Emblem ~= "lambang_asli" then table.insert(flags, "LAMBANG") end
        if card.Title ~= "ktp_dasar" then table.insert(flags, "JUDUL") end
        if card.UV ~= "ktp_uv_asli" then table.insert(flags, "UV") end
        local code = cities[card.City]
        if code and tostring(card.Number):sub(1, 3) ~= code then table.insert(flags, "KODE") end
        if #flags > 0 then
            verdict.Text = "JAHAT -> TOLAK: " .. table.concat(flags, ", ")
            verdict.BackgroundColor3 = Color3.fromRGB(150, 40, 40)
        else
            verdict.Text = "BAIK -> TERIMA"
            verdict.BackgroundColor3 = Color3.fromRGB(40, 110, 60)
        end
        return flags
    end

    local function judge_payment(payment)
        if type(payment.Notes) ~= "table" then return end
        local fakes, total = {}, 0
        for index, note in ipairs(payment.Notes) do
            total += note.Value
            if note.Fake then table.insert(fakes, "#" .. index .. " (" .. note.Value .. ")") end
        end
        local short = total < payment.Amount
        verdict.Text = "PALSU: " .. (#fakes > 0 and table.concat(fakes, " ") or "tidak ada")
            .. " | " .. (short and "KURANG " .. (payment.Amount - total) or "PAS/CUKUP")
        verdict.BackgroundColor3 = (#fakes > 0 or short) and Color3.fromRGB(150, 40, 40)
            or Color3.fromRGB(40, 110, 60)
    end

    local function render(tag, remote, packed)
        local data = packed[1]
        if tag == "RETURN" and remote.Name == "KostRequest" and type(data) == "table"
            and type(data.Applicant) == "table" then
            judge(data.Applicant)
        end
        if tag == "RETURN" and remote.Name == "KostRequest" and type(data) == "table"
            and type(data.Payment) == "table" then
            judge_payment(data.Payment)
        end
    end

    local auto_switch = { set = function(v, silent) UI.set("AUTO", v, silent) end }
    local auto_button = UI.autoLabel
    verdict = UI.verdict
    status = Instance.new("TextLabel") -- internal errors only, not shown
    UI.on("AUTO", function(v) if toggle_auto then toggle_auto(v) end end)
    UI.on("Turbo", function(v) turbo = v end)
    local function clear_queue() S.applicant, S.decision = nil, nil end
    local function queue_card(name) S.applicant = name end
    local function add_card(accept, name, detail)
        local list = accept and S.passed or S.refused
        table.insert(list, 1, { name, detail, os.date("%H:%M") })
        list[31] = nil
        clear_queue()
        if not accept and UI.get("Notif kalau ditolak") then
            pcall(function()
                game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Calon ditolak", Text = name .. ": " .. detail })
            end)
        end
    end

    local function set_line(name, message)
        local entry = os.date("%H:%M:%S ") .. name .. " " .. message
        UI.log.log(entry)
    end

    local function unload()
        active = false
        for _, c in ipairs(connections) do c:Disconnect() end
        auto = false
        env.SpyUnload = nil
    end
    env.SpyUnload = unload

    -- incoming
    local function watch(obj)
        if obj:IsA("RemoteEvent") or obj:IsA("UnreliableRemoteEvent") then
            table.insert(connections, obj.OnClientEvent:Connect(function(...)
                add("IN", obj, table.pack(...))
            end))
        end
    end
    -- Xeno wraps every returned Instance, so one big GetDescendants call times out: walk in slices
    local remote_root = game:GetService("ReplicatedStorage")
    table.insert(connections, remote_root.DescendantAdded:Connect(function(obj) pcall(watch, obj) end))
    task.spawn(function()
        local stack, visited = { remote_root }, 0
        while active and #stack > 0 do
            for _, obj in ipairs(table.remove(stack):GetChildren()) do
                pcall(watch, obj)
                table.insert(stack, obj)
            end
            visited += 1
            if visited % 20 == 0 then task.wait() end
        end
    end)

    -- outgoing: no method calls before the original runs
    local manual_at = 0 -- last KostRequest sent by the game itself (your taps)
    local methods = { RemoteEvent = "FireServer", UnreliableRemoteEvent = "FireServer", RemoteFunction = "InvokeServer" }

    local function outgoing(original, method, self, ...)
        if not active or typeof(self) ~= "Instance" or methods[self.ClassName] ~= method then
            return original(self, ...)
        end
        local action = ...
        local flow = { Next = true, Decide = true, Collect = true, Pay = true, MoveIn = true }
        if checkcaller and self.Name == "KostRequest" and flow[action] and not checkcaller() then manual_at = os.clock() end
        add("OUT", self, table.pack(...))
        if method ~= "InvokeServer" then
            return original(self, ...)
        end
        local result = table.pack(original(self, ...))
        if action == ask_action and has_lie(result[1]) then lie_found = true end
        local shown = table.pack(table.unpack(result, 1, result.n))
        shown.n += 1
        shown[shown.n] = "<- " .. tostring(action) -- so replies can be matched to calls
        add("RETURN", self, shown)
        return table.unpack(result, 1, result.n)
    end

    if hookmetamethod and getnamecallmethod then
        local old
        old = hookmetamethod(game, "__namecall", wrap(function(self, ...)
            return outgoing(old, getnamecallmethod(), self, ...)
        end))
    end
    if hookfunction and hookmetamethod then
        for class, method in pairs(methods) do
            pcall(function()
                local old
                old = hookfunction(Instance.new(class)[method], wrap(function(self, ...)
                    return outgoing(old, method, self, ...)
                end))
            end)
        end
    end

    -- spawned from the executor thread, so it keeps UI access
    task.spawn(function()
        while active do
            while active and #queue > 0 do
                local item = table.remove(queue, 1)
                local ok, err = pcall(render, item[1], item[2], item[3])
                if not ok and active then status.Text = "error: " .. tostring(err) end
            end
            task.wait(0.1)
        end
    end)

    -- recorder: taps and drags, with the game UI elements under the finger
    local input_service = game:GetService("UserInputService")
    local player_gui = player:WaitForChild("PlayerGui")
    local starts = {}

    local function is_pointer(input)
        return input.UserInputType == Enum.UserInputType.Touch
            or input.UserInputType == Enum.UserInputType.MouseButton1
    end

    table.insert(connections, input_service.InputBegan:Connect(function(input)
        if not is_pointer(input) then return end
        local x, y = input.Position.X, input.Position.Y
        local names = {}
        local hits = player_gui:GetGuiObjectsAtPosition(x, y)
        for i = 1, math.min(#hits, 4) do
            local text = (hits[i]:IsA("TextButton") or hits[i]:IsA("TextLabel")) and hits[i].Text or ""
            table.insert(names, hits[i]:GetFullName() .. " " .. text)
        end
        starts[input] = { x = x, y = y, at = os.clock(), target = hits[1], names = table.concat(names, " ; ") }
    end))

    table.insert(connections, input_service.InputEnded:Connect(function(input)
        local start = starts[input]
        if not start then return end
        starts[input] = nil
        local x, y = input.Position.X, input.Position.Y
        local moved = math.abs(x - start.x) + math.abs(y - start.y)
        add(moved > 15 and "DRAG" or "TAP", start.target or workspace, table.pack(string.format(
            "(%d,%d)->(%d,%d) %.2fs %s", start.x, start.y, x, y, os.clock() - start.at, start.names)))
    end))

    table.insert(connections, game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt)
        add("PROMPT", prompt, table.pack(prompt.ActionText, prompt.ObjectText))
    end))

    -- auto sambut: Next -> Decide -> Collect -> Pay -> MoveIn, as captured from this game
    local run_id, started_at = 0, 0
    local waiting = true
    local rooms, skipped = {}, {}
    S.rooms = rooms

    -- KostChanged and replies carry only some rooms at times, so merge them
    local errand = { at = -999, wait = {}, lots = {} } -- data paket & sampah dari server
    local function remember(state)
        if type(state) ~= "table" then return end
        if type(state.Errands) == "table" then errand.data = state.Errands end
        if type(state.Trash) == "table" then errand.trash = state.Trash end
        if type(state.Facilities) == "table" then errand.facilities = state.Facilities end
        for _, lot in pairs(type(state.Lots) == "table" and state.Lots or {}) do
            if type(lot) == "table" and lot.Id then errand.lots[lot.Id] = lot end
        end
        if type(state.Rooms) ~= "table" then return end
        for _, data in pairs(state.Rooms) do
            if type(data) == "table" and data.Id then
                rooms[data.Id] = data
            end
        end
    end
    local storage = game:GetService("ReplicatedStorage")
    local remote = storage:WaitForChild("KostRequest", 10)
    local changed = storage:WaitForChild("KostChanged", 10)

    if changed then
        table.insert(connections, changed.OnClientEvent:Connect(function(state)
            if type(state) == "table" then
                waiting = state.Waiting == true
                remember(state)
            end
        end))
    end

    -- rooms on other lots are not always pushed: fill the missing ones from the client's memory
    local from_memory = {}
    local function scan_rooms()
        local function levels(room)
            local sum = 0
            for _, level in pairs(room.Items) do sum += tonumber(level) or 0 end
            return sum
        end
        for _, t in ipairs(getgc(true)) do
            if type(t) == "table" then
                local id, items = rawget(t, "Id"), rawget(t, "Items")
                if type(id) == "number" and type(items) == "table" and type(rawget(items, "Kasur")) == "number"
                    and type(rawget(t, "Rent")) == "number" then
                    local known = rooms[id]
                    if not known or (from_memory[id] == known and levels(t) > levels(known)) then
                        rooms[id], from_memory[id] = t, t
                    end
                end
            end
        end
    end
    local is_xeno = identifyexecutor ~= nil and identifyexecutor() == "Xeno"
    if getgc and not is_xeno then
        task.spawn(function()
            while active do
                pcall(scan_rooms)
                task.wait(next(rooms) and 60 or 3)
            end
        end)
    end

    local function stop(reason)
        if reason and auto then set_line("AUTO", "MATI: " .. tostring(reason)) end
        auto = false
        auto_switch.set(false, true)
        run_id += 1
        auto_button.Text = "AUTO: OFF" .. (reason and (" - " .. reason) or "")
    end

    local function running(id)
        return auto and active and id == run_id
    end

    local warned_redraw = false
    local in_flight = false
    -- a call sent while another is unanswered comes back as a bare nil with no state, so send one at a time
    local function send(id, action, args)
        local ok, result, state
        for _ = 1, 3 do
            while in_flight and running(id) do task.wait(0.05) end
            if not running(id) then return true end
            in_flight = true
            add("AUTO", remote, table.pack(action, args))
            ok, result, state = invoke(remote, action, args)
            task.wait(0.03)
            in_flight = false
            if not ok or result ~= nil or state ~= nil then break end
            task.wait(0.3) -- dropped (your own taps can collide too): try again
        end
        return ok, result, state
    end

    -- the State reply lists every room, empty ones included
    if remote then
        task.spawn(function()
            while active do
                if not in_flight then
                    in_flight = true
                    local ok, _, state = invoke(remote, "State")
                    in_flight = false
                    if ok and type(state) == "table" then remember(state) end
                end
                task.wait(10)
            end
        end)
    end

    local function request(id, action, args)
        task.wait(0.03)
        if not running(id) then return nil end
        while running(id) and manual_at > 0 and os.clock() - manual_at < 8 do task.wait(0.5) end
        if not running(id) then return nil end
        local ok, result, state = send(id, action, args)
        if not ok then set_line("AUTO", "error " .. action .. ", lanjut") task.wait(3) return nil end
        remember(state)
        -- our call swallows the reply state, so hand it to the game's KostChanged listeners to redraw
        if type(state) == "table" then
            if firesignal and changed then
                pcall(firesignal, changed.OnClientEvent, state)
            elseif not warned_redraw then
                warned_redraw = true
                status.Text = "no firesignal: game visuals stay stale"
            end
        end
        return result
    end

    local EVICT_STRIKES = 3 -- only value seen in the logs

    -- the game's own minimum times (what Deadzone Hub waits); two refusals and we go back to the old waits
    local strikes_by_kind = {}
    local function min_time(kind, margin, old)
        local ok, value = pcall(function()
            return require(game:GetService("ReplicatedStorage").Shared.Config.Balance).MinTime[kind]
        end)
        if ok and type(value) == "number" and (strikes_by_kind[kind] or 0) < 2 then
            return math.min(value + margin, old)
        end
        return old
    end

    local function collect(id, room)
        local bill = request(id, "Collect", { Room = room })
        if not running(id) then return end
        local payment = type(bill) == "table" and bill.Payment
        -- evicting cannot be undone, so only tenants the server has marked with enough strikes
        local strikes = type(bill) == "table" and tonumber(bill.Strikes)
        if not payment and strikes and strikes >= EVICT_STRIKES then
            auto_button.Text = "AUTO: ON - usir " .. tostring(bill.Name) .. ", kamar " .. tostring(room)
            local out = request(id, "Evict", { Room = room })
            if type(out) == "table" then
                if rooms[room] then rooms[room].Tenant = nil end
                return
            end
        end
        if not payment then
            skipped[room] = os.clock()
            if rooms[room] and rooms[room].Tenant then rooms[room].Tenant.Due = false end
            return
        end

        local args
        if payment.Method == "QR" or payment.Method == "Kartu" then
            args = { Neat = true }
        elseif payment.Method == "Tunai" and type(payment.Notes) == "table" then
            judge_payment(payment)
            local rejected, total = {}, 0
            for index, note in ipairs(payment.Notes) do
                rejected[index] = note.Fake == true
                total += note.Value
            end
            args = { Short = total < payment.Amount, Rejected = rejected }
        else
            stop("new payment: " .. tostring(payment.Method))
            return
        end
        -- a card Pay sent 1.5 s after Collect returned nil; manual swipes take longer (suspected cause)
        local old = payment.Method == "Tunai" and 1.5 or 4
        local used = payment.Sleeps and 8 or min_time(payment.Method, 0.3, old) -- Sleeps: a guess
        task.wait(used)
        local paid = request(id, "Pay", args)
        if running(id) and type(paid) ~= "table" and used < old then
            strikes_by_kind[payment.Method] = (strikes_by_kind[payment.Method] or 0) + 1
            set_line("Tagih", string.format("ditolak di %.2f dtk, ulang pakai %.1f", used, old))
            task.wait(old - used)
            paid = request(id, "Pay", args)
        end
        for _ = 1, 2 do
            if not running(id) or type(paid) == "table" then break end
            task.wait(3)
            paid = request(id, "Pay", args)
        end
        if not running(id) then return end
        if type(paid) ~= "table" then
            skipped[room] = os.clock()
            auto_button.Text = "AUTO: ON - Pay gagal, kamar " .. tostring(room)
            task.wait(3)
            return
        end
        set_line("Tagih", "SUKSES kamar " .. tostring(room))
        stats.Tagih += 1
        stats.income += tonumber(paid.Received) or 0
        if rooms[room] and rooms[room].Tenant then rooms[room].Tenant.Due = false end
        request(id, "MoveIn", { Room = room })
    end

    local function free(room)
        return os.clock() - (skipped[room] or -999) > 20
    end

    local function due_room()
        for number in pairs(S.bills) do
            if free(number) then S.bills[number] = nil return number end
        end
        for number, data in pairs(rooms) do
            if data ~= from_memory[number] and data.Tenant and data.Tenant.Due and free(number) then return number end
        end
        return nil
    end

    local TRASH_SLOTS = 72 -- 8 per lot x 9 lots; numbering across lots is a guess
    local cleaned_at = 0

    local function prompts(action)
        local found = {}
        local folder = workspace:FindFirstChild("KostPrompts")
        for _, item in ipairs(folder and folder:GetDescendants() or {}) do
            if item:IsA("ProximityPrompt") and item.Enabled and item.ActionText == action then
                table.insert(found, item.ObjectText)
            end
        end
        return found
    end

    -- loose trash (Clean): "Ambil sampah" prompts that are not tied to a room
    local function trash_visible()
        for _, text in ipairs(prompts("Ambil sampah")) do
            if not text:match("^Kamar %d+") then return true end
        end
        return false
    end

    local binned = {}
    local function room_trash()
        for _, text in ipairs(prompts("Ambil sampah")) do
            local room = tonumber(text:match("^Kamar (%d+)"))
            if room and os.clock() - (binned[room] or -999) > 20 then return room end
        end
        return nil
    end

    local function dump(id)
        binned.dump = os.clock()
        -- Id = 1 is the only bin seen in the logs
        local reply = request(id, "Errand", { Do = "Dump", Id = 1 })
        if running(id) and type(reply) ~= "table" then
            auto_button.Text = "AUTO: ON - buang sampah gagal"
        end
    end

    local function clean(id)
        cleaned_at = os.clock()
        auto_button.Text = "AUTO: ON - ambil sampah"
        for slot = 1, TRASH_SLOTS do
            request(id, "Clean", { Slot = slot })
            if not running(id) or not trash_visible() then return end
        end
    end

    local repaired = {}
    local function broken_room()
        local function ready(room) return os.clock() - (repaired[room] or -999) > 30 end
        for _, number in ipairs(S.pins) do
            local data = rooms[number]
            if data and data.Tenant and data.Tenant.Broken and ready(number) then return number end
        end
        -- server data first: the game's prompt stays up after this script repairs a room
        local worst, mood
        for number, data in pairs(rooms) do
            if data ~= from_memory[number] and data.Tenant and data.Tenant.Broken and ready(number) then
                local happy = tonumber(data.Tenant.Happy) or 100
                if not mood or happy < mood then worst, mood = number, happy end
            end
        end
        if worst then return worst end
        for _, text in ipairs(prompts("Perbaiki")) do
            local room = tonumber(text:match("^Kamar (%d+):"))
            if room and (not rooms[room] or rooms[room] == from_memory[room]) and ready(room) then return room end
        end
        return nil
    end

    local fixing, fails = false, {} -- fails: RepairStart nils in a row per room
    local function urgent() return fixing or (job_on.Repair ~= false and broken_room() ~= nil) end

    -- live repair queue for the Repair tab: pinned rooms first, then unhappiest tenant
    local current_repair
    task.spawn(function()
        while active do
            local list = {}
            for number, data in pairs(rooms) do
                if number ~= current_repair and data ~= from_memory[number] and data.Tenant and data.Tenant.Broken then
                    local pin = table.find(S.pins, number)
                    table.insert(list, { number, pin and pin - 1000 or tonumber(data.Tenant.Happy) or 100 })
                end
            end
            table.sort(list, function(x, y) return x[2] < y[2] end)
            local numbers = {}
            for _, item in ipairs(list) do table.insert(numbers, item[1]) end
            S.queue, S.current = numbers, current_repair
            task.wait(1)
        end
    end)

    local function repair(id, room)
        repaired[room] = os.clock()
        auto_button.Text = "AUTO: ON - perbaiki kamar " .. room
        local start = request(id, "RepairStart", { Room = room })
        if not running(id) then return end
        if type(start) ~= "table" or not start.Key then
            local why = type(start) == "table" and start.Refused or "server balas nil"
            auto_button.Text = "AUTO: ON - RepairStart kamar " .. room .. ": " .. tostring(why)
            -- one nil retries in 6 s; a second one means the room is likely not broken: leave it 2 min
            if type(start) ~= "table" then
                fails[room] = (fails[room] or 0) + 1
                repaired[room] = os.clock() + (fails[room] >= 2 and 90 or -24)
            end
            return
        end
        fails[room] = nil
        local used = min_time("Repair", 0.1, 5)
        task.wait(used)
        local done = request(id, "Repair")
        if running(id) and type(done) ~= "table" and used < 5 then
            strikes_by_kind.Repair = (strikes_by_kind.Repair or 0) + 1
            set_line("Repair", string.format("ditolak di %.2f dtk, ulang pakai 5", used))
            task.wait(5 - used)
            done = request(id, "Repair")
        end
        for _ = 1, 3 do
            if not running(id) or type(done) == "table" then break end
            task.wait(3)
            done = request(id, "Repair")
        end
        if type(done) == "table" then
            stats.Repair += 1
            table.insert(S.done, 1, { room, os.date("%H:%M") })
            S.done[31] = nil
            local pin = table.find(S.pins, room)
            if pin then table.remove(S.pins, pin) end
            set_line("Repair", "SUKSES kamar " .. room .. string.format(" (%.2f dtk)", used))
            if rooms[room] and rooms[room].Tenant then rooms[room].Tenant.Broken = nil end
        end
        if running(id) and type(done) ~= "table" then
            auto_button.Text = "AUTO: ON - Repair gagal, kamar " .. room
            task.wait(3)
        end
    end

    local repair_once = repair
    repair = function(id, room)
        current_repair = room
        local ok, err = pcall(repair_once, id, room)
        current_repair = nil
        if not ok then error(err, 0) end
    end

    local caught_at, scanned_at = 0, 0
    local function thief_prompt()
        if os.clock() - scanned_at < 0.7 or os.clock() - caught_at < 2 then return nil end
        scanned_at = os.clock()
        for _, item in ipairs(workspace:GetDescendants()) do
            if item:IsA("ProximityPrompt") and item.Enabled and item.ActionText == "Tangkap!" then return item end
        end
        return nil
    end

    -- the server refuses Catch from afar: jump to the thief, catch, jump back
    local function catch(id, prompt)
        auto_button.Text = "AUTO: ON - tangkap maling"
        local character = player.Character
        if not character then return end
        local home = character:GetPivot()
        for _ = 1, 4 do
            local part = prompt.Parent
            local spot = part and (part:IsA("Attachment") and part.WorldPosition or part:IsA("BasePart") and part.Position)
            if not (running(id) and spot and prompt.Enabled) then break end
            character:PivotTo(CFrame.new(spot + Vector3.new(0, 3, 0))) -- again each try: the thief moves
            task.wait(0.15) -- let the server see the new position
            if type(request(id, "Catch")) == "table" then break end
        end
        character:PivotTo(home)
        caught_at = os.clock()
    end

    local parcel_at = 0
    local function find_prompt(action)
        local folder = workspace:FindFirstChild("KostPrompts")
        for _, item in ipairs(folder and folder:GetDescendants() or {}) do
            if item:IsA("ProximityPrompt") and item.Enabled and item.ActionText == action then return item end
        end
        return nil
    end

    -- Take needs a package Id that no log explains, so the game's own prompt sends it
    local function parcel(id, take, deliver)
        parcel_at = os.clock()
        if not deliver then
            if not fireproximityprompt then auto_button.Text = "AUTO: ON - no fireproximityprompt" return end
            auto_button.Text = "AUTO: ON - angkat paket"
            fireproximityprompt(take)
            task.wait(0.6)
            if not running(id) then return end
        end
        auto_button.Text = "AUTO: ON - antar paket"
        request(id, "Errand", { Do = "Deliver" })
    end

    -- auto tour: send the remote directly; only if refused, blink to the prompt and back
    local toured_at, tour_wait = -999, 0

    local function tour_ok(reply)
        return type(reply) == "table" and reply.Icon == "Tour"
    end

    local function tour(id, prompt)
        auto_button.Text = "AUTO: ON - tour " .. prompt.ObjectText
        local reply = request(id, "Errand", { Do = "Tour" })
        if not tour_ok(reply) and running(id) then
            local character = player.Character
            local part = prompt.Parent
            if character and part and part:IsA("BasePart") then
                local home = character:GetPivot()
                character:PivotTo(CFrame.new(part.Position + Vector3.new(0, 3, 0)))
                task.wait(0.4) -- let the server see the new position
                if running(id) then reply = request(id, "Errand", { Do = "Tour" }) end
                character:PivotTo(home)
            end
        end
        if tour_ok(reply) then
            toured_at, tour_wait = os.clock(), os.clock() + 2
        else
            tour_wait = os.clock() + 5
            if running(id) then auto_button.Text = "AUTO: ON - tour ditolak server" end
        end
    end

    -- auto nimbrung: only the prompt knows the Group, so blink there, fire it, blink back
    local joined = {} -- prompt -> time of last failed try
    local done = {} -- prompt -> true once joined; cleared once the chat is gone
    local next_join = 0 -- one pause for all chats, so a failing one cannot spam
    local JOIN_GROUPS = 81 -- 9 per lot x 9 lots; numbering across lots is a guess

    local function join_prompt()
        for prompt in pairs(done) do
            -- the head count in the text changes during a chat, so it is not compared
            if not (prompt.Parent and prompt.Enabled) then done[prompt] = nil end
        end
        if os.clock() < next_join then return nil end
        local folder = workspace:FindFirstChild("KostPrompts")
        for _, item in ipairs(folder and folder:GetDescendants() or {}) do
            if item:IsA("ProximityPrompt") and item.Enabled and item.ActionText == "Nimbrung"
                and not done[item] and os.clock() - (joined[item] or -999) > 60 then
                return item
            end
        end
        return nil
    end

    -- joining by hand counts too
    table.insert(connections, game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt)
        if prompt.ActionText == "Nimbrung" then done[prompt] = true end
    end))

    local function try_groups(id)
        for group = 1, JOIN_GROUPS do
            if not running(id) then return false end
            if request(id, "Join", { Group = group }) == true then return true end
        end
        return false
    end

    local function join(id, prompt)
        joined[prompt] = os.clock()
        auto_button.Text = "AUTO: ON - nimbrung"
        local ok = false
        local character = player.Character
        local part = prompt.Parent
        if running(id) and character and part and part:IsA("BasePart") then
            local home = character:GetPivot()
            character:PivotTo(CFrame.new(part.Position + Vector3.new(0, 3, 0)))
            task.wait(0.4) -- let the server see the new position
            ok = try_groups(id)
            character:PivotTo(home)
        end
        if ok then done[prompt] = true end
        next_join = os.clock() + (ok and 20 or 60)
    end

    -- one lane per job; a lock only where two jobs share server state (hands, open bill)
    local busy, waiting_for, job_of, worked = {}, {}, setmetatable({}, { __mode = "k" }), {}
    local function locked(name, id, job)
        local who = job_of[coroutine.running()]
        local rank = who and table.find(UI.jobOrder(), who) or 99
        waiting_for[name] = waiting_for[name] or {}
        local line_ = waiting_for[name]
        local ticket = { rank = rank }
        line_[ticket] = true
        local function outranked()
            for other in pairs(line_) do
                if other.rank < rank then return true end
            end
            return false
        end
        while (busy[name] or outranked()) and running(id) do task.wait(0.1) end
        line_[ticket] = nil
        if not running(id) then return end
        busy[name] = true
        if who then worked[who] = true end
        local ok, err = pcall(job)
        busy[name] = false
        if not ok then error(err, 0) end
    end

    -- Errand/Clean diterima server dari jarak berapa pun, jadi karakter nggak perlu jalan
    function errand.refresh(id)
        if os.clock() - errand.at < 3 then return end
        errand.at = os.clock()
        request(id, "State")
    end

    function errand.try(id, key, action, args)
        if os.clock() < (errand.wait[key] or 0) then return false end
        if request(id, action, args) then return true end
        errand.wait[key] = os.clock() + 20 -- ditolak (biasanya udah diambil staf)
        return false
    end

    function errand.dump(id)
        if os.clock() < (errand.wait.Dump or 0) then return end
        local gates = {}
        pcall(function()
            local layout = require(game:GetService("ReplicatedStorage").Shared.KostLayout)
            layout.use(layout.planOf(errand.lots, errand.facilities and errand.facilities.Lift))
            for number, lot in pairs(errand.lots) do
                if not lot.Sport and layout.gateLot(number) == number then table.insert(gates, number) end
            end
        end)
        if #gates == 0 then gates = { 1 } end
        for _, gate in ipairs(gates) do
            if request(id, "Errand", { Do = "Dump", Id = gate }) then return end
        end
        errand.wait.Dump = os.clock() + 10
    end

    function errand.bins(id)
        local data = errand.data
        if not data then return end
        local carry = data.Carry
        if carry and carry.Kind ~= "Trash" then return end
        if not carry or (carry.Count or 0) < 3 then
            for _, room in pairs(data.Bins or {}) do
                if errand.try(id, "Bin" .. tostring(room), "Errand", { Do = "Bin", Id = room }) then return end
            end
        end
        if carry then errand.dump(id) end
    end

    function errand.parcel(id)
        local data = errand.data
        if not data then return end
        local carry = data.Carry
        if carry then
            if carry.Kind == "Package" then
                errand.try(id, "Deliver" .. tostring(carry.Id), "Errand", { Do = "Deliver" })
            elseif not job_on["Sampah kamar"] then
                errand.dump(id) -- tangan penuh sampah padahal jalur sampah mati
            end
            return
        end
        for _, package in pairs(data.Packages or {}) do
            if package.Free and errand.try(id, "Take" .. tostring(package.Id), "Errand", { Do = "Take", Id = package.Id }) then
                errand.try(id, "Deliver" .. tostring(package.Id), "Errand", { Do = "Deliver" })
                return
            end
        end
    end

    function errand.yard(id)
        for _, slot in pairs(errand.trash or {}) do
            if errand.try(id, "Clean" .. tostring(slot), "Clean", { Slot = slot }) then return end
        end
    end

    local asked_at = 0
    local JOBS = { "Nimbrung", "Tur tamu", "Maling", "Tagih", "Repair", "Sampah kamar", "Paket", "Sampah halaman", "Calon" }

    local lanes = {
        function(id) -- nimbrung
            if urgent() then return end
            local prompt = join_prompt()
            if prompt then locked("body", id, function() join(id, prompt) end) end
        end,
        function(id) -- tour
            if urgent() then return end
            if os.clock() < tour_wait then return end
            local prompt = find_prompt("Jelaskan") or find_prompt("Ajak keliling")
            if prompt then
                locked("work", id, function()
                    locked("body", id, function() tour(id, prompt) end)
                end)
            end
        end,
        function(id) -- thief
            local thief = thief_prompt()
            if thief then locked("body", id, function() catch(id, thief) end) end
        end,
        function(id) -- rent
            local room = due_room()
            if room then
                locked("pay", id, function()
                    auto_button.Text = "AUTO: ON - tagih kamar " .. tostring(room)
                    collect(id, room)
                end)
            end
        end,
        function(id) -- repairs
            -- Repair came back nil twice right after a tour started, so hold repairs while one is running
            local touring = find_prompt("Jelaskan") and os.clock() - toured_at < 20
            if touring then return end
            local room = broken_room()
            if room then
                locked("work", id, function()
                    fixing = true
                    local ok, err = pcall(repair, id, room)
                    fixing = false
                    if not ok then error(err, 0) end
                end)
            end
        end,
        function(id) -- room trash (3 kantong baru buang)
            errand.refresh(id)
            locked("hands", id, function() errand.bins(id) end)
        end,
        function(id) -- parcels
            errand.refresh(id)
            locked("hands", id, function() errand.parcel(id) end)
        end,
        function(id) -- loose trash
            errand.refresh(id)
            errand.yard(id)
        end,
        function(id) -- applicants
            if UI.get("Mode") == "Manual" then return end
            if UI.get("Tahan kalau ada kamar rusak") and broken_room() then return end
            if not waiting and os.clock() - asked_at < 2 then return end
            asked_at = os.clock()
            lie_found = false
            local data = request(id, "Next")
            if not running(id) then return end
            local applicant = type(data) == "table" and data.Applicant
            if not applicant then waiting = false return end
            set_line("Pelamar", "BARU " .. tostring(applicant.Card and applicant.Card.Name))
            queue_card(tostring(applicant.Card and applicant.Card.Name), applicant.Look and applicant.Look.User)
            auto_button.Text = "AUTO: ON - " .. tostring(applicant.Card and applicant.Card.Name)
            local flags = judge(applicant)
            if not flags then clear_queue() stop("unknown card") return end
            if #flags == 0 then
                if not ok_people then stop("config Applicants nggak kebaca") return end
                for _, key in ipairs(UI.get("Tanya cerita") and QUESTIONS or {}) do
                    if lie_found or not running(id) then break end
                    local reply = request(id, ask_action, { Key = key })
                    if has_lie(reply) then lie_found = true end
                end
                if not running(id) then return end
                if lie_found then
                    verdict.Text = "JAHAT -> TOLAK: CERITA"
                    verdict.BackgroundColor3 = Color3.fromRGB(150, 40, 40)
                end
            end
            local accept = #flags == 0 and not lie_found
            if UI.get("Mode") == "Tanya dulu" then
                local ask = {}
                S.decision = ask
                while ask.answer == nil and running(id) and UI.get("Mode") == "Tanya dulu" do task.wait(0.2) end
                S.decision = nil
                if not running(id) then clear_queue() return end
                if ask.answer ~= nil then accept = ask.answer end
            end
            task.wait(1)
            local result = request(id, "Decide", { Marks = {}, Accept = accept })
            if running(id) and type(result) ~= "table" then
                task.wait(3)
                result = request(id, "Decide", { Marks = {}, Accept = accept })
            end
            if not running(id) then return end
            if type(result) ~= "table" then clear_queue() set_line("Pelamar", "Decide gagal, lewati") waiting = false return end
            if result.Correct ~= true and UI.get("Stop kalau verdict salah") then stop("wrong verdict: send log") return end
            set_line("Pelamar", (accept and "TERIMA " or "TOLAK ") .. tostring(applicant.Card.Name))
            local why = table.concat(flags, ", ")
            if lie_found then why = why == "" and "CERITA" or why .. ", CERITA" end
            stats.Calon += 1
            add_card(accept, tostring(applicant.Card.Name),
                accept and (result.Room and "Kamar " .. result.Room or "Tanpa kamar") or why, applicant.Look and applicant.Look.User)
            if accept and result.Room and turbo then
                -- at most one payment in the background
                while paying and running(id) do task.wait(0.2) end
                if not running(id) then return end
                paying, skipped[result.Room] = true, os.clock() -- keep the rent lane off this room
                task.spawn(function()
                    local ok, err = pcall(locked, "pay", id, function() collect(id, result.Room) end)
                    paying = false
                    if not ok and running(id) then stop(tostring(err)) end
                end)
            elseif accept and result.Room then
                locked("pay", id, function() collect(id, result.Room) end)
            end
        end,
    }

    local function run(id)
        for index, lane in ipairs(lanes) do
            local job = JOBS[index]
            task.spawn(function()
                job_of[coroutine.running()] = job
                local fails_ = 0
                while running(id) do
                    if job_on[job] then
                        worked[job] = false
                        local ok, err = pcall(lane, id)
                        if ok then
                            fails_ = 0
                            if worked[job] then task.wait(UI.get("Jeda " .. job, 0)) end
                        elseif running(id) then
                            fails_ += 1
                            if fails_ > UI.get("Coba ulang " .. job, 3) then
                                stop(tostring(err))
                            else
                                set_line(job, "error, coba lagi " .. fails_ .. ": " .. tostring(err))
                                task.wait(3)
                            end
                        end
                    end
                    task.wait(0.2)
                end
            end)
        end
    end

    toggle_auto = function(v)
        if not v then stop() return end
        if auto then return end
        if not remote then stop("KostRequest missing") return end
        auto, waiting = true, true
        run_id += 1
        started_at = os.clock()
        table.clear(skipped)
        auto_button.Text = "AUTO: ON"
        local id = run_id
        task.spawn(function()
            local ok, err = pcall(run, id)
            if not ok and active then stop(tostring(err)) end
        end)
    end

    -- auto party: lots with a maxed garden (Festival); a refused lot is on cooldown, retry in 60 s
    local next_try = {}
    local function party_round()
        local config = require(game:GetService("ReplicatedStorage").Shared.Config.Rooms)
        local ok, _, state = invoke(remote, "State")
        if not ok or type(state) ~= "table" then return end
        local found = false
        for _, lot in pairs(state.Lots or {}) do
            if not lot.Sport and (lot.Garden or 0) >= #config.Garden then
                found = true
                if job_on.Pesta and active and os.clock() >= (next_try[lot.Id] or 0) then
                    next_try[lot.Id] = os.clock() + 60
                    local sent, result, after = invoke(remote, "Party", { Lot = lot.Id })
                    if sent and type(result) == "table" then
                        stats.income += tonumber(result.Money) or 0
                        stats.party += tonumber(result.Money) or 0
                        set_line("Pesta", string.format("SUKSES lahan %s, %s tamu, Rp%s", tostring(lot.Id),
                            tostring(result.Guests or 0), tostring(result.Money or 0)))
                        if firesignal and changed and type(after) == "table" then
                            pcall(firesignal, changed.OnClientEvent, after)
                        end
                    end
                end
            end
        end
        if not found and not next_try.none then
            next_try.none = 1
            set_line("Pesta", "belum ada Taman Festival")
        end
    end
    task.spawn(function()
        local party_error
        while active do
            if job_on.Pesta and remote then
                local ok, err = pcall(party_round)
                if not ok and err ~= party_error then
                    party_error = err
                    set_line("Pesta", "error: " .. tostring(err))
                end
            end
            task.wait(15)
        end
    end)

    local anti_afk = true
    UI.on("Anti AFK", function(v) anti_afk = v end)
    table.insert(connections, game:GetService("Players").LocalPlayer.Idled:Connect(function()
        if not anti_afk then return end
        local virtual = game:GetService("VirtualUser")
        virtual:CaptureController()
        virtual:ClickButton2(Vector2.zero)
    end))
    end


return start_spy

end
mods["town"] = function()
local env = getgenv()
local UI = import("ui")
local core = import("core")
local invoke, stats = core.invoke, core.stats

-- auto build houses. Request seen in a capture: "TownHouse", {House=1, Rent=true, View=1}
local function start_town()
    local RS = game:GetService("ReplicatedStorage")
    local remote = RS:WaitForChild("KostRequest", 10)
    local changed = RS:WaitForChild("KostChanged", 10)
    local ok_config, config = pcall(function() return require(RS.Shared.Config.Town) end)
    if not (remote and changed and ok_config) then warn("[town] remote or Config.Town not found") return end

    local VIEW = 1 -- 1 Minimalis, 2 Klasik, 3 Tropis, 4 Bata (order of Config.Town.Looks)
    local retry_at = {}

    local function log(text)
        local failed = text:find("DITOLAK") or text:find("error")
        UI.flog(failed and "GAGAL " or "SUKSES", text)
        UI.upgradeLog.log(os.date("%H:%M:%S ") .. text)
    end

    local function has_house(town, id)
        for _, house in pairs(type(town.Houses) == "table" and town.Houses or {}) do
            if type(house) == "table" and house.Id == id then return true end
        end
        return false
    end

    -- house ids run through the blocks in order: A is 1..12, B starts at 13
    local function next_house(town)
        local id = 0
        for block, info in ipairs(config.Blocks) do
            if block > (tonumber(town.Blocks) or 0) then return end
            for _ = 1, info.Count do
                id += 1
                if not has_house(town, id) and os.clock() >= (retry_at[id] or 0) then return id, info.Cost end
            end
        end
    end

    -- auto open businesses. Request seen in a capture: "ShopBuy", {Key="Galon"}
    local ok_shops, shops = pcall(function() return require(RS.Shared.Config.Usaha) end)
    local shop_retry, bought = {}, {}

    -- the layout of state.Shops.List with an owned shop is not seen yet: accept the likely shapes
    local function owns(list, key)
        for k, v in pairs(type(list) == "table" and list or {}) do
            if k == key or v == key or (type(v) == "table" and v.Key == key) then return true end
        end
        return false
    end

    local function shop_step()
        if not ok_shops then return end
        local ok, _, state = invoke(remote, "State")
        if not (ok and type(state) == "table" and type(state.Shops) == "table" and type(state.Cash) == "number") then return end
        for _, shop in ipairs(shops.List) do -- listed cheapest first
            local key = shop.Key
            if not bought[key] and not owns(state.Shops.List, key) and os.clock() >= (shop_retry[key] or 0) then
                local price = shop.Land + shop.Cost[1] -- matches the "Lahan dan bangunan" price on screen
                if state.Cash - price < UI.get("Sisain", 5) * 1000000 or not UI.get("USAHA") then return end
                local sent, result, after = invoke(remote, "ShopBuy", { Key = key })
                if sent and result == nil and after == nil then return end -- server busy
                local cash_after = type(after) == "table" and tonumber(after.Cash)
                if sent and cash_after and state.Cash - cash_after >= price * 0.9 then
                    bought[key] = true
                    stats.spent += state.Cash - cash_after
                    if firesignal then pcall(firesignal, changed.OnClientEvent, after) end
                    log("USAHA " .. key .. " dibuka")
                else
                    shop_retry[key] = os.clock() + 1800
                    log("USAHA " .. key .. " DITOLAK atau sudah punya, coba lagi 30 menit")
                end
                return
            end
        end
    end

    local function step()
        local ok, _, state = invoke(remote, "State")
        if not (ok and type(state) == "table" and type(state.Town) == "table" and type(state.Cash) == "number") then return end
        local id, cost = next_house(state.Town)
        if not id then return end
        if state.Cash - cost < UI.get("Sisain", 5) * 1000000 then return end
        if not UI.get("RUMAH") then return end -- switched off while waiting

        local rent = UI.get("Rumah dikontrak") == true
        local sent, result, after = invoke(remote, "TownHouse", { House = id, Rent = rent, View = VIEW })
        if sent and result == nil and after == nil then return end -- server busy, next round
        if sent and type(after) == "table" and type(after.Town) == "table" and has_house(after.Town, id) then
            if firesignal then pcall(firesignal, changed.OnClientEvent, after) end
            stats.spent += math.max(0, state.Cash - (tonumber(after.Cash) or state.Cash))
            log("RUMAH " .. id .. (rent and " dibangun (kontrak)" or " dibangun (jual)"))
        else
            retry_at[id] = os.clock() + 1800
            log("RUMAH " .. id .. " DITOLAK, coba lagi 30 menit")
        end
    end

    task.spawn(function()
        while env.JuraganUIDestroy == UI.Destroy do
            if UI.get("RUMAH") then
                local ok, err = pcall(step)
                if not ok then log("RUMAH error: " .. tostring(err)) end
            end
            if UI.get("USAHA") then
                local ok, err = pcall(shop_step)
                if not ok then log("USAHA error: " .. tostring(err)) end
            end
            task.wait(5)
        end
    end)
end

start_town()

end
mods["kawasan"] = function()
local env = getgenv()
local UI = import("ui")
local core = import("core")
local invoke, stats = core.invoke, core.stats

-- update 2.0: apartemen, perumahan, galon, surat. Nama aksi dari source client place versi 87
local function start_kawasan()
    local RS = game:GetService("ReplicatedStorage")
    local player = game:GetService("Players").LocalPlayer
    local remote = RS:WaitForChild("KostRequest", 10)
    local changed = RS:WaitForChild("KostChanged", 10)
    local ok_modules, Tower, Town, Usaha, Rooms, Checks, People = pcall(function()
        local shared_folder = RS.Shared
        return require(shared_folder.Tower), require(shared_folder.Town), require(shared_folder.Usaha),
            require(shared_folder.KostLayout), require(shared_folder.Config.Checks),
            require(shared_folder.Config.Applicants)
    end)
    if not (remote and changed and ok_modules) then
        warn("[kawasan] remote atau modul game tidak ketemu: " .. tostring(Tower))
        return
    end

    local function log(text)
        UI.upgradeLog.log(os.date("%H:%M:%S ") .. text)
    end

    local function detail(args)
        local parts = {}
        for _, name in ipairs({ "Key", "Unit", "House", "Room", "Spot", "Score", "Place", "Pick" }) do
            if args and args[name] ~= nil then table.insert(parts, tostring(args[name])) end
        end
        return #parts > 0 and (" " .. table.concat(parts, " ")) or ""
    end

    local function go(spot)
        if not (spot and UI.get("Datangi lokasi")) then return end
        local plots = workspace:FindFirstChild("Plots")
        local plot = plots and plots:FindFirstChild(player:GetAttribute("Plot") or "")
        local character = player.Character
        if not (plot and character) then return end
        character:PivotTo(plot:GetAttribute("Origin") * CFrame.new(spot + Vector3.new(0, 3.5, 0)))
        task.wait(0.6)
    end

    local retry_at = {}
    local function ready(key)
        return os.clock() >= (retry_at[key] or 0)
    end

    -- balasan: ok, result, state. result kosong dengan state = ditolak, dua-duanya kosong = server sibuk
    local function act(key, spot, action, args)
        local what = action .. detail(args)
        UI.flog("PROSES", what)
        go(spot)
        if spot then
            local plots = workspace:FindFirstChild("Plots")
            local plot = plots and plots:FindFirstChild(player:GetAttribute("Plot") or "")
            local character = player.Character
            if plot and character then
                local target = (plot:GetAttribute("Origin") * CFrame.new(spot)).Position
                UI.trace(string.format("POSISI %s | jarak=%.0f stud | datangi=%s", what,
                    (character:GetPivot().Position - target).Magnitude, tostring(UI.get("Datangi lokasi") == true)))
            end
        end
        local ok, result, state = invoke(remote, action, args)
        if not ok or (result == nil and state == nil) then
            UI.flog("GAGAL ", what .. (ok and " (server sibuk)" or " (error: " .. tostring(result) .. ")"))
            retry_at[key] = os.clock() + 5
            return nil
        end
        if type(state) == "table" and firesignal then pcall(firesignal, changed.OnClientEvent, state) end
        local refused = type(result) == "table" and (result.Refused or result.Ok == false)
        if not result or refused then
            retry_at[key] = os.clock() + 120
            UI.flog("GAGAL ", what .. " (ditolak server" .. (refused and ": " .. tostring(result.Refused or "Ok=false") or "") .. ")")
            log(action .. " DITOLAK" .. (UI.get("Datangi lokasi") and "" or " (coba nyalakan Datangi lokasi)"))
            return nil
        end
        UI.flog("SUKSES", what)
        log(action .. " ok")
        return result, state
    end

    local function affordable(cash, cost)
        return cash - cost >= UI.get("Sisain", 5) * 1000000
    end

    -- ---------------------------------------------------------------- calon penyewa apartemen
    local MONTHS = { Januari = 1, Februari = 2, Maret = 3, April = 4, Mei = 5, Juni = 6,
        Juli = 7, Agustus = 8, September = 9, Oktober = 10, November = 11, Desember = 12 }
    local function date_key(text)
        local d, m, y = tostring(text):match("^(%d+) (%a+) (%d+)$")
        if not d or not MONTHS[m] then return nil end
        return tonumber(y) * 10000 + MONTHS[m] * 100 + tonumber(d)
    end

    local cities, lies = {}, {}
    for _, city in ipairs(People.Cities) do cities[city[1]] = city[2] end
    for _, job in ipairs(People.Jobs) do lies[job.Work[2]], lies[job.Hours[2]] = true, true end
    for _, text in ipairs(People.Move.Odd) do lies[text] = true end

    local function screen_applicant(level)
        local reply = act("AptNext", Tower.Office, "AptNext")
        local applicant = reply and reply.Applicant
        if not applicant then return end
        local card, look = applicant.Card, applicant.Look
        local unlocked = {}
        for _, check in ipairs(Checks) do unlocked[check.Key] = check.Level <= level end

        local marks, bad = {}, false
        local function mark(key, failed)
            if failed and unlocked[key] then marks[key], bad = true, true end
        end
        local expiry, today = date_key(card.Expiry), date_key(applicant.Today)
        local code = cities[card.City]
        mark("Foto", card.Photo ~= nil and card.Photo.User ~= look.User)
        mark("Berlaku", expiry ~= nil and today ~= nil and expiry < today)
        mark("Lambang", card.Emblem ~= "lambang_asli")
        mark("Judul", card.Title ~= "ktp_dasar")
        mark("Kode", code ~= nil and tostring(card.Number):sub(1, 3) ~= code)
        mark("UV", card.UV ~= "ktp_uv_asli")

        if not bad and unlocked.Cerita and UI.get("Tanya cerita") then
            local left = reply.QuestionsLeft or 0
            for _, question in ipairs({ "Work", "Hours", "Move" }) do
                if left <= 0 or bad then break end
                local _, answer = invoke(remote, "AptAsk", { Key = question })
                if type(answer) ~= "table" then break end
                left = answer.QuestionsLeft or 0
                mark("Cerita", lies[answer.Answer] == true)
            end
        end

        local verdict = act("AptDecide", nil, "AptDecide", { Accept = not bad, Marks = marks })
        if verdict and verdict.Correct ~= true and UI.get("Stop kalau verdict salah") then
            UI.set("APARTEMEN", false)
            log("APARTEMEN berhenti: verdict salah")
        end
    end

    -- ---------------------------------------------------------------- apartemen
    local function apartment_income(state)
        local apt = state.Apt
        if apt.Carry and ready("AptGive") then
            local reply = act("AptGive", Tower.doorstep(apt.Carry), "AptGive")
            if reply then stats.income += tonumber(reply.Money) or 0 end
            return
        end
        if not apt.Carry and next(apt.Cards or {}) and ready("AptCard") then
            act("AptCard", Tower.Cards, "AptCard")
            return
        end
        local due = false
        for _, unit in pairs(apt.Units or {}) do
            if unit.Due then due = true end
            if unit.Dirty then
                for spot = 1, Tower.MessCount do
                    local key = "AptClean" .. unit.Id .. ":" .. spot
                    if unit.Dirty:sub(spot, spot) == "1" and ready(key) then
                        act(key, Tower.mess(unit.Id, spot), "AptClean", { Unit = unit.Id, Spot = spot })
                        return
                    end
                end
            end
        end
        if due and ready("AptRent") then
            local reply = act("AptRent", Tower.Cashier, "AptRent")
            if reply then stats.income += tonumber(reply.Money) or 0 end
            return
        end
        if (apt.Guests or 0) > 0 and ready("AptBook") then
            local booking = act("AptBook", Tower.Desk, "AptBook")
            if type(booking) ~= "table" or type(booking.List) ~= "table" then return end
            local pick = 0
            for index, row in ipairs(booking.List) do
                if row.Name == booking.Name and row.Code == booking.Code then pick = index end
            end
            local reply = act("AptCheckIn", nil, "AptCheckIn", { Pick = pick })
            if reply then stats.income += tonumber(reply.Money) or 0 end
            return
        end
        if apt.Duty and ready("AptDuty") then
            local duty = act("AptDuty", Tower.lift(1) - Vector3.new(0, 0, 9), "AptDuty")
            if type(duty) == "table" and type(duty.List) == "table" then
                local reply = act("AptDutyEnd", nil, "AptDutyEnd", { Picks = duty.List })
                if reply then stats.income += tonumber(reply.Money) or 0 end
            end
            return
        end
        if apt.Waiting and ready("AptNext") then
            screen_applicant(state.Level or 1)
            return
        end
        if apt.Fac and apt.Fac.Langit and ready("AptEvent") then
            local reply = act("AptEvent", Vector3.new(Tower.X, apt.Floors * Tower.Height, 201), "AptEvent")
            if reply then stats.income += tonumber(reply.Money) or 0 end
            retry_at.AptEvent = os.clock() + Tower.Config.Event.Cooldown
        end
    end

    -- unit termurah yang belum ada; lantai baru kalau lantai teratas sudah penuh
    local function apartment_build(state)
        local apt, owned, count = state.Apt, {}, 0
        for _, unit in pairs(apt.Units or {}) do
            owned[unit.Id] = true
            count += 1
        end
        for floor = 1, apt.Floors do
            for number = 1, Tower.Config.PerFloor do
                local id = Tower.id(floor, number)
                if not owned[id] then
                    local key = "AptUnit" .. id
                    if ready(key) and affordable(state.Cash, Tower.unitCost(count + 1)) then
                        act(key, Tower.doorstep(id), "AptUnit", { Unit = id })
                    end
                    return
                end
            end
        end
        local floor = apt.Floors + 1
        if floor <= Tower.Config.Floors and ready("AptFloor") and affordable(state.Cash, Tower.floorCost(floor)) then
            act("AptFloor", nil, "AptFloor")
        end
    end

    -- ---------------------------------------------------------------- perumahan dan surat
    local function town_income(state)
        local town = state.Town
        if (town.Box or 0) > 0 and ready("TownBox") then
            local reply = act("TownBox", Town.Pos, "TownBox")
            if reply then stats.income += tonumber(reply.Money) or 0 end
            return
        end
        local guest = town.Guest
        if guest and not guest.Busy then
            if guest.Gate and ready("TownTour") then
                act("TownTour", Town.Meet, "TownTour")
                return
            end
            if not guest.Gate and guest.Here and ready("TownTalk") then
                local offer = act("TownTalk", Town.doorstep(guest.House), "TownTalk")
                if type(offer) ~= "table" then return end
                -- 1 harga tetap (50%), 2 bonus 2% (85%), 3 turun 5% (97%); teman lama pasti jadi
                local picks = { Tetap = 1, ["Bonus 2%"] = 2, ["Turun 5%"] = 3 }
                local choice = offer.Old and 1 or picks[UI.get("Tawaran")] or 2
                local reply = act("TownOffer", nil, "TownOffer", { Pick = choice })
                if reply then
                    stats.income += type(reply) == "table" and tonumber(reply.Money) or 0
                else
                    retry_at.TownTalk = os.clock() + 60 -- otherwise TownTalk repeats right away
                end
                return
            end
        end
        if state.Home and state.Home.Level >= 2 and (state.Home.Mail or 0) > 0 and ready("HomeMail") then
            act("HomeMail", nil, "HomeMail")
        end
    end

    -- ---------------------------------------------------------------- antar galon
    local function water(state)
        local shops = state.Shops
        if shops.Cart then
            for _, room in pairs(shops.Cart) do
                local key = "ShopDrop" .. room
                if ready(key) then
                    local spot = (Rooms.roomFrame(room) * CFrame.new(3, 0.6, -8)).Position
                    local reply = act(key, spot, "ShopDrop", { Room = room })
                    if reply then stats.income += tonumber(reply.Money) or 0 end
                    return
                end
            end
        elseif (shops.Orders or 0) > 0 and ready("ShopCart") then
            act("ShopCart", Usaha.at("Galon", Usaha.Cart.X, 0, Usaha.Cart.Z - 4), "ShopCart", {})
        end
    end

    -- ---------------------------------------------------------------- usaha, lahan, fasilitas
    local UsahaConfig = require(RS.Shared.Config.Usaha)

    -- beli satu yang termurah per putaran, supaya saldo selalu dari state terbaru
    local function cheapest(state, list)
        table.sort(list, function(a, b) return a.cost < b.cost end)
        for _, item in ipairs(list) do
            if ready(item.key) and affordable(state.Cash, item.cost) then
                act(item.key, nil, item.action, item.args)
                return
            end
        end
    end

    local function shop_level(state)
        local list = {}
        for _, shop in ipairs(UsahaConfig.List) do
            local owned = (state.Shops.List or {})[shop.Key]
            local cost = owned and shop.Cost[owned.L + 1]
            if cost then
                table.insert(list, { key = "ShopBuy" .. shop.Key, cost = cost, action = "ShopBuy", args = { Key = shop.Key } })
            end
        end
        cheapest(state, list)
    end

    local function shop_crew(state)
        for key, shop in pairs(state.Shops.List or {}) do
            local id = "ShopCrew" .. key
            if not shop.On and (shop.N or 0) >= UsahaConfig.Learn and ready(id) then
                act(id, nil, "ShopCrew", { Key = key, On = true })
                return
            end
        end
    end

    -- Help: 0 tidak, 1 teman, 2 semua. Hanya menyalakan yang masih mati.
    local function shop_help(state)
        for key, shop in pairs(state.Shops.List or {}) do
            local id = "ShopHelp" .. key
            if shop.Help == 0 and ready(id) then
                act(id, nil, "ShopHelp", { Key = key, Mode = 1 })
                return
            end
        end
    end

    local function apartment_level(state)
        local list = {}
        for _, unit in pairs(state.Apt.Units or {}) do
            local nextLevel = Tower.Config.Levels[unit.L + 1]
            if nextLevel then
                table.insert(list, { key = "AptUp" .. unit.Id, cost = nextLevel.Cost, action = "AptUp", args = { Unit = unit.Id } })
            end
        end
        cheapest(state, list)
    end

    local function apartment_daily(state)
        local units, total, daily = {}, 0, 0
        for _, unit in pairs(state.Apt.Units or {}) do
            total += 1
            if unit.D then daily += 1 else table.insert(units, unit.Id) end
        end
        if daily >= math.floor(total * Tower.Config.Daily.Share) then return end
        table.sort(units)
        for _, id in ipairs(units) do
            if ready("AptMode" .. id) then
                act("AptMode" .. id, nil, "AptMode", { Unit = id, Daily = true })
                return
            end
        end
    end

    local function expand(state)
        local list = {}
        local function add(key, cost, action, args)
            table.insert(list, { key = key, cost = cost, action = action, args = args })
        end
        local apt, town = state.Apt, state.Town
        if not (apt and apt.Open) then return end
        if not apt.Land then
            add("AptLand", Tower.Config.Land, "AptLand")
        else
            for _, f in ipairs(Tower.Config.Facilities) do
                if not (apt.Fac or {})[f.Key] and apt.Floors >= f.Floor then
                    add("AptFacility" .. f.Key, f.Cost, "AptFacility", { Key = f.Key })
                end
            end
        end
        if town then
            local config = Town.Config
            if town.Blocks == 0 then
                add("TownLand", config.Land, "TownLand")
            else
                local nextBlock = config.Blocks[town.Blocks + 1]
                if nextBlock then
                    local filled = 0
                    for id, house in pairs(town.Houses or {}) do
                        local info = Town.List[house.Id or id]
                        if info and info.Block == town.Blocks and house.Name then filled += 1 end
                    end
                    if filled >= Town.need(town.Blocks) then add("TownBlock", nextBlock.Open, "TownBlock") end
                end
                for _, f in ipairs(config.Facilities) do
                    if not (town.Fac or {})[f.Key] and town.Blocks >= f.Block then
                        add("TownFacility" .. f.Key, f.Cost, "TownFacility", { Key = f.Key })
                    end
                end
            end
        end
        cheapest(state, list)
    end

    -- ---------------------------------------------------------------- kerja usaha, cek rumah, cerita, mes, rumah pribadi
    local Home = require(RS.Shared.Home)
    local Stories = require(RS.Shared.Stories)
    local MesConfig = require(RS.Shared.Config.Mes)

    -- kirim hasil kerja; server punya waktu minimal, jadi diulang seperti client asli
    local function submit(action, args)
        UI.flog("PROSES", action .. detail(args) .. " (kirim hasil)")
        for _ = 1, 20 do
            local ok, result, state = invoke(remote, action, args)
            if ok and result and not (type(result) == "table" and (result.Refused or result.Ok == false)) then
                if type(state) == "table" and firesignal then pcall(firesignal, changed.OnClientEvent, state) end
                if type(result) == "table" and result.Good == false then
                    UI.flog("GAGAL ", action .. " (hasil dinilai belum rapi)")
                    return nil
                end
                UI.flog("SUKSES", action .. detail(args))
                return result
            end
            task.wait(0.5)
        end
        UI.flog("GAGAL ", action .. " (tidak diterima setelah 20 kali)")
    end

    local WORK_TIME = 6 -- detik; Config.Usaha.MinTime = 4

    local function shop_serve(state)
        for key, shop in pairs(state.Shops.List or {}) do
            local id = "ShopServe" .. key
            if (shop.Waiting or 0) > 0 and ready(id) then
                if act(id, Usaha.owner(key), "ShopServe", { Key = key }) then
                    UI.flog("PROSES", "menunggu " .. WORK_TIME .. " detik")
                    task.wait(WORK_TIME)
                    local reply = submit("ShopDone", { Score = 3 })
                    if reply then
                        stats.income += (tonumber(reply.Money) or 0) + (tonumber(reply.Tip) or 0)
                        log("ShopDone " .. key .. " ok")
                    else
                        invoke(remote, "ShopDone", {})
                        retry_at[id] = os.clock() + 60
                        log("ShopDone " .. key .. " DITOLAK")
                    end
                end
                return
            end
        end
    end

    local function house_check(state)
        local stages = #Town.Config.Stages + 1
        for index, house in pairs(state.Town.Houses or {}) do
            local number = house.Id or index
            local building = house.S and house.S > 0 and house.S < stages and not house.Checked
            local key = "TownCheck" .. number
            if (house.Fix or building) and ready(key) then
                if act(key, Town.doorstep(number), "TownCheck", { House = number }) then
                    UI.flog("PROSES", "menunggu " .. WORK_TIME .. " detik")
                    task.wait(WORK_TIME)
                    if submit("TownCheckEnd", { Good = true }) then
                        log("TownCheckEnd " .. number .. " ok")
                    end
                    retry_at[key] = os.clock() + 15
                end
                return
            end
        end
    end

    local function story(state)
        for key, chapter in pairs((state.Stories or {}).Now or {}) do
            local info = Stories.Info[key]
            local id = "Story" .. key
            local last = info and chapter == #info.Chapters
            -- bab terakhir memilih akhir cerita (permanen), jadi hanya kalau diizinkan
            if info and ready(id) and (not last or UI.get("TAMATKAN CERITA")) then
                local talk = act(id, Stories.spot(info.Chapters[chapter].Spot), "StoryTalk", { Key = key })
                if talk then
                    UI.flog("PROSES", "menunggu " .. WORK_TIME .. " detik")
                    task.wait(WORK_TIME)
                    local pick = last and (UI.get("AKHIR KEDUA") and 2 or 1) or nil
                    local reply = submit("StoryDone", { Key = key, End = pick })
                    if reply then
                        stats.income += tonumber(reply.Money) or 0
                        log("CERITA " .. key .. " bab " .. chapter .. " selesai")
                    else
                        retry_at[id] = os.clock() + 120
                        log("StoryDone " .. key .. " DITOLAK")
                    end
                end
                return
            end
        end
    end

    local function crew_house(state)
        if not state.Crew then return end
        local nextMes = MesConfig[state.Crew.Level + 1]
        local staff = 0
        for _, job in pairs(state.Staff or {}) do staff += job.Count or 0 end
        if nextMes and state.Crew.Beds <= staff and ready("Mes") and affordable(state.Cash, nextMes.Cost) then
            act("Mes", nil, "Mes")
        end
    end

    local function own_home(state)
        if not state.Home then return end
        local nextLevel = Home.Config.Levels[state.Home.Level + 1]
        local rooms = 0
        for _ in pairs(state.Rooms or {}) do rooms += 1 end
        if nextLevel and rooms >= nextLevel.Rooms and ready("HomeBuy") and affordable(state.Cash, nextLevel.Cost) then
            act("HomeBuy", nil, "HomeBuy", { Place = state.Home.Place })
        end
    end

    -- bantu usaha pemain lain di server yang sama (upah dibatasi per hari oleh server)
    local function help_neighbor()
        local plots = workspace:FindFirstChild("Plots")
        local own = plots and plots:FindFirstChild(player:GetAttribute("Plot") or "")
        local character = player.Character
        if not (own and character) then return end
        for _, plot in ipairs(plots:GetChildren()) do
            local shops = plot ~= own and plot:FindFirstChild("Shops")
            if shops then
                for _, info in ipairs(Usaha.List) do
                    local key = info.Key
                    local id = "Visit" .. plot.Name .. key
                    local help = shops:GetAttribute("Help" .. key)
                    local open = help == 2 or (help == 1 and player:GetAttribute("VisitFriend"))
                    if open and (shops:GetAttribute("Wait" .. key) or 0) > 0 and ready(id) then
                        character:PivotTo(plot:GetAttribute("Origin") * CFrame.new(Usaha.owner(key) + Vector3.new(0, 3.5, 0)))
                        task.wait(1.5)
                        if act(id, nil, "VisitServe", { Key = key }) then
                            UI.flog("PROSES", "menunggu " .. WORK_TIME .. " detik")
                            task.wait(WORK_TIME)
                            local reply = submit("VisitDone", { Score = 3 })
                            if reply then
                                stats.income += (tonumber(reply.Money) or 0) + (tonumber(reply.Tip) or 0)
                                log("VisitDone " .. key .. " ok")
                            else
                                invoke(remote, "VisitDone", {})
                                retry_at[id] = os.clock() + 120
                            end
                        end
                        character:PivotTo(own:GetAttribute("Origin") * CFrame.new(0, 3.5, -8))
                        return
                    end
                end
            end
        end
    end

    local JOBS = {
        { "APARTEMEN", function(s) if s.Apt and s.Apt.Land then apartment_income(s) end end },
        { "UNIT APT", function(s) if s.Apt and s.Apt.Land then apartment_build(s) end end },
        { "PERUMAHAN", function(s) if s.Town then town_income(s) end end },
        { "GALON", function(s) if s.Shops then water(s) end end },
        { "NAIK USAHA", function(s) if s.Shops then shop_level(s) end end },
        { "KARYAWAN USAHA", function(s) if s.Shops then shop_crew(s) end end },
        { "BANTUAN TEMAN", function(s) if s.Shops then shop_help(s) end end },
        { "UPGRADE APT", function(s) if s.Apt and s.Apt.Land then apartment_level(s) end end },
        { "UNIT HARIAN", function(s) if s.Apt and s.Apt.Land then apartment_daily(s) end end },
        { "LAHAN FASILITAS", expand },
        { "LAYANI USAHA", function(s) if s.Shops then shop_serve(s) end end },
        { "CEK RUMAH", function(s) if s.Town then house_check(s) end end },
        { "CERITA", story },
        { "MES", crew_house },
        { "RUMAH PRIBADI", own_home },
        { "BANTU TETANGGA", help_neighbor },
    }

    task.spawn(function()
        while env.JuraganUIDestroy == UI.Destroy do
            for _, job in ipairs(JOBS) do
                if UI.get(job[1]) then
                    -- state segar per kerjaan, supaya tidak bertindak dari data lama
                    local ok, _, state = invoke(remote, "State")
                    if ok and type(state) == "table" and type(state.Cash) == "number" then
                        local good, err = pcall(job[2], state)
                        if not good then
                            UI.flog("GAGAL ", job[1] .. " error: " .. tostring(err))
                            log(job[1] .. " error: " .. tostring(err))
                        end
                    end
                end
            end
            task.wait(2)
        end
    end)
end

start_kawasan()

end
mods["ui"] = function()
local env = getgenv()
local UI = {}
do
    local rgb = Color3.fromRGB
    local C = { bg = rgb(14, 14, 16), card = rgb(22, 22, 24), row = rgb(31, 31, 35), field = rgb(39, 39, 43),
        text = rgb(237, 237, 239), dim = rgb(148, 148, 156), on = rgb(255, 255, 255), ink = rgb(9, 9, 10),
        bad = rgb(255, 90, 77), due = rgb(255, 216, 77), off = rgb(85, 85, 93) }
    UI.Colors = C
    local ICONS = import("icons")
    local tweens, input_service = game:GetService("TweenService"), game:GetService("UserInputService")
    local http = game:GetService("HttpService")
    local FILE = "juragan_kost_setelan.json"
    local JOB_LIST = { "Tagih", "Repair", "Calon", "Maling", "Sampah kamar", "Sampah halaman", "Paket", "Tur tamu",
        "Nimbrung", "Pesta" }
    local BUY_LIST = { "Lantai", "Taman", "Kamar", "Barang", "Fasilitas", "Staf", "Lahan baru" }
    local ITEMS = { "Kasur", "Lemari", "Meja", "Pendingin", "Mandi", "Interior", "Eksterior" }
    local DESC = { Tagih = "Tagih sewa penghuni", Repair = "Perbaiki kamar rusak", Calon = "Periksa calon penghuni",
        Maling = "Tangkap maling", ["Sampah kamar"] = "Buang sampah di kamar", ["Sampah halaman"] = "Bersihkan halaman",
        Paket = "Antar paket penghuni", ["Tur tamu"] = "Ajak tamu keliling", Nimbrung = "Ikut kumpul penghuni",
        Pesta = "Gelar pesta di taman", Lantai = "Tambah lantai bangunan", Taman = "Upgrade taman",
        Kamar = "Bangun kamar baru", Barang = "Upgrade isi kamar", Fasilitas = "Upgrade fasilitas kost",
        Staf = "Rekrut karyawan", ["Lahan baru"] = "Beli lahan di sebelah" }

    -- ---------------------------------------------------------------- store
    local DEFAULT = { Turbo = false, ["Anti AFK"] = true, ["Stop kalau verdict salah"] = true, ["Tanya cerita"] = true,
        Sisain = 5, Mode = "Otomatis", Tawaran = "Otomatis", ["Rekrut sampai"] = "5%", Lantai = true, Kamar = true, Fasilitas = true,
        hue = { 150, 0, 100 }, preset = "Normal" }
    for _, j in ipairs(JOB_LIST) do DEFAULT["Aktif " .. j] = j ~= "Pesta" end
    for _, i in ipairs(ITEMS) do DEFAULT["beli " .. i], DEFAULT["max " .. i] = true, 3 end
    local store, hooks, painters = {}, {}, {}
    pcall(function() store = http:JSONDecode(readfile(FILE)) end)
    if type(store) ~= "table" then store = {} end
    store.AUTO, store.UPGRADE, store.RUMAH, store.USAHA = nil, nil, nil, nil
    store["UNIT APT"] = nil
    store["NAIK USAHA"], store["UPGRADE APT"], store["LAHAN FASILITAS"] = nil, nil, nil
    store["TAMATKAN CERITA"], store["MES"], store["RUMAH PRIBADI"] = nil, nil, nil
    local function save()
        local copy = {}
        for k, v in pairs(store) do
            if k ~= "AUTO" and k ~= "UPGRADE" then copy[k] = v end
        end
        pcall(function() writefile(FILE, http:JSONEncode(copy)) end)
    end
    function UI.get(key, fallback)
        local v = store[key]
        if v == nil then v = DEFAULT[key] end
        if v == nil then return fallback end
        return v
    end
    function UI.set(key, value, silent)
        store[key] = value
        save()
        for _, f in ipairs(painters[key] or {}) do f(value) end
        if not silent then
            for _, f in ipairs(hooks[key] or {}) do task.spawn(f, value) end
        end
    end
    function UI.on(key, f)
        hooks[key] = hooks[key] or {}
        table.insert(hooks[key], f)
        local v = UI.get(key)
        if v ~= nil then task.spawn(f, v) end
    end
    local function watch(key, f)
        painters[key] = painters[key] or {}
        table.insert(painters[key], f)
    end
    local function order_of(key, base)
        local out, seen = {}, {}
        for _, name in ipairs(type(store[key]) == "table" and store[key] or {}) do
            if table.find(base, name) and not seen[name] then table.insert(out, name) seen[name] = true end
        end
        for _, name in ipairs(base) do
            if not seen[name] then table.insert(out, name) end
        end
        return out
    end
    function UI.jobOrder() return order_of("order", JOB_LIST) end
    function UI.buyOrder() return order_of("buy", BUY_LIST) end

    UI.state = { job_on = {}, rooms = {}, pins = {}, bills = {}, done = {}, passed = {}, refused = {}, queue = {},
        current = nil, applicant = nil, decision = nil, spent = {}, stats = {} }
    local state = UI.state
    for _, j in ipairs(JOB_LIST) do
        state.job_on[j] = UI.get("Aktif " .. j)
        watch("Aktif " .. j, function(v) state.job_on[j] = v end)
    end

    -- ---------------------------------------------------------------- primitives
    local screen, connections, lives, alive = nil, {}, {}, true
    local function tween(o, t, props)
        local tw = tweens:Create(o, TweenInfo.new(t, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), props)
        tw:Play()
        return tw
    end
    local function new(class, parent, props)
        local o = Instance.new(class)
        if o:IsA("GuiObject") then o.BorderSizePixel = 0 end
        if o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox") then
            o.Font, o.TextSize, o.TextColor3, o.Text = Enum.Font.BuilderSansMedium, 14, C.text, ""
        end
        if o:IsA("TextButton") then o.AutoButtonColor = false end
        for k, v in pairs(props or {}) do o[k] = v end
        o.Parent = parent
        return o
    end
    local function round(o, r) new("UICorner", o, { CornerRadius = UDim.new(0, r or 8) }) return o end
    local function outline(o) new("UIStroke", o, { Color = C.field, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) end
    local function stack(o, gap)
        return new("UIListLayout", o, { Padding = UDim.new(0, gap), SortOrder = Enum.SortOrder.LayoutOrder })
    end
    local function pad(o, x, y)
        new("UIPadding", o, { PaddingLeft = UDim.new(0, x), PaddingRight = UDim.new(0, x),
            PaddingTop = UDim.new(0, y), PaddingBottom = UDim.new(0, y) })
    end
    local function paint(f) table.insert(painters.accent, f) f() end
    painters.accent = {}
    local function hsl(h, s, l)
        s, l = s / 100, l / 100
        local a = s * math.min(l, 1 - l)
        local function f(n)
            local k = (n + h / 30) % 12
            return l - a * math.max(-1, math.min(k - 3, 9 - k, 1))
        end
        return Color3.new(f(0), f(8), f(4))
    end
    do
        local h = UI.get("hue")
        C.on = hsl(h[1], h[2], h[3])
    end
    -- nodes: every box keeps layout order = creation order
    local counter = 0
    local function box(parent, height, props)
        counter += 1
        local f = new("Frame", parent, { Size = UDim2.new(1, 0, 0, height or 0), BackgroundTransparency = 1,
            LayoutOrder = counter, AutomaticSize = height and Enum.AutomaticSize.None or Enum.AutomaticSize.Y })
        for k, v in pairs(props or {}) do f[k] = v end
        return f
    end
    local function label(parent, text, size, color, props)
        local l = new("TextLabel", parent, { BackgroundTransparency = 1, Text = text, TextSize = size or 14,
            TextColor3 = color or C.text, TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd })
        for k, v in pairs(props or {}) do l[k] = v end
        return l
    end
    local function icon(parent, name, size, color, props)
        local root = new("Frame", parent, { BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size) })
        for k, v in pairs(props or {}) do root[k] = v end
        local parts, scale, thick = {}, size / 96, math.max(1.3, size / 24 * 1.5)
        for poly in string.gmatch(ICONS[name] or "", "[^|]+") do
            local px, py
            for x, y in string.gmatch(poly, "(-?%d+),(-?%d+)") do
                x, y = tonumber(x) * scale, tonumber(y) * scale
                if px then
                    local dx, dy = x - px, y - py
                    table.insert(parts, round(new("Frame", root, { AnchorPoint = Vector2.new(0.5, 0.5),
                        Position = UDim2.fromOffset((x + px) / 2, (y + py) / 2),
                        Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy) + thick, thick),
                        Rotation = math.deg(math.atan2(dy, dx)), BackgroundColor3 = color or C.text }), 2))
                end
                px, py = x, y
            end
        end
        return root, function(c) for _, p in ipairs(parts) do p.BackgroundColor3 = c end end
    end
    local function press(b)
        local s = new("UIScale", b)
        b.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
                tween(s, 0.12, { Scale = 0.96 })
            end
        end)
        b.InputEnded:Connect(function() tween(s, 0.25, { Scale = 1 }) end)
    end
    local function button(parent, props, onClick)
        local b = round(new("TextButton", parent, props))
        press(b)
        if onClick then b.Activated:Connect(onClick) end
        return b
    end
    local function is_press(i)
        return i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1
    end
    local function draggable(handle, begin, move, finish)
        local active, from, start
        handle.InputBegan:Connect(function(i)
            if is_press(i) then active, from = i, i.Position start = begin(i) end
        end)
        table.insert(connections, input_service.InputChanged:Connect(function(i)
            if active and (i == active or i.UserInputType == Enum.UserInputType.MouseMovement) then
                move(start, i.Position - from, i.Position)
            end
        end))
        table.insert(connections, input_service.InputEnded:Connect(function(i)
            if active and (i == active or i.UserInputType == Enum.UserInputType.MouseButton1) then
                active = nil
                if finish then finish(start, i.Position - from) end
            end
        end))
    end
    local function live(parent, signature, build)
        local root = box(parent)
        stack(root, 4)
        table.insert(lives, { root = root, signature = signature, build = build })
        return root
    end
    local function refresh()
        for _, item in ipairs(lives) do
            local sig = item.signature() .. tostring(C.on)
            if sig ~= item.last then
                item.last = sig
                for _, child in ipairs(item.root:GetChildren()) do
                    if child:IsA("GuiObject") then child:Destroy() end
                end
                item.build(item.root)
            end
        end
    end

    -- ---------------------------------------------------------------- components
    local function card(parent)
        local c = round(box(parent, nil, { BackgroundTransparency = 0, BackgroundColor3 = C.card }), 12)
        outline(c)
        pad(c, 16, 12)
        stack(c, 4)
        return c
    end
    local function head(c, title, sub, ic)
        local r = box(c, sub and 40 or 22)
        local x = 0
        if ic then icon(r, ic, 20, C.text, { Position = UDim2.fromOffset(0, sub and 10 or 1) }) x = 32 end
        label(r, title, 16, C.text, { Position = UDim2.fromOffset(x, 0), Size = UDim2.new(1, -x, 0, 22),
            Font = Enum.Font.BuilderSansBold })
        if sub then label(r, sub, 13, C.dim, { Position = UDim2.fromOffset(x, 22), Size = UDim2.new(1, -x, 0, 18) }) end
    end
    local function tile(parent, name, x, y)
        local t = round(new("Frame", parent, { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(40, 40),
            BackgroundColor3 = C.row }), 10)
        icon(t, name, 20, C.text, { Position = UDim2.fromOffset(10, 10) })
        return t
    end
    local function srow(c, ic, title, sub, right)
        local r = box(c, 56)
        local x = 0
        if ic then tile(r, ic, 0, 8) x = 52 end
        label(r, title, 15, C.text, { Position = UDim2.fromOffset(x, sub and 9 or 0), Font = Enum.Font.BuilderSansBold,
            Size = UDim2.new(1, -x - (right or 56), 0, sub and 19 or 56) })
        if sub then
            label(r, sub, 13, C.dim, { Position = UDim2.fromOffset(x, 29), Size = UDim2.new(1, -x - (right or 56), 0, 17) })
        end
        return r
    end
    local function toggle(parent, key, x)
        local pill = round(new("TextButton", parent, { AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, x or 0, 0.5, 0), Size = UDim2.fromOffset(44, 26) }), 13)
        local knob = round(new("Frame", pill, { Size = UDim2.fromOffset(20, 20) }), 10)
        local function show(t)
            local v = UI.get(key) == true
            tween(pill, t, { BackgroundColor3 = v and C.on or C.row })
            tween(knob, t, { Position = UDim2.fromOffset(v and 21 or 3, 3), BackgroundColor3 = v and C.ink or C.dim })
        end
        pill.Activated:Connect(function() UI.set(key, not UI.get(key)) end)
        watch(key, function() show(0.42) end)
        paint(function() show(0) end)
        return pill
    end
    local SUB = { ["Mode performa"] = { "i_view", "Sembunyikan NPC, matikan bayangan" },
        ["Matikan render 3D"] = { "mati", "Dunia game berhenti digambar" }, AUTO = { "i_auto", "Jalankan kerjaan otomatis" }, UPGRADE = { "i_up", "Beli upgrade otomatis" },
        Turbo = { "i_turbo", "Panggil pelamar sambil nagih" }, ["Anti AFK"] = { "i_afk", "Cegah dikeluarkan karena diam" },
        ["Stop kalau verdict salah"] = { "i_hold", "Berhenti saat verdict keliru" },
        ["Tanya cerita"] = { "i_chat", "Tanyakan cerita ke calon" },
        ["Tahan kalau ada kamar rusak"] = { "i_hold", "Tunda calon sampai beres" },
        ["Notif kalau ditolak"] = { "i_bell", "Kabari saat calon ditolak" },
        ["Kunci posisi"] = { "i_lock", "Jendela tidak bisa digeser" },
        Lantai = { "Lantai", DESC.Lantai }, Kamar = { "Kamar", DESC.Kamar }, Fasilitas = { "Fasilitas", DESC.Fasilitas },
        ["Taman dulu"] = { "Taman", "Dahulukan taman buat buka Pesta" },
        ["Beli lahan"] = { "Lahan baru", DESC["Lahan baru"] },
        RUMAH = { "i_up", "Bangun rumah di blok yang sudah dibuka" },
        USAHA = { "i_up", "Beli usaha baru, termurah dulu" },
        APARTEMEN = { "i_auto", "Sewa, bersih, tamu, kartu, calon, lift" },
        ["UNIT APT"] = { "i_up", "Beli ruangan apartemen otomatis" },
        PERUMAHAN = { "i_auto", "Kas, tur, tawar rumah, surat" },
        GALON = { "i_auto", "Antar galon ke kamar" },
        ["NAIK USAHA"] = { "i_up", "Naikkan tingkat usaha, termurah dulu" },
        ["KARYAWAN USAHA"] = { "i_auto", "Nyalakan karyawan usaha" },
        ["BANTUAN TEMAN"] = { "i_auto", "Izinkan teman membantu usaha" },
        ["UPGRADE APT"] = { "i_up", "Naikkan tingkat unit apartemen" },
        ["UNIT HARIAN"] = { "i_auto", "Jadikan sampai 40% unit harian" },
        ["LAHAN FASILITAS"] = { "i_up", "Lahan, blok, dan fasilitas" },
        ["LAYANI USAHA"] = { "i_auto", "Layani pelanggan, nilai penuh" },
        ["CEK RUMAH"] = { "i_auto", "Periksa bangunan dan perbaiki" },
        CERITA = { "i_auto", "Jalankan bab cerita penghuni" },
        ["TAMATKAN CERITA"] = { "i_auto", "Boleh pilih akhir cerita" },
        ["AKHIR KEDUA"] = { "i_auto", "Mati = pilihan pertama" },
        MES = { "i_up", "Perbesar mes kalau penuh" },
        ["RUMAH PRIBADI"] = { "i_up", "Bangun dan naikkan rumah sendiri" },
        ["BANTU TETANGGA"] = { "i_auto", "Kerja di usaha pemain lain" },
        ["Datangi lokasi"] = { "i_auto", "Pindah ke titiknya sebelum aksi" },
        ["Rumah dikontrak"] = { "i_up", "Mati = rumahnya dijual" } }
    local function switch(c, key)
        local s = SUB[key]
        toggle(srow(c, s[1], key, s[2]), key)
    end
    -- segmented control, sliding accent pill
    local function seg(c, options, get, set, captions)
        local root = round(box(c, 44), 12)
        outline(root)
        local n, buttons = #options, {}
        local pill = round(new("Frame", root, { Size = UDim2.new(1 / n, -6, 1, -8) }))
        local function show(t)
            local at = table.find(options, get()) or 1
            pill.BackgroundColor3 = C.on
            tween(pill, t, { Position = UDim2.new((at - 1) / n, 3, 0, 4) })
            for i, b in ipairs(buttons) do b.TextColor3 = i == at and C.ink or C.dim end
        end
        for i, option in ipairs(options) do
            buttons[i] = button(root, { Text = option, BackgroundTransparency = 1, ZIndex = 2, TextSize = 13,
                Position = UDim2.new((i - 1) / n, 3, 0, 4), Size = UDim2.new(1 / n, -6, 1, -8) },
                function() set(option) show(0.4) end)
        end
        paint(function() show(0) end)
        return buttons
    end
    local function input(parent, key, unit, fallback)
        local holder = round(new("Frame", parent, { BackgroundColor3 = C.row }))
        local b = new("TextBox", holder, { BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 0),
            Size = UDim2.new(1, -60, 1, 0), ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left,
            TextSize = 16 })
        local function shown(v)
            if key ~= "Setelah" then return tostring(v) end
            local d, h, m, out = math.floor(v / 1440), math.floor(v % 1440 / 60), v % 60, {}
            if d > 0 then table.insert(out, d .. " hari") end
            if h > 0 then table.insert(out, h .. " jam") end
            if m > 0 or v == 0 then table.insert(out, m .. " menit") end
            return table.concat(out, " ")
        end
        if key == "Setelah" then unit = "" end
        b.Text = shown(UI.get(key, fallback))
        b.Focused:Connect(function() b.Text = tostring(UI.get(key, fallback)) end)
        label(holder, unit, 13, C.dim, { Position = UDim2.new(1, -50, 0, 0), Size = UDim2.new(0, 40, 1, 0),
            TextXAlignment = Enum.TextXAlignment.Right })
        b.FocusLost:Connect(function()
            local v = math.max(0, math.floor(tonumber(b.Text) or UI.get(key, fallback)))
            UI.set(key, v)
            b.Text = shown(v)
        end)
        watch(key, function(v) b.Text = shown(v) end)
        return holder
    end
    local function fields(c, list)
        local grid = box(c)
        new("UIGridLayout", grid, { CellSize = UDim2.new(0.5, -4, 0, 64), CellPadding = UDim2.fromOffset(8, 8),
            SortOrder = Enum.SortOrder.LayoutOrder })
        for _, f in ipairs(list) do
            local cell = box(grid, 64)
            label(cell, f[1], 13, C.dim, { Size = UDim2.new(1, 0, 0, 16) })
            local h = input(cell, f[1], f[2], f[3])
            h.Position, h.Size = UDim2.fromOffset(0, 20), UDim2.new(1, 0, 0, 44)
        end
    end
    local function popup(anchor, options, current, pick)
        local cover = new("TextButton", screen, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 50 })
        local height = #options * 46 + 6
        local y = anchor.AbsolutePosition.Y + anchor.AbsoluteSize.Y + 6
        if y + height > screen.AbsoluteSize.Y then y = anchor.AbsolutePosition.Y - height - 6 end
        local width = math.max(anchor.AbsoluteSize.X, 200)
        local x = math.max(8, math.min(anchor.AbsolutePosition.X, screen.AbsoluteSize.X - width - 8))
        local menu = round(new("Frame", cover, { Position = UDim2.fromOffset(x, y - 8),
            Size = UDim2.fromOffset(width, height), BackgroundColor3 = C.card, ZIndex = 51 }), 12)
        outline(menu)
        pad(menu, 4, 4)
        stack(menu, 2)
        tween(menu, 0.3, { Position = UDim2.fromOffset(x, y) })
        for i, option in ipairs(options) do
            local row = button(menu, { Size = UDim2.new(1, 0, 0, 44), LayoutOrder = i, BackgroundColor3 = C.row,
                BackgroundTransparency = option == current and 0 or 1 }, function() cover:Destroy() pick(option) end)
            icon(row, "p_" .. option, 18, C.text, { Position = UDim2.fromOffset(8, 13) })
            label(row, option, 14, C.text, { Position = UDim2.fromOffset(34, 0), Size = UDim2.new(1, -62, 1, 0) })
            if option == current then
                icon(row, "pilih", 18, C.on, { Position = UDim2.new(1, -26, 0, 13) })
            end
        end
        cover.Activated:Connect(function() cover:Destroy() end)
    end
    local function dropdown(parent, options, key, fallback)
        local b
        b = button(parent, { BackgroundColor3 = C.row }, function()
            popup(b, options, UI.get(key, fallback), function(v) UI.set(key, v) end)
        end)
        local text = label(b, "", 14, C.text, { Position = UDim2.fromOffset(34, 0), Size = UDim2.new(1, -56, 1, 0) })
        icon(b, "turun", 16, C.dim, { Position = UDim2.new(1, -22, 0.5, -8) })
        local glyph
        local function show(v)
            text.Text = v
            if glyph then glyph:Destroy() end
            glyph = icon(b, "p_" .. v, 18, C.text, { Position = UDim2.new(0, 10, 0.5, -9) })
        end
        show(UI.get(key, fallback))
        watch(key, show)
        return b
    end
    local function note(c, text)
        counter += 1
        local l = round(new("TextLabel", c, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundColor3 = C.row, LayoutOrder = counter, TextWrapped = true, TextSize = 13, Text = text,
            TextXAlignment = Enum.TextXAlignment.Left }))
        pad(l, 12, 8)
        return l
    end
    function UI.console(parent, title, height)
        local c = card(parent)
        head(c, title)
        counter += 1
        local root = round(new("ScrollingFrame", c, { Size = UDim2.new(1, 0, 0, height), BackgroundColor3 = C.row,
            LayoutOrder = counter, ScrollBarThickness = 0, CanvasSize = UDim2.new(),
            AutomaticCanvasSize = Enum.AutomaticSize.Y }), 10)
        pad(root, 10, 8)
        stack(root, 4)
        local rows, count = {}, 0
        return { card = c, log = function(message)
            count += 1
            table.insert(rows, new("TextLabel", root, { BackgroundTransparency = 1, LayoutOrder = count,
                Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true,
                TextSize = 12, TextColor3 = C.dim, TextXAlignment = Enum.TextXAlignment.Left, Text = message }))
            if #rows > 80 then table.remove(rows, 1):Destroy() end
            root.CanvasPosition = Vector2.new(0, 1e6)
        end }
    end
    local function rupiah(n)
        n = math.floor(tonumber(n) or 0)
        if n >= 1000000 then return (string.gsub(string.format("Rp%.1fjt", n / 1000000), "%.0jt", "jt")) end
        return "Rp" .. math.floor(n / 1000) .. "rb"
    end
    local function entry(parent, ic, title, sub, right)
        local r = box(parent, 48)
        icon(r, ic, 20, C.dim, { Position = UDim2.fromOffset(0, 14) })
        label(r, title, 14, C.text, { Position = UDim2.fromOffset(32, 7), Size = UDim2.new(1, -88, 0, 17),
            Font = Enum.Font.BuilderSansBold })
        label(r, sub, 13, C.dim, { Position = UDim2.fromOffset(32, 25), Size = UDim2.new(1, -88, 0, 16) })
        if right then
            label(r, right, 13, C.dim, { Position = UDim2.new(1, -52, 0, 0), Size = UDim2.new(0, 52, 1, 0),
                TextXAlignment = Enum.TextXAlignment.Right })
        end
        return r
    end
    local function now_card(parent, signature, read, ic)
        local c = card(parent)
        local running = {}
        live(c, signature, function(root)
            local title, sub, busy = read()
            local top = box(root, 80)
            icon(top, ic, 20, C.dim, { Position = UDim2.fromOffset(0, 17) })
            label(top, title, 28, C.text, { Position = UDim2.fromOffset(32, 0), Size = UDim2.new(1, -32, 0, 34),
                Font = Enum.Font.BuilderSansBold })
            label(top, sub, 13, C.dim, { Position = UDim2.fromOffset(32, 35), Size = UDim2.new(1, -32, 0, 18) })
            local track = round(box(root, 4, { BackgroundTransparency = 0, BackgroundColor3 = C.field, ClipsDescendants = true }), 2)
            if busy then
                local bar = new("Frame", track, { Size = UDim2.fromScale(0.35, 1), BackgroundColor3 = C.on,
                    Position = UDim2.fromScale(-0.35, 0) })
                tweens:Create(bar, TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1),
                    { Position = UDim2.fromScale(1, 0) }):Play()
            end
        end)
        return c, running
    end
    local function ratio_bar(parent, parts)
        local bar = box(parent, 12)
        local total = 0
        for _, p in ipairs(parts) do total += p[1] end
        local x = 0
        for _, p in ipairs(parts) do
            if total > 0 and p[1] > 0 then
                round(new("Frame", bar, { Position = UDim2.new(x / total, 0, 0, 0),
                    Size = UDim2.new(p[1] / total, -4, 1, 0), BackgroundColor3 = p[2] }), 4)
                x += p[1]
            end
        end
    end
    -- reorderable list: drag the number badge, or use the arrows
    local function reorder(parent, key, read, on_job)
        local open, page = nil, nil
        local version = 0
        local function move(from, to)
            local list = read()
            to = math.clamp(to, 1, #list)
            table.insert(list, to, table.remove(list, from))
            UI.set(key, list)
        end
        live(parent, function() return table.concat(read(), ",") .. tostring(open) .. version end, function(root)
            page = root:FindFirstAncestorOfClass("ScrollingFrame")
            for i, name in ipairs(read()) do
                local shown = on_job and open == name
                local item = round(box(root, shown and 152 or 56, { BackgroundTransparency = shown and 0 or 1,
                    BackgroundColor3 = C.row }), 12)
                local badge = round(new("TextButton", item, { Position = UDim2.fromOffset(4, 12),
                    Size = UDim2.fromOffset(32, 32), BackgroundColor3 = C.field, Text = tostring(i) }), 16)
                tile(item, name, 44, 8)
                local right = on_job and 150 or 176
                local title = new("TextButton", item, { BackgroundTransparency = 1, Position = UDim2.fromOffset(94, 9),
                    Size = UDim2.new(1, -right, 0, 19), Text = name, TextSize = 15, Font = Enum.Font.BuilderSansBold,
                    TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
                label(item, DESC[name], 13, C.dim, { Position = UDim2.fromOffset(94, 29), Size = UDim2.new(1, -right, 0, 17) })
                if on_job then
                    local function expand()
                        open = open ~= name and name or nil
                        task.defer(refresh)
                    end
                    title.Activated:Connect(expand)
                    local chevron = button(item, { Position = UDim2.new(1, -84, 0, 12), Size = UDim2.fromOffset(28, 32),
                        BackgroundTransparency = 1 }, expand)
                    icon(chevron, shown and "naik" or "turun", 16, C.dim, { Position = UDim2.fromOffset(6, 8) })
                    local holder = new("Frame", item, { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 0),
                        Size = UDim2.new(1, -4, 0, 56) })
                    local v = UI.get("Aktif " .. name) == true
                    local pill = round(new("TextButton", holder, { AnchorPoint = Vector2.new(1, 0.5),
                        Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(44, 26),
                        BackgroundColor3 = v and C.on or C.field }), 13)
                    round(new("Frame", pill, { Size = UDim2.fromOffset(20, 20), Position = UDim2.fromOffset(v and 21 or 3, 3),
                        BackgroundColor3 = v and C.ink or C.dim }), 10)
                    pill.Activated:Connect(function()
                        UI.set("Aktif " .. name, not v)
                        version += 1
                        task.defer(refresh)
                    end)
                end
                if shown then
                    for n, f in ipairs({ { "Jeda", "dtk", 0 }, { "Coba ulang", "kali", 3 } }) do
                        local x = UDim2.new((n - 1) * 0.5, 8, 0, 60)
                        label(item, f[1], 12, C.dim, { Position = x, Size = UDim2.new(0.5, -12, 0, 14) })
                        local h = input(item, f[1] .. " " .. name, f[2], f[3])
                        h.BackgroundColor3 = C.field
                        h.Position, h.Size = x + UDim2.fromOffset(0, 16), UDim2.new(0.5, -12, 0, 32)
                    end
                end
                if not on_job or shown then
                    for n, dir in ipairs({ { "naik", -1 }, { "turun", 1 } }) do
                        local b = button(item, { BackgroundColor3 = C.field,
                            Position = shown and UDim2.new((n - 1) * 0.5, 8, 0, 114) or UDim2.new(1, n == 1 and -76 or -36, 0, 10),
                            Size = shown and UDim2.new(0.5, -12, 0, 32) or UDim2.fromOffset(36, 36) }, function()
                            move(i, i + dir[2])
                            task.defer(refresh)
                        end)
                        icon(b, dir[1], 16, C.text, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
                    end
                end
                draggable(badge, function()
                    if page then page.ScrollingEnabled = false end
                    item.ZIndex = 5
                    return item.AbsoluteSize.Y
                end, function(_, d)
                    item.BackgroundTransparency = 0
                    local factor = item.AbsoluteSize.Y / item.Size.Y.Offset
                    badge.Position = UDim2.fromOffset(4, 12 + d.Y / factor)
                end, function(height, d)
                    if page then page.ScrollingEnabled = true end
                    move(i, i + math.floor(d.Y / (height + 4) + 0.5))
                    version += 1
                    task.defer(refresh)
                end)
            end
        end)
    end

    -- ---------------------------------------------------------------- pages
    local function beranda(page)
        local stats = state.stats
        local flow = "Duit masuk"
        local money = card(page)
        seg(money, { "Duit masuk", "Duit keluar" }, function() return flow end, function(v) flow = v end)
        local function parts()
            if flow == "Duit masuk" then
                local party = stats.party or 0
                return { { "Tagih sewa", math.max(0, (stats.income or 0) - party), C.on }, { "Pesta", party, C.dim } }
            end
            local s = state.spent
            return { { "Kamar", (s.Kamar or 0), C.on }, { "Lantai", s.Lantai or 0, C.dim }, { "Staf", s.Staf or 0, C.off },
                { "Lainnya", s.Lainnya or 0, C.field } }
        end
        live(money, function()
            local t = flow
            for _, p in ipairs(parts()) do t ..= ":" .. p[2] end
            return t
        end, function(root)
            local total, bars = 0, {}
            for _, p in ipairs(parts()) do total += p[2] table.insert(bars, { p[2], p[3] }) end
            label(box(root, 32), rupiah(total), 28, C.text, { Size = UDim2.fromScale(1, 1), Font = Enum.Font.BuilderSansBold })
            ratio_bar(root, bars)
            for _, p in ipairs(parts()) do
                local r = box(root, 24)
                round(new("Frame", r, { Position = UDim2.fromOffset(0, 8), Size = UDim2.fromOffset(8, 8),
                    BackgroundColor3 = p[3] }), 4)
                label(r, p[1], 14, C.text, { Position = UDim2.fromOffset(16, 0), Size = UDim2.new(0.6, -16, 1, 0) })
                label(r, rupiah(p[2]), 14, C.text, { Position = UDim2.fromScale(0.6, 0), Size = UDim2.fromScale(0.4, 1),
                    TextXAlignment = Enum.TextXAlignment.Right, Font = Enum.Font.BuilderSansBold })
            end
        end)
        local function per_hour()
            return (stats.income or 0) / (math.max(os.clock() - (stats.since or os.clock()), 60) / 3600)
        end
        local function filled()
            local used, all = 0, 0
            for _, room in pairs(state.rooms) do
                all += 1
                if room.Tenant then used += 1 end
            end
            return used, all
        end
        local pair = box(page, 104)
        for n, spec in ipairs({
            { "Per jam", "i_up", function() return rupiah(per_hour()) end },
            { "Kamar keisi", "Kamar", function() local a, b = filled() return a .. " / " .. b end } }) do
            local c = round(new("Frame", pair, { Position = UDim2.new((n - 1) * 0.5, n == 2 and 6 or 0, 0, 0),
                Size = UDim2.new(0.5, -6, 1, 0), BackgroundColor3 = C.card }), 12)
            outline(c)
            icon(c, spec[2], 20, C.text, { Position = UDim2.fromOffset(16, 16) })
            label(c, spec[1], 13, C.dim, { Position = UDim2.fromOffset(16, 46), Size = UDim2.new(1, -24, 0, 16) })
            local holder = new("Frame", c, { BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 64),
                Size = UDim2.new(1, -24, 0, 30) })
            live(holder, spec[3], function(root)
                label(box(root, 30), spec[3](), 24, C.text, { Size = UDim2.fromScale(1, 1), Font = Enum.Font.BuilderSansBold })
            end)
        end
        local main = card(page)
        for _, key in ipairs({ "AUTO", "UPGRADE", "Turbo", "Anti AFK" }) do switch(main, key) end
        UI.autoLabel = note(main, "AUTO: OFF")
        local stop = card(page)
        toggle(srow(stop, "i_stop", "Berhenti otomatis", "Script berhenti sesuai batas"), "Berhenti otomatis")
        local more = box(stop)
        stack(more, 4)
        fields(more, { { "Setelah", "menit", 0 }, { "Duit mencapai", "jt", 0 } })
        switch(more, "Stop kalau verdict salah")
        more.Visible = UI.get("Berhenti otomatis") == true
        watch("Berhenti otomatis", function(v) more.Visible = v end)
    end

    local function kerjaan(page)
        local c = card(page)
        head(c, "Kerjaan", "Urut dari yang didahulukan. Ketuk buat atur.")
        reorder(c, "order", UI.jobOrder, true)
    end

    local function repair(page)
        local scrolled = Vector2.zero
        now_card(page, function() return tostring(state.current) end, function()
            if state.current then return "Kamar " .. state.current, "Lagi diperbaiki…", true end
            return "Santai", "Nggak ada yang dikerjain", false
        end, "wifi")
        local queue = card(page)
        live(queue, function() return table.concat(state.queue, ",") end, function(root)
            local total = #state.queue
            head(root, "Antrean", total > 0 and (total .. " kamar nunggu diperbaiki") or "Nggak ada yang nunggu", "antre")
            if total == 0 then return end
            box(root, 4)
            counter += 1
            local list = new("ScrollingFrame", root, { BackgroundTransparency = 1, LayoutOrder = counter,
                Size = UDim2.new(1, 0, 0, math.min(total, 4.5) * 58 - 6), CanvasSize = UDim2.fromOffset(0, total * 58 - 6),
                ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 3, ScrollBarImageColor3 = C.off })
            stack(list, 6)
            list.CanvasPosition = scrolled
            list:GetPropertyChangedSignal("CanvasPosition"):Connect(function() scrolled = list.CanvasPosition end)
            for i, n in ipairs(state.queue) do
                local first = i == 1
                local row = round(box(list, 52, { BackgroundTransparency = 0, BackgroundColor3 = C.row,
                    Size = UDim2.new(1, -10, 0, 52) }), 12)
                round(label(row, tostring(i), 13, first and C.ink or C.dim, { BackgroundTransparency = 0,
                    BackgroundColor3 = first and C.on or C.field, Position = UDim2.fromOffset(10, 11),
                    Size = UDim2.fromOffset(30, 30), TextXAlignment = Enum.TextXAlignment.Center,
                    Font = Enum.Font.BuilderSansBold }), 15)
                label(row, "Kamar " .. n, 15, C.text, { Position = UDim2.fromOffset(52, 0),
                    Size = UDim2.new(1, -160, 1, 0), Font = Enum.Font.BuilderSansBold })
                if first then
                    label(row, "Berikutnya", 13, C.dim, { Position = UDim2.new(1, -112, 0, 0),
                        Size = UDim2.new(0, 100, 1, 0), TextXAlignment = Enum.TextXAlignment.Right })
                else
                    local b = button(row, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0),
                        Size = UDim2.fromOffset(40, 36), BackgroundColor3 = C.field }, function()
                        local at = table.find(state.pins, n)
                        if at then table.remove(state.pins, at) end
                        table.insert(state.pins, 1, n)
                        table.remove(state.queue, i)
                        table.insert(state.queue, 1, n)
                    end)
                    icon(b, "naik", 16, C.text, { Position = UDim2.fromOffset(12, 10) })
                end
            end
        end)
        local done = card(page)
        live(done, function() return #state.done .. (state.done[1] and state.done[1][2] .. state.done[1][1] or "") end,
            function(root)
                head(root, "Selesai", "Kamar yang udah beres", "beres")
                for i = 1, math.min(#state.done, 15) do
                    entry(root, "cek", "Kamar " .. state.done[i][1], "Sukses", state.done[i][2])
                end
            end)
    end

    local function calon(page)
        now_card(page, function() return tostring(state.applicant) .. tostring(state.decision ~= nil) end, function()
            if state.applicant then
                return state.applicant, state.decision and "Nunggu keputusan kamu" or "Lagi dicek…", not state.decision
            end
            return "Kosong", "Antrean kosong", false
        end, "cek")
        local verdict_card = card(page)
        UI.verdict = new("TextLabel", nil, {})
        verdict_card.Visible = false
        live(verdict_card, function() return tostring(state.decision) end, function(root)
            verdict_card.Visible = state.decision ~= nil
            if not state.decision then return end
            local r = box(root, 40)
            for n, spec in ipairs({ { "Terima", true }, { "Tolak", false } }) do
                button(r, { Position = UDim2.new((n - 1) * 0.5, n == 2 and 4 or 0, 0, 0), Size = UDim2.new(0.5, -4, 1, 0),
                    Text = spec[1], BackgroundColor3 = spec[2] and C.on or C.bad, TextColor3 = C.ink }, function()
                    if state.decision then state.decision.answer = spec[2] end
                end)
            end
        end)
        local tab = "Lolos"
        local history = card(page)
        head(history, "Hasil cek", "Calon yang udah diperiksa", "riwayat")
        seg(history, { "Lolos", "Ditolak" }, function() return tab end, function(v) tab = v end)
        live(history, function()
            local list = tab == "Lolos" and state.passed or state.refused
            return tab .. #list .. (list[1] and list[1][1] .. list[1][3] or "")
        end, function(root)
            local list = tab == "Lolos" and state.passed or state.refused
            if #list == 0 then label(box(root, 32), "Belum ada", 13, C.dim, { Size = UDim2.fromScale(1, 1) }) end
            for i = 1, math.min(#list, 20) do entry(root, tab == "Lolos" and "lolos" or "tolak", list[i][1], list[i][2], list[i][3]) end
        end)
        local rules = card(page)
        head(rules, "Aturan", "Cara calon diterima", "aturan")
        seg(rules, { "Otomatis", "Tanya dulu", "Manual" }, function() return UI.get("Mode") end,
            function(v) UI.set("Mode", v) end)
        local explain = { Otomatis = "Diputusin langsung sama script", ["Tanya dulu"] = "Minta persetujuan kamu dulu",
            Manual = "Kamu yang putusin sendiri" }
        local ket = label(box(rules, 20), explain[UI.get("Mode")], 13, C.dim, { Size = UDim2.fromScale(1, 1) })
        watch("Mode", function(v) ket.Text = explain[v] end)
        for _, key in ipairs({ "Tanya cerita", "Tahan kalau ada kamar rusak", "Notif kalau ditolak" }) do switch(rules, key) end
    end

    local function upgrade(page)
        local top = card(page)
        switch(top, "UPGRADE")
        switch(top, "RUMAH")
        switch(top, "Rumah dikontrak")
        switch(top, "USAHA")
        for _, key in ipairs({ "APARTEMEN", "UNIT APT", "PERUMAHAN", "GALON",
            "NAIK USAHA", "KARYAWAN USAHA", "BANTUAN TEMAN", "UPGRADE APT", "UNIT HARIAN", "LAHAN FASILITAS",
            "LAYANI USAHA", "CEK RUMAH", "CERITA", "TAMATKAN CERITA", "AKHIR KEDUA", "MES", "RUMAH PRIBADI", "BANTU TETANGGA",
            "Datangi lokasi" }) do switch(top, key) end
        local deal = card(page)
        head(deal, "Tawaran rumah", "Otomatis = Bonus 2%, teman lama selalu harga tetap")
        seg(deal, { "Otomatis", "Tetap", "Bonus 2%", "Turun 5%" }, function() return UI.get("Tawaran") end,
            function(v) UI.set("Tawaran", v) end)
        local function text_(parent, caption, first, size, height)
            label(parent, caption, 12, C.dim, { Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -28, 0, 16) })
            return label(parent, first, size, C.text, { Position = UDim2.fromOffset(14, 30),
                Size = UDim2.new(1, -28, 0, height), Font = Enum.Font.BuilderSansBold })
        end
        local now = round(box(top, 78, { BackgroundTransparency = 0, BackgroundColor3 = C.row }), 12)
        UI.upgradeStatus = text_(now, "Sekarang", "Mati, nyalain buat mulai", 17, 38)
        UI.upgradeStatus.TextWrapped = true
        local pair = box(top, 72)
        local function half_(n, caption)
            local f = round(new("Frame", pair, { Position = UDim2.new((n - 1) * 0.5, n == 2 and 4 or 0, 0, 0),
                Size = UDim2.new(0.5, -4, 1, 0), BackgroundColor3 = C.row }), 12)
            return text_(f, caption, "-", 22, 28)
        end
        UI.incomeLabel = half_(1, "Pemasukan per bulan")
        UI.filledLabel = half_(2, "Kamar terisi")
        local hire_ = round(box(top, 44, { BackgroundTransparency = 0, BackgroundColor3 = C.row }), 12)
        label(hire_, "Rekrut staf", 13, C.dim, { Position = UDim2.fromOffset(14, 0), Size = UDim2.new(0.4, 0, 1, 0) })
        UI.staffLabel = label(hire_, "-", 13, C.text, { Position = UDim2.fromScale(0.4, 0),
            Size = UDim2.new(0.6, -14, 1, 0), TextXAlignment = Enum.TextXAlignment.Right })
        local tabs_ = card(page)
        local views = {}
        local current = "Duit"
        seg(tabs_, { "Duit", "Urutan", "Barang", "Lahan" }, function() return current end, function(v)
            current = v
            for name, view in pairs(views) do view.Visible = name == v end
        end)
        for _, name in ipairs({ "Duit", "Urutan", "Barang", "Lahan" }) do
            views[name] = box(page, nil, { Visible = name == "Duit" })
            stack(views[name], 12)
        end
        local money = card(views.Duit)
        head(money, "Rem belanja", "Batas duit yang boleh dipakai script (0 = tanpa batas)")
        fields(money, { { "Sisain", "jt", 5 }, { "Batas belanja sesi", "jt", 0 }, { "Harga maksimal per beli", "jt", 0 },
            { "Balik modal paling lama", "bulan", 0 } })
        local order = card(views.Urutan)
        head(order, "Urutan beli", "Dipakai cuma kalau untungnya sama")
        reorder(order, "buy", UI.buyOrder, false)
        local kinds = card(views.Urutan)
        for _, key in ipairs({ "Lantai", "Kamar", "Fasilitas", "Taman dulu", "Beli lahan" }) do switch(kinds, key) end
        local stuff = card(views.Barang)
        head(stuff, "Barang kamar", "Ketuk angka buat ganti level mentok")
        for _, item in ipairs(ITEMS) do
            local r = srow(stuff, item, item, " ", 100)
            local sub
            for _, child in ipairs(r:GetChildren()) do
                if child:IsA("TextLabel") and child.Text == " " then sub = child end
            end
            local bridge = new("Frame", r, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -36, 0.5, 0),
                Size = UDim2.fromOffset(12, 18) })
            local level = button(r, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -40, 0.5, 0),
                Size = UDim2.fromOffset(34, 34), TextColor3 = C.ink, Font = Enum.Font.BuilderSansBold }, function()
                UI.set("max " .. item, UI.get("max " .. item) % 3 + 1)
            end)
            round(level, 17)
            local function show()
                local on, lv = UI.get("beli " .. item) == true, tostring(UI.get("max " .. item))
                level.Text, level.BackgroundColor3, bridge.BackgroundColor3 = lv, C.on, C.on
                level.Visible, bridge.Visible = on, on
                if sub then sub.Text = on and "Sampai level " .. lv or "Nggak dibeli" end
            end
            watch("max " .. item, show)
            watch("beli " .. item, show)
            paint(show)
            toggle(r, "beli " .. item)
        end
        local lots = card(views.Lahan)
        head(lots, "Lahan", "Isi yang boleh dibangun per lahan")
        for n = 1, 4 do
            local r = box(lots, 44)
            label(r, "Lahan " .. n, 14, C.text, { Size = UDim2.new(0.4, 0, 1, 0) })
            local d = dropdown(r, { "Semua", "Kamar saja", "Fasilitas saja", "Jangan disentuh" }, "Lahan " .. n, "Semua")
            d.Position, d.Size = UDim2.fromScale(0.4, 0), UDim2.fromScale(0.6, 1)
        end
        local staff = card(views.Lahan)
        head(staff, "Staf", "Rekrut sampai sekian persen dari uang")
        seg(staff, { "Off", "3%", "5%" }, function() return UI.get("Rekrut sampai") end,
            function(v) UI.set("Rekrut sampai", v) end)
        fields(staff, { { "Batas gaji", "jt", 0 } })
        local history, total_ = {}, 0
        local why_ = card(page)
        head(why_, "Alasan", "3 kandidat teratas", "i_log")
        UI.whyLabel = label(box(why_, 110), "Nyalain upgrade dulu", 12, C.text, { Size = UDim2.fromScale(1, 1),
            TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
        local logs = card(page)
        head(logs, "Riwayat upgrade", "8 aktivitas terakhir", "i_log")
        live(logs, function() return tostring(total_) end, function(root)
            if #history == 0 then label(box(root, 32), "Belum ada upgrade", 13, C.dim, { Size = UDim2.fromScale(1, 1) }) end
            for _, item in ipairs(history) do
                local r = round(box(root, nil, { BackgroundTransparency = 0, BackgroundColor3 = C.row }), 10)
                pad(r, 12, 10) stack(r, 2)
                for n, text in ipairs({ item[2], item[1] }) do
                    new("TextLabel", r, { BackgroundTransparency = 1, LayoutOrder = n, Text = text,
                        Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true,
                        TextSize = n == 1 and 13 or 11, TextColor3 = n == 1 and C.text or C.dim,
                        TextXAlignment = Enum.TextXAlignment.Left })
                end
            end
        end)
        UI.upgradeLog = { log = function(message)
            UI.trace(message)
            total_ += 1
            local at, body_ = message:match("^(%d+:%d+:%d+) (.*)$")
            local text = body_ or message
            if text:find("^LAHAN KEBACA") then return end
            text = text:gsub(" |.*$", ""):gsub("^PILIH", "Beli"):gsub("^HASIL", "Hasil"):gsub("^TARGET", "Target")
                :gsub("^REKRUT DITOLAK", "Rekrut ditolak:"):gsub("^REKRUT", "Rekrut")
                :gsub("^FASILITAS OK", "Fasilitas dibeli:"):gsub("^DITOLAK", "Ditolak:")
                :gsub(" k(%d+)", " kamar %1"):gsub("lv(%d+)>(%d+)", "level %1 ke %2")
            table.insert(history, 1, { at or "", text })
            history[9] = nil
        end }
    end

    local function catatan(page)
        local tools = card(page)
        local row = box(tools, 40)
        local copy_button
        copy_button = button(row, { Size = UDim2.new(0.65, -4, 1, 0), BackgroundColor3 = C.row,
            Text = "Salin log detail" }, function() copy_button.Text = UI.traceCopy() end)
        button(row, { Position = UDim2.new(0.65, 4, 0, 0), Size = UDim2.new(0.35, -4, 1, 0), BackgroundColor3 = C.row,
            Text = "Hapus log" }, function() UI.traceClear() copy_button.Text = "Salin log detail" end)
        local box_ = card(page)
        local text = new("TextLabel", box_, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, TextSize = 13, TextColor3 = C.text,
            TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top })
        local function show()
            text.Text = #UI.featureLines > 0 and table.concat(UI.featureLines, "\n") or "Belum ada aktivitas"
        end
        UI.featureShow = show
        show()
    end

    local function kondisi(page)
        local NAMES = { a = "Aman", x = "Rusak", d = "Nunggak", k = "Kosong" }
        local filter, chosen = "Semua", nil
        local function status(room)
            if not room.Tenant then return "k" end
            if room.Tenant.Broken then return "x" end
            if room.Tenant.Due then return "d" end
            return "a"
        end
        local function colors() return { a = C.on, x = C.bad, d = C.due, k = C.off } end
        local function ids()
            local list = {}
            for id in pairs(state.rooms) do table.insert(list, id) end
            table.sort(list)
            return list
        end
        local function signature()
            local t = filter .. tostring(chosen)
            for _, id in ipairs(ids()) do t ..= id .. status(state.rooms[id]) end
            return t
        end
        local summary = card(page)
        live(summary, signature, function(root)
            local count = { a = 0, x = 0, d = 0, k = 0 }
            local all = ids()
            for _, id in ipairs(all) do local s = status(state.rooms[id]) count[s] += 1 end
            head(root, (count.x + count.d) .. " kamar", "Perlu diurus dari " .. #all .. " kamar")
            local bars = {}
            for _, s in ipairs({ "a", "x", "d", "k" }) do table.insert(bars, { count[s], colors()[s] }) end
            ratio_bar(root, bars)
            local legend = box(root, 20)
            for n, s in ipairs({ "a", "x", "d", "k" }) do
                round(new("Frame", legend, { Position = UDim2.new((n - 1) / 4, 0, 0, 6), Size = UDim2.fromOffset(8, 8),
                    BackgroundColor3 = colors()[s] }), 4)
                label(legend, NAMES[s] .. " " .. count[s], 13, C.text,
                    { Position = UDim2.new((n - 1) / 4, 14, 0, 0), Size = UDim2.new(0.25, -14, 1, 0) })
            end
        end)
        local map = card(page)
        head(map, "Peta kamar", "Tap kamar buat aksi", "i_view")
        seg(map, { "Semua", "Aman", "Rusak", "Nunggak", "Kosong" }, function() return filter end,
            function(v) filter = v end)
        live(map, signature, function(root)
            local grid = box(root)
            new("UIGridLayout", grid, { CellSize = UDim2.new(1 / 6, -6, 0, 42), CellPadding = UDim2.fromOffset(6, 6),
                SortOrder = Enum.SortOrder.LayoutOrder })
            local fill = { a = C.row, x = Color3.fromRGB(58, 26, 25), d = Color3.fromRGB(53, 45, 18), k = C.card }
            local ink = { a = C.text, x = C.bad, d = C.due, k = C.dim }
            for i, id in ipairs(ids()) do
                local s = status(state.rooms[id])
                local dimmed = filter ~= "Semua" and NAMES[s] ~= filter
                local b = button(grid, { Text = tostring(id), LayoutOrder = i,
                    BackgroundColor3 = chosen == id and C.on or fill[s], TextColor3 = chosen == id and C.ink or ink[s],
                    TextTransparency = dimmed and 0.8 or 0, BackgroundTransparency = dimmed and 0.8 or 0 },
                    function() chosen = chosen ~= id and id or nil end)
                if s == "k" then outline(b) end
            end
            if #ids() == 0 then label(box(root, 24), "Data kamar belum kebaca", 13, C.dim, { Size = UDim2.fromScale(1, 1) }) end
        end)
        local action = card(page)
        action.Visible = false
        live(action, function() return signature() .. table.concat(state.pins, ",") end, function(root)
            local room = chosen and state.rooms[chosen]
            action.Visible = room ~= nil
            if not room then return end
            local id, s = chosen, status(room)
            local queued = table.find(state.pins, id) ~= nil
            head(root, "Kamar " .. id, NAMES[s], "Kamar")
            local close = button(root:GetChildren()[#root:GetChildren()], { AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(32, 32), BackgroundColor3 = C.row },
                function() chosen = nil end)
            round(close, 16)
            icon(close, "tutup", 14, C.dim, { Position = UDim2.fromOffset(9, 9) })
            local grid = box(root)
            new("UIGridLayout", grid, { CellSize = UDim2.new(0.5, -4, 0, 96), CellPadding = UDim2.fromOffset(8, 8),
                SortOrder = Enum.SortOrder.LayoutOrder })
            for i, spec in ipairs({
                { queued and "Diantre" or "Perbaiki", queued and "Nunggu giliran" or "Masuk antrean", s == "x" and C.bad, "i_hold", function()
                    if not table.find(state.pins, id) then table.insert(state.pins, id) end
                    refresh()
                end },
                { "Tagih", "Sewa penghuni", s == "d" and C.due, "Tagih", function() state.bills[id] = true end },
                { "Upgrade", "Buka tab Upgrade", false, "i_up", function() UI.open("Upgrade") end } }) do
                local b = button(grid, { LayoutOrder = i, BackgroundColor3 = spec[3] or C.row }, spec[5])
                round(b, 16)
                local ink = spec[3] and C.ink or C.text
                icon(b, spec[4], 20, ink, { Position = UDim2.fromOffset(14, 14) })
                label(b, spec[1], 15, ink, { Position = UDim2.fromOffset(14, 52), Size = UDim2.new(1, -20, 0, 18),
                    Font = Enum.Font.BuilderSansBold })
                label(b, spec[2], 12, ink, { Position = UDim2.fromOffset(14, 72), Size = UDim2.new(1, -20, 0, 14),
                    TextTransparency = 0.3 })
            end
        end)
        UI.log = { log = function(message) UI.trace(message) end }
    end

    local function setelan(page, shutdown)
        local perf = card(page)
        head(perf, "Performa", "Ringankan game", "i_turbo")
        switch(perf, "Mode performa")
        switch(perf, "Matikan render 3D")
        local look = card(page)
        head(look, "Tampilan", "Warna dan posisi", "geser")
        local function recolor(h, s, l)
            C.on = hsl(h, s, l)
            UI.set("hue", { h, s, l })
            for _, f in ipairs(painters.accent) do f() end
        end
        local holder = box(look, 210)
        local dial = new("TextButton", holder, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0),
            Size = UDim2.fromOffset(200, 200), BackgroundTransparency = 1 })
        local ticks = {}
        for i = 0, 59 do
            local angle = math.rad(i * 6)
            ticks[i] = round(new("Frame", dial, { AnchorPoint = Vector2.new(0.5, 0.5), Rotation = i * 6,
                Position = UDim2.fromOffset(100 + math.sin(angle) * 82, 100 - math.cos(angle) * 82),
                BackgroundColor3 = hsl(i * 6, 90, 65) }), 4)
        end
        local core = round(new("TextLabel", dial, { Position = UDim2.fromOffset(46, 46), Size = UDim2.fromOffset(108, 108),
            TextColor3 = C.ink, TextSize = 17, Font = Enum.Font.BuilderSansBold }), 54)
        paint(function()
            local h = UI.get("hue")[1]
            for i = 0, 59 do
                local near = math.max(0, 1 - math.abs((i * 6 - h + 540) % 360 - 180) / 36) ^ 2
                ticks[i].Size = UDim2.fromOffset(5 + 3 * near, 16 + 14 * near)
            end
            core.BackgroundColor3, core.Text = C.on, "#" .. string.upper(C.on:ToHex())
        end)
        local function spin(position)
            local d = position - Vector3.new(dial.AbsolutePosition.X + dial.AbsoluteSize.X / 2,
                dial.AbsolutePosition.Y + dial.AbsoluteSize.Y / 2, 0)
            local h = math.floor(math.deg(math.atan2(d.X, -d.Y)) + 360) % 360
            local old = UI.get("hue")
            recolor(h, old[2] > 0 and old[2] or 90, old[2] > 0 and old[3] or 71)
        end
        draggable(dial, function(i) page.ScrollingEnabled = false spin(i.Position) end,
            function(_, _, position) spin(position) end, function() page.ScrollingEnabled = true end)
        local tones = { { 0, 100 }, { 45, 90 }, { 65, 83 }, { 80, 77 }, { 90, 71 }, { 100, 65 }, { 80, 60 } }
        local strip = box(look, 44)
        local swatches = {}
        local tones_show
        for n, tone in ipairs(tones) do
            local holder_ = new("Frame", strip, { BackgroundTransparency = 1 })
            local b = new("TextButton", holder_, { Size = UDim2.fromScale(1, 1) })
            local corner = new("UICorner", b, { CornerRadius = UDim.new(0, 8) })
            b.Activated:Connect(function() recolor(UI.get("hue")[1], tone[1], tone[2]) tones_show(0.2) end)
            swatches[n] = { frame = holder_, button = b, corner = corner }
        end
        function tones_show(t)
            local now, at = UI.get("hue"), nil
            for n, tone in ipairs(tones) do
                if tone[1] == now[2] and tone[2] == now[3] then at = n end
            end
            local total, x = #tones + (at and 1.6 or 0), 0
            for n, s in ipairs(swatches) do
                local w = (n == at and 2.6 or 1) / total
                tween(s.frame, t, { Position = UDim2.new(x, 2, 0, 0), Size = UDim2.new(w, -4, 1, 0) })
                s.corner.CornerRadius = UDim.new(0, n == at and 22 or 8)
                s.button.BackgroundColor3 = hsl(now[1], tones[n][1], tones[n][2])
                x += w
            end
        end
        paint(function() tones_show(0.2) end)
        switch(look, "Kunci posisi")

        local profile = card(page)
        head(profile, "Profil " .. UI.get("preset", "Normal"), "Profil yang lagi aktif", "orang")
        local heading
        for _, d in ipairs(profile:GetDescendants()) do
            if d:IsA("TextLabel") and d.Text == "Profil " .. UI.get("preset", "Normal") then heading = d end
        end
        watch("preset", function(v) if heading then heading.Text = "Profil " .. v end end)
        local entry_box = new("TextBox", box(profile, 40), { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.row,
            PlaceholderText = "Tempel setelan di sini, lalu Impor", PlaceholderColor3 = C.dim, ClearTextOnFocus = false,
            TextTruncate = Enum.TextTruncate.AtEnd })
        round(entry_box)
        local function apply(data)
            for k, v in pairs(data) do
                if k ~= "AUTO" and k ~= "UPGRADE" and type(v) == type(UI.get(k, v)) then UI.set(k, v) end
            end
            local h = UI.get("hue")
            recolor(h[1], h[2], h[3])
        end
        local function tile_button(parent, ic, title, sub, danger, f)
            local b = button(parent, { BackgroundColor3 = danger and Color3.fromRGB(52, 25, 25) or C.row }, f)
            round(b, 14)
            local ink = danger and Color3.fromRGB(255, 128, 117) or C.text
            icon(b, ic, 20, ink, { Position = UDim2.fromOffset(12, 20) })
            label(b, title, 14, ink, { Position = UDim2.fromOffset(44, 13), Size = UDim2.new(1, -50, 0, 18),
                Font = Enum.Font.BuilderSansBold })
            label(b, sub, 12, ink, { Position = UDim2.fromOffset(44, 32), Size = UDim2.new(1, -50, 0, 16),
                TextTransparency = 0.3 })
            return b
        end
        local duo = box(profile, 60)
        local function action(ic, title, sub, danger, f)
            local b = tile_button(box(profile, 60), ic, title, sub, danger, f)
            b.Size = UDim2.fromScale(1, 1)
        end
        local function half(n, ic, title, sub, f)
            local b = tile_button(duo, ic, title, sub, false, f)
            b.Position, b.Size = UDim2.new((n - 1) * 0.5, n == 2 and 4 or 0, 0, 0), UDim2.new(0.5, -4, 1, 0)
        end
        half(1, "ekspor", "Ekspor", "Salin setelan", function()
            local text = http:JSONEncode(store)
            if setclipboard then setclipboard(text) end
            entry_box.Text = text
        end)
        half(2, "impor", "Impor", "Tempel setelan", function()
            local ok, data = pcall(http.JSONDecode, http, entry_box.Text)
            if ok and type(data) == "table" then apply(data) entry_box.Text = "" else entry_box.Text = "Teksnya rusak" end
        end)
        action("reset", "Reset ke awal", "Semua setelan balik default", false, function()
            local base = {}
            for k in pairs(store) do
                if DEFAULT[k] ~= nil then base[k] = DEFAULT[k]
                elseif type(store[k]) == "number" then base[k] = 0
                elseif type(store[k]) == "boolean" then base[k] = false end
            end
            for _, j in ipairs(JOB_LIST) do base["Jeda " .. j], base["Coba ulang " .. j] = 0, 3 end
            base.order, base.buy = table.clone(JOB_LIST), table.clone(BUY_LIST)
            apply(base)
        end)
        action("mati", "Matikan script", "Semua kerjaan berhenti", true, shutdown)
    end

    -- ---------------------------------------------------------------- window
    function UI.Destroy()
        alive = false
        for _, c in ipairs(connections) do c:Disconnect() end
        table.clear(connections)
        if screen then screen:Destroy() screen = nil end
    end

    function UI.createWindow(shutdown)
        screen = new("ScreenGui", gethui and gethui() or game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui"),
            { Name = "JuraganKostUI", ResetOnSpawn = false, DisplayOrder = 999999,
                ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
        local win = round(new("Frame", screen, { Position = UDim2.fromOffset(60, 12), Size = UDim2.fromOffset(620, 520),
            BackgroundColor3 = C.bg, Active = true }), 16)
        outline(win)
        local scale = new("UIScale", win)
        local function fit()
            local v = screen.AbsoluteSize
            if v.X > 0 then
                scale.Scale = math.clamp(math.min((v.X - 80) / win.Size.X.Offset, (v.Y - 24) / win.Size.Y.Offset), 0.5, 1)
            end
        end
        table.insert(connections, screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
        fit()
        local title = label(win, "Hyclon Hub", 18, C.text, { Position = UDim2.fromOffset(16, 6),
            Size = UDim2.new(1, -70, 0, 34), Font = Enum.Font.BuilderSansBold, Active = true })
        local mini = button(screen, { Position = UDim2.new(0, 8, 0.3, 0), Size = UDim2.fromOffset(44, 44),
            TextColor3 = C.ink, Text = "HH", Font = Enum.Font.BuilderSansBold, Visible = false })
        paint(function() mini.BackgroundColor3 = C.on end)
        button(win, { Position = UDim2.new(1, -48, 0, 8), Size = UDim2.fromOffset(36, 30), BackgroundColor3 = C.row,
            Text = "—" }, function() win.Visible, mini.Visible = false, true end)
        draggable(title, function() return win.Position end, function(s, d)
            if UI.get("Kunci posisi") then return end
            win.Position = s + UDim2.fromOffset(d.X, d.Y)
        end)
        local moved = false
        draggable(mini, function() moved = false return mini.Position end, function(s, d)
            if d.Magnitude > 6 then moved = true mini.Position = s + UDim2.fromOffset(d.X, d.Y) end
        end, function()
            if not moved then mini.Visible, win.Visible = false, true fit() end
        end)

        local search = round(new("TextBox", win, { Position = UDim2.fromOffset(12, 44), Size = UDim2.new(1, -24, 0, 40),
            BackgroundColor3 = C.row, PlaceholderText = "Cari fitur", PlaceholderColor3 = C.dim, ClearTextOnFocus = false,
            TextXAlignment = Enum.TextXAlignment.Left }))
        pad(search, 12, 0)
        local PRESETS = { "Normal", "Hemat", "Gaspol", "Ditinggal AFK" }
        local preset = dropdown(win, PRESETS, "preset", "Normal")
        preset.Position, preset.Size = UDim2.fromOffset(12, 90), UDim2.new(0.4, -12, 0, 40)
        UI.on("preset", function() end)
        watch("preset", function(name)
            local saved = (store.profiles or {})[name]
            if saved then
                for k, v in pairs(saved) do UI.set(k, v) end
            else
                UI.set("Turbo", name == "Gaspol")
                UI.set("Sisain", name == "Hemat" and 50 or name == "Gaspol" and 1 or 5)
                UI.set("Anti AFK", true)
                UI.set("AUTO", true)
                UI.set("UPGRADE", name ~= "Hemat")
            end
        end)
        local save_button
        save_button = button(win, { Position = UDim2.new(0.4, 4, 0, 90), Size = UDim2.new(0.3, -8, 0, 40),
            Text = "Simpan profil", TextColor3 = C.ink, TextSize = 13 }, function()
            local profiles, snapshot = store.profiles or {}, {}
            for k, v in pairs(store) do
                if k ~= "profiles" and k ~= "preset" and k ~= "AUTO" and k ~= "UPGRADE" then snapshot[k] = v end
            end
            profiles[UI.get("preset")] = snapshot
            UI.set("profiles", profiles)
            save_button.Text = "Tersimpan"
            task.delay(1.5, function() save_button.Text = "Simpan profil" end)
        end)
        paint(function() save_button.BackgroundColor3 = C.on end)
        local paused, resume, pause = false, {}, nil
        pause = button(win, { Position = UDim2.new(0.7, 4, 0, 90), Size = UDim2.new(0.3, -16, 0, 40),
            BackgroundColor3 = C.row, Text = "Pause semua", TextSize = 13 }, function()
            paused = not paused
            for _, key in ipairs({ "AUTO", "UPGRADE" }) do
                if paused then
                    resume[key] = UI.get(key) == true
                    if resume[key] then UI.set(key, false) end
                elseif resume[key] then
                    UI.set(key, true)
                end
            end
            pause.Text = paused and "Lanjutkan" or "Pause semua"
            pause.BackgroundColor3, pause.TextColor3 = paused and C.on or C.row, paused and C.ink or C.text
        end)

        local bar = round(new("Frame", win, { Position = UDim2.fromOffset(12, 138), Size = UDim2.new(1, -24, 0, 44),
            BackgroundColor3 = C.card }), 12)
        outline(bar)
        local nav = new("Frame", bar, { BackgroundTransparency = 1, Position = UDim2.fromOffset(4, 4),
            Size = UDim2.new(1, -8, 1, -8) })
        local nav_pill = round(new("Frame", nav, { Size = UDim2.new(1 / 8, -4, 1, 0) }))
        local body = new("Frame", win, { BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 190),
            Size = UDim2.new(1, -24, 1, -202), ClipsDescendants = true })

        local tabs, current = {}, nil
        local function select(name)
            local t = current and 0.4 or 0
            current = name
            for i, tab in ipairs(tabs) do
                local on = tab.name == name
                tab.page.Visible = on
                tab.text.TextColor3 = on and C.ink or C.dim
                tab.tint(on and C.ink or C.dim)
                if on then
                    nav_pill.BackgroundColor3 = C.on
                    tween(nav_pill, t, { Position = UDim2.new((i - 1) / 8, 2, 0, 0) })
                    --, { CanvasPosition = Vector2.new(math.max(0, (i - 2) * 104) * scale.Scale, 0) })
                    tab.page.Position = UDim2.fromOffset(0, 14)
                    tween(tab.page, t, { Position = UDim2.new() })
                end
            end
        end
        UI.open = select
        paint(function() if current then select(current) end end)
        local index = {}
        local pages = { { "Beranda", beranda }, { "Kerjaan", kerjaan }, { "Repair", repair }, { "Calon", calon },
            { "Upgrade", upgrade }, { "Log", catatan }, { "Kondisi", kondisi }, { "Setelan", setelan } }
        for i, spec in ipairs(pages) do
            local name = spec[1]
            local b = new("TextButton", nav, { Position = UDim2.new((i - 1) / 8, 2, 0, 0), Size = UDim2.new(1 / 8, -4, 1, 0),
                BackgroundTransparency = 1, ZIndex = 2 })
            press(b)
            local inner = new("Frame", b, { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X })
            new("UIListLayout", inner, { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 5),
                VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder })
            local glyph, tint = icon(inner, name == "Repair" and "i_hold" or name == "Log" and "i_log" or name, 14, C.dim, { LayoutOrder = 1 })
            local text = label(inner, name, 12, C.dim, { Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X,
                TextTruncate = Enum.TextTruncate.None, LayoutOrder = 2 })
            local page = new("ScrollingFrame", body, { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1),
                ScrollBarThickness = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
                ScrollingDirection = Enum.ScrollingDirection.Y, Visible = false })
            stack(page, 12)
            pad(page, 1, 1)
            spec[2](page, shutdown)
            table.insert(tabs, { name = name, page = page, text = text, tint = tint })
            b.Activated:Connect(function() search.Text = "" select(name) end)
            for _, d in ipairs(page:GetDescendants()) do
                if d:IsA("TextLabel") and d.Font == Enum.Font.BuilderSansBold and d.TextSize <= 16 and d.Text ~= "" then
                    table.insert(index, { d.Text, name })
                end
            end
        end
        for _, j in ipairs(JOB_LIST) do table.insert(index, { j, "Kerjaan" }) table.insert(index, { "Jeda " .. j, "Kerjaan" }) end
        for _, key in ipairs({ "Sisain", "Batas belanja sesi", "Harga maksimal per beli", "Balik modal paling lama" }) do
            table.insert(index, { key, "Upgrade" })
        end
                local results = new("ScrollingFrame", body, { BackgroundColor3 = C.bg, Size = UDim2.fromScale(1, 1), Visible = false,
            ScrollBarThickness = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ZIndex = 10 })
        stack(results, 6)
        search:GetPropertyChangedSignal("Text"):Connect(function()
            local q = string.lower(search.Text)
            results.Visible = q ~= ""
            for _, child in ipairs(results:GetChildren()) do
                if child:IsA("GuiObject") then child:Destroy() end
            end
            if q == "" then return end
            local found = 0
            for _, item in ipairs(index) do
                if string.find(string.lower(item[1]), q, 1, true) and found < 20 then
                    found += 1
                    button(results, { Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = C.card, LayoutOrder = found,
                        Text = item[1] .. "  ·  " .. item[2] }, function() search.Text = "" select(item[2]) end)
                end
            end
            if found == 0 then
                label(results, "“" .. search.Text .. "” nggak ketemu", 16, C.text, { Size = UDim2.new(1, 0, 0, 48),
                    TextXAlignment = Enum.TextXAlignment.Center, Font = Enum.Font.BuilderSansBold, LayoutOrder = 1 })
                label(results, "Cek ejaannya, atau coba salah satu ini.", 13, C.dim, { Size = UDim2.new(1, 0, 0, 20),
                    TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 2 })
                for n, word in ipairs({ "Turbo", "Sisain", "Jeda", "Lahan" }) do
                    button(results, { Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = C.row, Text = word,
                        LayoutOrder = 2 + n }, function() search.Text = word end)
                end
                button(results, { Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = C.on, TextColor3 = C.ink,
                    Text = "Hapus pencarian", LayoutOrder = 7 }, function() search.Text = "" end)
            end
        end)
        select("Beranda")
        task.spawn(function()
            while alive do
                local ok, err = pcall(refresh)
                if not ok then warn("[ui] " .. tostring(err)) end
                task.wait(0.4)
            end
        end)
    end
end
UI.featureLines = {}
local trace_lines, trace_dirty, trace_part = {}, false, 0
local TRACE_FILE, TRACE_MAX, CLIP_SIZE = "juragan_kost_log.txt", 1500, 150000
function UI.trace(message)
    table.insert(trace_lines, os.date("%H:%M:%S ") .. tostring(message))
    if #trace_lines > TRACE_MAX then table.remove(trace_lines, 1) end
    trace_dirty = true
end
function UI.traceClear()
    table.clear(trace_lines)
    trace_part, trace_dirty = 0, true
end
-- copies the newest part first, each further press goes one part older
function UI.traceCopy()
    if not setclipboard then return "setclipboard tidak ada, ambil file " .. TRACE_FILE end
    local all = table.concat(trace_lines, "\n")
    if #all == 0 then return "Log masih kosong" end
    local total = math.ceil(#all / CLIP_SIZE)
    trace_part = trace_part % total + 1
    local last = #all - (trace_part - 1) * CLIP_SIZE
    setclipboard(string.sub(all, math.max(1, last - CLIP_SIZE + 1), last))
    return "Tersalin " .. trace_part .. "/" .. total .. " (1 = terbaru)"
end
task.spawn(function()
    while true do
        task.wait(20)
        if trace_dirty and writefile then
            trace_dirty = false
            pcall(writefile, TRACE_FILE, table.concat(trace_lines, "\n"))
        end
    end
end)
function UI.flog(status, message)
    UI.trace(status .. "  " .. message)
    table.insert(UI.featureLines, 1, os.date("%H:%M:%S ") .. status .. "  " .. message)
    UI.featureLines[61] = nil
    if UI.featureShow then pcall(UI.featureShow) end
end
return UI

end
mods["upgrade"] = function()
local env = getgenv()
local UI = import("ui")
local core = import("core")
local invoke, stats = core.invoke, core.stats

local function start_upgrade()
    -- Juragan Kost: auto upgrade (standalone, mobile executor)
    local env = getgenv()
    if env.AutoUpgradeUnload then pcall(env.AutoUpgradeUnload) end

    -- price of the next level, indexed by the current level (read from the game's Buy buttons)
    local PRICES = {
        Kasur     = { [1] = 200000, [2] = 1200000, [3] = 5000000 },
        Lemari    = { [0] = 150000, [1] = 700000,  [2] = 2500000 },
        Meja      = { [0] = 150000, [1] = 700000,  [2] = 2500000 },
        Pendingin = { [0] = 200000, [1] = 1800000, [2] = 6000000 },
        Mandi     = { [0] = 900000, [1] = 3500000, [2] = 9000000 },
        Interior  = { [0] = 300000, [1] = 1500000, [2] = 5000000 },
        Eksterior = { [0] = 800000, [1] = 3000000, [2] = 9000000 },
    }

    local player = game:GetService("Players").LocalPlayer
    local storage = game:GetService("ReplicatedStorage")
    local remote = storage:WaitForChild("KostRequest", 10)
    local changed = storage:WaitForChild("KostChanged", 10)
    if not (remote and changed) then warn("[upgrade] remote not found") return end

    local alive, on = true, false
    local reserve = 5000000 -- money that is never spent
    local cash, rooms, blocked = nil, {}, {}
    local floor_on = true
    local room_on = true
    local facility_on = true
    local garden_first = false -- push gardens to Festival so parties unlock
    local land_on = false
    local wanted = {} -- room items switched off are never bought
    local facilities = { -- one-time buys, prices from the Fasilitas tab
        { key = "Jemuran", pct = 3, price = 400000, wait = 0 },
        { key = "KamarMandi", pct = 4, price = 900000, wait = 0 },
        { key = "Wifi", pct = 7, price = 1500000, wait = 0 },
        { key = "CCTV", pct = 0, price = 2500000, wait = 0 },
        { key = "Dapur", pct = 10, price = 3500000, wait = 0 },
        { key = "Lift", pct = 8, price = 18000000, wait = 0 }, -- needs 2 floors
    }
    local MAX_STAFF = 12 -- per type
    local staff_pct, hired, hired_at = 5, 0, 0
    local salary_cap = 0 -- hire only when the price is within this % of cash
    local staff = { -- prices read from the Hire buttons; updated with what each hire really costs
        { key = "Kebersihan", price = 800000, wait = 0 },
        { key = "Satpam", price = 1500000, wait = 0 },
        { key = "Penjaga", price = 2500000, wait = 0 },
        { key = "Tukang", price = 3500000, wait = 0 },
        { key = "Resepsionis", price = 5000000, wait = 0 },
    }

    local synced = false -- true once the game has sent the lot levels
    local lots, waits = {}, {} -- lot id -> lot data; "Key1" -> retry time

    local function sync_state(state)
        for _, lot in pairs(type(state.Lots) == "table" and state.Lots or {}) do
            if type(lot) == "table" and type(lot.Id) == "number" and type(lot.Floors) == "number" then
                lots[lot.Id], synced = lot, true
            end
        end
        if type(state.Facilities) == "table" then
            for _, f in ipairs(facilities) do
                if state.Facilities[f.key] then f.done = true end
            end
        end
        if type(state.Staff) == "table" then
            for _, job in ipairs(staff) do
                local info = state.Staff[job.key]
                if type(info) == "table" and type(info.Count) == "number" then job.count = info.Count end
            end
        end
    end

    local function remember(state)
        if type(state) ~= "table" then return end
        sync_state(state)
        if type(state.Cash) == "number" then cash = state.Cash end
        for _, room in pairs(type(state.Rooms) == "table" and state.Rooms or {}) do
            if type(room) == "table" and room.Id then rooms[room.Id] = room end
        end
    end
    local connection = changed.OnClientEvent:Connect(remember)

    local status, income, staff_label = UI.upgradeStatus, UI.incomeLabel, UI.staffLabel
    UI.on("UPGRADE", function(v)
        on = v
        status.Text = v and "Nunggu data game..." or "Mati, nyalain buat mulai"
    end)
    UI.on("Sisain", function(v) reserve = v * 1000000 end)
    UI.on("Lantai", function(v) floor_on = v end)
    UI.on("Kamar", function(v) room_on = v end)
    UI.on("Fasilitas", function(v) facility_on = v end)
    UI.on("Taman dulu", function(v) garden_first = v end)
    UI.on("Beli lahan", function(v) land_on = v end)
    UI.on("Batas gaji", function(v) salary_cap = v * 1000000 end)
    for _, item in ipairs({ "Kasur", "Lemari", "Meja", "Pendingin", "Mandi", "Interior", "Eksterior" }) do
        UI.on("beli " .. item, function(v) wanted[item] = v end)
    end

    -- item .. current level -> rent added by the next level (from the Kamar cards);
    -- missing ones are measured after buying
    local gains = {
        Kasur1 = 50000, Lemari0 = 50000, Meja0 = 50000, Pendingin0 = 50000,
        Mandi0 = 100000, Interior0 = 50000, Eksterior0 = 100000,
        Kasur2 = 100000, Kasur3 = 250000,
        Lemari1 = 50000, Lemari2 = 100000,
        Meja1 = 50000, Meja2 = 100000,
        Pendingin1 = 200000, Pendingin2 = 200000,
        Mandi1 = 150000, Mandi2 = 200000,
        Interior1 = 100000, Interior2 = 200000,
        Eksterior1 = 150000, Eksterior2 = 250000,
    }

    -- 1: not measured yet, cheapest first (to learn it)
    -- 2: raises rent, fastest payback first
    -- 3: rent did not move, cheapest first
    local function rank(item, level, price)
        local gain = gains[item .. level]
        if gain == nil then return 1, price end
        if gain > 0 then return 2, price / gain end
        return 3, price
    end

    local function show_staff()
        staff_label.Text = staff_pct > 0 and string.format("Maks %d%% uang, %d direkrut", staff_pct, hired) or "Off"
    end
    show_staff()

    local lines, last = {}, nil
    UI.on("Rekrut sampai", function(v)
        staff_pct = tonumber((v:gsub("%%", ""))) or 0
        show_staff()
    end)
    local function log(text)
        if text == last then return end -- no repeats while nothing changes
        last = text
        table.insert(lines, os.date("%H:%M:%S ") .. text)
        UI.upgradeLog.log(os.date("%H:%M:%S ") .. text)
        if #lines > 60 then table.remove(lines, 1) end
    end

    local function rp(n) return string.format("Rp%.2fjt", n / 1000000) end

    local function reason(item, level, price)
        local tier = rank(item, level, price)
        if tier == 1 then return "belum ada data sewa, ambil yang termurah buat diukur" end
        if tier == 2 then return string.format("balik modal tercepat, %.0f bulan", price / gains[item .. level]) end
        return "semua sisanya nggak naikin sewa, ambil termurah"
    end

    -- what stops the next buy when nothing qualifies
    local function why_idle()
        local low
        for _, room in pairs(rooms) do
            for item, level in pairs(type(room.Items) == "table" and room.Items or {}) do
                local price = PRICES[item] and PRICES[item][level]
                if price and (not low or price < low) then low = price end
            end
        end
        if not low then return "semua barang udah di level yang harganya diketahui" end
        if cash - low < reserve then
            return "tunggu uang: termurah " .. rp(low) .. ", kurang " .. rp(low + reserve - cash)
        end
        return "yang kebeli lagi ditahan sementara (abis ditolak atau baru dibeli)"
    end

    -- monthly rent of occupied rooms; empty rooms counted apart
    -- the game only pushes some rooms at a time: fill the missing ones from the client's memory
    local scanned_at, from_memory, reported = 0, {}, nil
    local function scan_rooms()
        if not getgc or synced or os.clock() - scanned_at < 3 then return end
        scanned_at = os.clock()
        local function levels(room)
            local sum = 0
            for _, level in pairs(room.Items) do sum += tonumber(level) or 0 end
            return sum
        end
        for _, t in ipairs(getgc(true)) do
            if type(t) == "table" then
                local lot_id = rawget(t, "Id")
                if type(lot_id) == "number" and not lots[lot_id] and type(rawget(t, "Floors")) == "number"
                    and type(rawget(t, "Parking")) == "number" and type(rawget(t, "Garden")) == "number" then
                    lots[lot_id] = t
                end
                local id, items = rawget(t, "Id"), rawget(t, "Items")
                if type(id) == "number" and type(items) == "table" and type(rawget(items, "Kasur")) == "number"
                    and type(rawget(t, "Rent")) == "number" then
                    -- old copies linger in memory; levels only go up, so the highest is the newest.
                    -- rooms the game has sent directly are never overwritten
                    local known = rooms[id]
                    if not known or (from_memory[id] == known and levels(t) > levels(known)) then
                        rooms[id], from_memory[id] = t, t
                    end
                end
            end
        end
    end

    local function show_income()
        local total, filled, count = 0, 0, 0
        for _, room in pairs(rooms) do
            count += 1
            if room.Tenant then
                filled += 1
                total += tonumber(room.Rent) or 0
            end
        end
        if count > 0 then
            income.Text = string.format("Rp%.1fjt", total / 1000000)
            UI.filledLabel.Text = filled .. " / " .. count
        end
    end

    local function pick()
        local best_room, best_item, best_price, best_tier, best_score
        for id, room in pairs(rooms) do
            for item, level in pairs(type(room.Items) == "table" and room.Items or {}) do
                local price = PRICES[item] and PRICES[item][level]
                if price and cash - price >= reserve and os.clock() >= (blocked[id .. item] or 0) then
                    local tier, score = rank(item, level, price)
                    if not best_tier or tier < best_tier or (tier == best_tier
                        and (score < best_score or (score == best_score and id < best_room))) then
                        best_room, best_item, best_price, best_tier, best_score = id, item, price, tier, score
                    end
                end
            end
        end
        return best_room, best_item, best_price
    end

    local function buy(room, item, price)
        status.Text = "beli " .. item .. " kamar " .. room
        local lvl = rooms[room].Items[item]
        log(string.format("PILIH %s k%d lv%d>%d %s | uang %s, sisain %s | %s",
            item, room, lvl, lvl + 1, rp(price), rp(cash), rp(reserve), reason(item, lvl, price)))
        local before = rooms[room]
        local level, rent = before.Items[item], before.Rent
        local ok, result, state = invoke(remote, "Upgrade", { Item = item, Room = room })
        if not ok then status.Text = "error: " .. tostring(result) on = false return end
        -- bare nil with no state: another request was still unanswered, try again later
        if result == nil and state == nil then task.wait(1) return end
        remember(state)
        if firesignal and type(state) == "table" then pcall(firesignal, changed.OnClientEvent, state) end
        if result == true then
            status.Text = string.format("OK %s kamar %d (Rp%d)", item, room, price)
            -- only measure when the reply brought fresh room data
            local after = rooms[room]
            if after ~= before and type(rent) == "number" and type(after.Rent) == "number" then
                local gain = after.Rent - rent
                gains[item .. level] = gain
                log(string.format("HASIL %s lv%d>%d: sewa %+d/bulan", item, level, level + 1, gain))
                if gain > 0 then
                    status.Text = string.format("%s: sewa +Rp%d, balik modal %.0f bulan", item, gain, price / gain)
                end
            end
            -- if the reply carried no room data, count the level up here
            local items = rooms[room] and rooms[room].Items
            if items and items[item] == level then items[item] = level + 1 end
        else
            blocked[room .. item] = os.clock() + 120
            status.Text = "ditolak: " .. item .. " kamar " .. room
            log("DITOLAK " .. item .. " k" .. room .. ": coba lagi 2 menit")
        end
    end

    -- stays on until floor 3 (two buys); the next price starts from what the last one cost
    -- one path for everything bought per lot: Floor, Parking, Laundry, Garden
    local function buy_lot(key, id, price)
        local field = key == "Floor" and "Floors" or key
        local before, had = cash, lots[id][field] or 0
        local ok, result, state = invoke(remote, key, { Lot = id })
        if ok and result == nil and state == nil then task.wait(1) return end -- busy, try again
        if ok then
            remember(state)
            if firesignal and type(state) == "table" then pcall(firesignal, changed.OnClientEvent, state) end
        end
        if ok and (result == true or (type(result) == "table" and not result.Refused) or before - cash >= price * 0.9) then
            if (lots[id][field] or 0) <= had then lots[id][field] = had + 1 end
            log(string.format("%s lahan %d OK, uang %s", key, id, rp(cash)))
        else
            waits[key .. id] = os.clock() + 300
            log(string.format("%s lahan %d DITOLAK: coba lagi 5 menit", key, id))
        end
    end

    -- cheapest type that was not refused recently
    local function next_staff()
        local best
        for _, job in ipairs(staff) do
            if (job.count or 0) < MAX_STAFF and (salary_cap == 0 or job.price <= salary_cap) and os.clock() >= job.wait and (not best or job.price < best.price) then best = job end
        end
        return best
    end

    local function hire(job)
        if cash - job.price < reserve then
            status.Text = "nabung " .. job.key .. ", kurang " .. rp(job.price + reserve - cash)
            return
        end
        local before, had = cash, job.count or 0
        local ok, result, state = invoke(remote, "Staff", { Key = job.key, Hire = true })
        if ok and result == nil and state == nil then task.wait(1) return end
        if ok then
            remember(state)
            if firesignal and type(state) == "table" then pcall(firesignal, changed.OnClientEvent, state) end
        end
        local paid = before - cash
        if ok and (result == true or paid >= job.price * 0.9) then
            hired += 1
            job.count = math.max(job.count or 0, had + 1)
            if paid > 0 then job.price = paid end
            log("REKRUT " .. job.key .. " " .. rp(paid) .. " (" .. job.count .. "/" .. MAX_STAFF .. ")")
        else
            job.wait = os.clock() + 300 -- maxed out or price went up
            log("REKRUT DITOLAK " .. job.key .. ": coba lagi 5 menit")
        end
        show_staff()
    end

    local function next_facility()
        for _, item in ipairs(facilities) do -- listed cheapest first
            if not item.done and os.clock() >= item.wait then return item end
        end
        return nil
    end

    local function buy_facility(item)
        if cash - item.price < reserve then
            status.Text = "nabung " .. item.key .. ", kurang " .. rp(item.price + reserve - cash)
            return
        end
        local before, had = cash, item.count or 0
        local ok, result, state = invoke(remote, "Facility", { Key = item.key })
        if ok and result == nil and state == nil then task.wait(1) return end
        if ok then
            remember(state)
            if firesignal and type(state) == "table" then pcall(firesignal, changed.OnClientEvent, state) end
        end
        if ok and (result == true or before - cash >= item.price * 0.9) then
            item.count = math.max(item.count or 0, had + 1)
            item.done = item.count >= (item.max or 1)
            -- the next level may cost more: remember what this one really cost
            if before - cash > item.price then item.price = before - cash end
            log("FASILITAS OK " .. item.key .. " " .. item.count .. "/" .. (item.max or 1))
        else
            -- one-time buys refused with enough money are most likely owned already
            if item.key ~= "Lift" then
                item.done = true
                log("FASILITAS DILEWATI " .. item.key .. ": ditolak, kemungkinan udah punya")
            else
                item.wait = os.clock() + 300 -- Lift needs 2 floors, lot levels may cost more
                log("FASILITAS DITOLAK " .. item.key .. ": coba lagi 5 menit")
            end
        end
    end

    -- prices straight from the game's own config, so nothing has to be typed in
    local ok_config, config = pcall(function()
        return require(storage.Shared.Config.Rooms)
    end)
    if not (ok_config and type(config) == "table") then
        config = nil
        warn("[upgrade] config game nggak kebaca, pakai harga bawaan")
    end

    -- item prices and rent gains from config: Levels[n].Rent is the total at level n
    for _, entry in ipairs(config and config.Items or {}) do
        local prices = {}
        for level, data in pairs(entry.Levels) do
            local before = entry.Levels[level - 1]
            prices[level - 1] = data.Cost
            gains[entry.Key .. (level - 1)] = data.Rent - (before and before.Rent or 0)
        end
        PRICES[entry.Key] = prices
    end

    local ok_rules, rules = pcall(function()
        return require(storage.Shared.RoomRules)
    end)
    if not ok_rules then rules = nil end

    local layout
    pcall(function() layout = require(storage.Shared.KostLayout) end)

    local function open_room(id, price)
        local before = cash
        local ok, result, state = invoke(remote, "Open", { Lot = id })
        if ok and result == nil and state == nil then task.wait(1) return end
        if ok then
            remember(state)
            if firesignal and type(state) == "table" then pcall(firesignal, changed.OnClientEvent, state) end
        end
        if ok and type(result) == "table" and result.Room then
            log("KAMAR " .. tostring(result.Room) .. " dibangun di lahan " .. id .. ", " .. rp(before - cash))
        else
            waits["Open" .. id] = os.clock() + 60
            log("BANGUN KAMAR lahan " .. id .. " DITOLAK: coba lagi 1 menit, harga " .. rp(price))
        end
    end

    local function sync_prices()
        for _, f in ipairs(facilities) do
            for _, entry in ipairs(config and config.Facilities or {}) do
                if entry.Key == f.key then f.price, f.pct = entry.Cost, (entry.Bonus or 0) * 100 end
            end
        end
    end

    local held = false -- true while new rooms are held back for a floor
    local function add_lot_buys(add)
        if not (config and rules and layout) then return end
        local owned = 0
        for _ in pairs(rooms) do owned += 1 end
        local room_price = rules.roomCost(owned + 1)
        local room_added = false
        local order = {}
        for id in pairs(lots) do table.insert(order, id) end
        table.sort(order)
        local floors = {}
        for _, id in ipairs(order) do
            local lot = lots[id]
            local function ready(key) return os.clock() >= (waits[key .. id] or 0) end
            local rule = UI.get("Lahan " .. id, "Semua")
            local rooms_ok = rule == "Semua" or rule == "Kamar saja"
            local extras_ok = rule == "Semua" or rule == "Fasilitas saja"
            local function lot_buy(key, ratio, price)
                add(ratio, price, function()
                    if cash - price < reserve then
                        status.Text = "nabung " .. key .. " lahan " .. id .. ", kurang " .. rp(price + reserve - cash)
                    else
                        buy_lot(key, id, price)
                    end
                end, key .. " lahan " .. id)
            end
            if not lot.Sport then
                if rooms_ok and room_on and not room_added and ready("Open") then
                    local ok, next_id = pcall(rules.nextRoom, rooms, lots, id)
                    if ok and next_id then
                        room_added = true
                        add(300000 / room_price, room_price, function()
                            if cash - room_price < reserve then
                                status.Text = "nabung kamar lahan " .. id .. ", kurang " .. rp(room_price + reserve - cash)
                            else
                                open_room(id, room_price)
                            end
                        end, "bangun kamar lahan " .. id, 300000)
                    end
                end
                if rooms_ok and floor_on and ready("Floor") and config.FloorCost[lot.Floors + 1] then
                    table.insert(floors, { lot_buy, rules.floorCost(id, lot.Floors + 1) })
                end
            end
            if extras_ok and (facility_on or garden_first) then
                for _, key in ipairs(facility_on and { "Parking", "Laundry", "Garden" } or { "Garden" }) do
                    -- parking sits on the front lot of a group, laundry on its service lot
                    local home = key == "Parking" and layout.frontLot(id) or key == "Laundry" and layout.serviceLot(id) or id
                    local level = tonumber(lot[key])
                    local next_level = home == id and level and config[key][level + 1]
                    if next_level and ready(key) then lot_buy(key, nil, next_level.Cost) end
                end
            end
        end
        local per_floor = layout.PerFloor -- rooms per floor, from Shared.KostLayout
        for _, f in ipairs(floors) do
            -- lantai dinilai sepaket dengan semua kamar yang bisa dibangun di atasnya
            f[1]("Floor", room_added and 0 or 300000 * per_floor / (f[2] + room_price * per_floor), f[2])
        end
        return room_added or #floors > 0
    end

    local function buy_land(id, price)
        local ok, result, state = invoke(remote, "BuyLot", { Lot = id })
        if ok and result == nil and state == nil then task.wait(1) return end -- busy
        if ok then
            remember(state)
            if firesignal and type(state) == "table" then pcall(firesignal, changed.OnClientEvent, state) end
        end
        if ok and (result == true or (type(result) == "table" and not result.Refused)) then
            log("BELI LAHAN " .. id .. " OK")
        else
            waits["BuyLot" .. id] = os.clock() + 300
            log("Beli lahan " .. id .. " DITOLAK (lahan lama mungkin belum cukup jadi), coba 5 menit lagi")
        end
    end

    local function add_land(add, has_space)
        if not (land_on and config and rules and layout) then return end
        local owned = 0
        for _ in pairs(lots) do owned += 1 end
        local ok, price = pcall(rules.lotCost, owned)
        if not ok or not price then return end
        for id = 1, layout.LotCount do
            if not lots[id] and os.clock() >= (waits["BuyLot" .. id] or 0) then
                for near, lot in pairs(lots) do
                    if not lot.Sport and layout.adjacent(near, id) then
                        add(has_space and 0 or 300000 / (price + 300000), price, function()
                            if cash - price >= reserve then buy_land(id, price) end
                        end, "LahanBaru " .. id)
                        return
                    end
                end
            end
        end
    end

    -- one brain: every room item and facility competes on rent gained per rupiah
    local function decide()
        sync_prices()
        local total = 0
        for _, room in pairs(rooms) do
            if room.Tenant then total += tonumber(room.Rent) or 0 end
        end
        local list_, sum, known = {}, 0, 0
        local function add(ratio, price, run, name, up) -- up: rent added per month, nil if unknown
            if ratio and ratio > 0 then
                sum += ratio
                known += 1
            end
            table.insert(list_, { ratio = ratio, price = price, run = run, name = name, up = up, real = ratio ~= nil and ratio > 0 })
        end
        for id, room in pairs(rooms) do
            for item, level in pairs(type(room.Items) == "table" and room.Items or {}) do
                local price = PRICES[item] and PRICES[item][level]
                if price and wanted[item] ~= false and level < UI.get("max " .. item, 3) and os.clock() >= (blocked[id .. item] or 0) then
                    local gain = gains[item .. level]
                    -- an empty room earns nothing yet, so its upgrades count for half
                    -- lihat juga level berikutnya: level murah yang untungnya kecil bisa buka level bagus
                    local score, sum_gain, sum_price = gain and gain / price, 0, 0
                    for lv = level, UI.get("max " .. item, 3) - 1 do
                        local g, p = gains[item .. lv], PRICES[item][lv]
                        if not (gain and g and p) then break end
                        sum_gain, sum_price = sum_gain + g, sum_price + p
                        score = math.max(score, sum_gain / sum_price)
                    end
                    add(score and score * (room.Tenant and 1 or 0.5), price, function()
                        if cash - price < reserve then
                            status.Text = "nabung " .. item .. " k" .. id .. ", kurang " .. rp(price + reserve - cash)
                        else
                            buy(id, item, price)
                        end
                    end, item .. " kamar " .. id, room.Tenant and gain or (gain and 0))
                end
            end
        end
        if facility_on then
            for _, f in ipairs(facilities) do
                if not f.done and os.clock() >= f.wait then
                    -- pct is nil for parking, garden, laundry: rent effect unknown
                    add(f.pct and total * f.pct / 100 / f.price, f.price, function() buy_facility(f) end, f.key, f.pct and total * f.pct / 100)
                end
            end
        end
        local has_space = add_lot_buys(add) -- rooms, floors and lot upgrades on every lot you own
        add_land(add, has_space)
        local all = { table.unpack(list_) } -- sebelum disaring limit, buat panel Alasan
        UI.candidates = all
        -- spending brakes from the Duit tab (0 = no limit)
        local limit = UI.get("Batas belanja sesi", 0) * 1000000
        local ceiling = UI.get("Harga maksimal per beli", 0) * 1000000
        local payback = UI.get("Balik modal paling lama", 0)
        for i = #list_, 1, -1 do
            local c = list_[i]
            if (limit > 0 and stats.spent + c.price > limit) or (ceiling > 0 and c.price > ceiling)
                or (payback > 0 and c.real and not c.name:find("^Floor ") and 1 / c.ratio > payback) then
                table.remove(list_, i)
            end
        end
        local function category(name)
            if name:find("^Floor ") then return "Lantai" end
            if name:find("^Garden ") then return "Taman" end
            if name:find("^bangun kamar") then return "Kamar" end
            if name:find("^LahanBaru") then return "Lahan baru" end
            if name:find(" kamar %d") then return "Barang" end
            return "Fasilitas"
        end
        local top_real = 0 -- best measured return; priorities never beat it
        for _, c in ipairs(list_) do
            if c.real and c.ratio > top_real then top_real = c.ratio end
        end
        for _, c in ipairs(list_) do
            if garden_first and (c.ratio or 0) >= top_real and c.name:find("^Garden ") and cash - c.price >= reserve then
                log("BELI DULU " .. c.name .. " " .. rp(c.price))
                return c
            end
        end
        local average = known > 0 and sum / known or 0
        local best
        for _, c in ipairs(list_) do
            c.ratio = c.ratio or average -- unmeasured: assume average
            if not best or c.ratio > best.ratio or (c.ratio == best.ratio and c.price < best.price) then best = c end
        end
        -- "Urutan beli" only settles close calls (exactly equal returns)
        if best then
            local order_, top_ = UI.buyOrder(), best.ratio
            local rank_ = table.find(order_, category(best.name)) or 99
            for _, c in ipairs(list_) do
                local r = table.find(order_, category(c.name)) or 99
                if top_ > 0 and c.ratio >= top_ and r < rank_ then best, rank_ = c, r end
            end
        end
        -- kamar penuh (cuma saat itu ratio lantai > 0): lantai termurah jadi target
        local floor_target
        for _, c in ipairs(list_) do
            if c.real and c.name:find("^Floor ") and (not floor_target or c.price < floor_target.price) then floor_target = c end
        end
        best = floor_target or best
        -- simulasi rencana: coba sampai 3 pembelian sebelum target, ambil urutan tercepat
        UI.planNote = nil
        if best and total > 0 and cash < best.price + reserve then
            local pool = {}
            for _, c in ipairs(list_) do
                if c ~= best and c.up and c.up > 0 then table.insert(pool, c) end
            end
            table.sort(pool, function(a, b) return a.price / a.up < b.price / b.up end)
            while #pool > 8 do table.remove(pool) end
            local function wait_for(price, money, monthly)
                return math.max(0, price + reserve - money) / monthly
            end
            local direct = wait_for(best.price, cash, total)
            local fastest, first, names = direct, nil, nil
            local used, path = {}, {}
            local function try(money, monthly, months)
                for i, c in ipairs(pool) do
                    if not used[i] then
                        local w = wait_for(c.price, money, monthly)
                        local t, m, inc = months + w, money + w * monthly - c.price, monthly + c.up
                        if t < fastest then
                            used[i] = true
                            table.insert(path, c)
                            local done = t + wait_for(best.price, m, inc)
                            if done < fastest - 0.01 then
                                local list_names = {}
                                for _, step in ipairs(path) do table.insert(list_names, step.name) end
                                fastest, first, names = done, path[1], table.concat(list_names, " > ")
                            end
                            if #path < 3 then try(m, inc, t) end
                            table.remove(path)
                            used[i] = false
                        end
                    end
                end
            end
            try(cash, total, 0)
            if first then
                UI.planNote = string.format("Rencana: %s > %s (%.1f bln, langsung %.1f bln)",
                    names, best.name, fastest, direct)
                log(UI.planNote)
                return first
            end
            UI.planNote = string.format("Rencana: nabung langsung %s (%.1f bln)", best.name, direct)
        end
        if best then
            -- shown figure uses the whole monthly income; the choice above still ranks by what each buy adds
            local monthly = total + (best.up or 0)
            local months = monthly > 0 and string.format("balik modal %.1f bulan (semua pemasukan)", best.price / monthly)
                or "belum ada pemasukan"
            local after = best.up and string.format("total %s -> %s/bulan", rp(total), rp(total + best.up))
                or "total " .. rp(total) .. "/bulan, tambahannya belum diketahui"
            log("TARGET " .. best.name .. " " .. rp(best.price) .. ", " .. months .. ", " .. after)
        end
        return best
    end

    -- 3 kandidat teratas + kenapa dipilih / dilewati
    local function explain(target)
        if not UI.whyLabel then return end
        local all = { table.unpack(UI.candidates or {}) }
        table.sort(all, function(a, b) return (a.ratio or 0) > (b.ratio or 0) end)
        local limit = UI.get("Batas belanja sesi", 0) * 1000000
        local ceiling = UI.get("Harga maksimal per beli", 0) * 1000000
        local payback = UI.get("Balik modal paling lama", 0)
        local function why(c)
            if c == target then return cash - c.price >= reserve and "DIPILIH" or "DIPILIH, lagi nabung" end
            if limit > 0 and stats.spent + c.price > limit then return "lewat batas belanja sesi" end
            if ceiling > 0 and c.price > ceiling then return "kemahalan (harga maksimal)" end
            if payback > 0 and c.real and not c.name:find("^Floor ") and 1 / c.ratio > payback then
                return "balik modal kelamaan"
            end
            if cash - c.price < reserve then return "duit kurang" end
            return "kalah prioritas / untung"
        end
        local out = {}
        for i = 1, math.min(3, #all) do
            local c = all[i]
            out[#out + 1] = string.format("%d. %s (%s): %s", i, c.name, rp(c.price), why(c))
        end
        if target and not table.find(all, target, 1) then out[#out + 1] = "Dipilih: " .. target.name end
        local floor_seen, room_seen = false, false
        for _, c in ipairs(all) do
            if c.name:find("^Floor ") then floor_seen = true end
            if c.name:find("^bangun kamar") then room_seen = true end
        end
        if not room_on then out[#out + 1] = "Toggle Kamar mati" end
        if not floor_on then out[#out + 1] = "Toggle Lantai mati" end
        if not room_seen and not floor_seen then
            out[#out + 1] = "Kamar & lantai nggak tersedia: cek aturan lahan, atau abis ditolak"
        end
        if UI.planNote then table.insert(out, 1, UI.planNote) end
        UI.whyLabel.Text = #out > 0 and table.concat(out, "\n") or "Nggak ada kandidat"
    end

    -- staff come last: only when they are small change, one every 30 s
    local function try_hire()
        local job = staff_pct > 0 and next_staff()
        if job and os.clock() - hired_at >= 30 and job.price <= cash * staff_pct / 100
            and cash - job.price >= reserve then
            hired_at = os.clock()
            hire(job)
            return true
        end
        return false
    end

    local function unload()
        alive, on = false, false
        connection:Disconnect()
        env.AutoUpgradeUnload = nil
    end
    env.AutoUpgradeUnload = unload

    local state_at = 0
    task.spawn(function()
        while alive do
            local ok_, err = pcall(function()
            if on then
                local scan_start = os.clock()
                scan_rooms()
                if os.clock() - scan_start > 0.05 then print("[hub] scan getgc", os.clock() - scan_start, "detik") end
                local seen = 0
                for _ in pairs(rooms) do seen += 1 end
                local count_lots = 0
                for _ in pairs(lots) do count_lots += 1 end
                if seen .. "/" .. count_lots ~= reported then
                    reported = seen .. "/" .. count_lots
                    log("LAHAN KEBACA: " .. count_lots .. ", KAMAR KEBACA: " .. seen .. (getgc and "" or " (executor nggak punya getgc)"))
                end
                if not cash or not synced or not next(rooms) or os.clock() - state_at >= 10 then
                    state_at = os.clock()
                    local ok, _, state = invoke(remote, "State")
                    if ok then remember(state) end
                end
                if not cash or not synced or not next(rooms) then
                    status.Text = string.format("nunggu data: duit=%s lahan=%s kamar=%s", tostring(cash ~= nil), tostring(synced), tostring(next(rooms) ~= nil))
                    task.wait(1)
                else
                    local before = cash
                    local kind = "Staf"
                    if not try_hire() then
                        status.Text = "Ngitung target..."
                        local target = decide()
                        explain(target)
                        if target then
                            kind = target.name:find("^Floor ") and "Lantai" or target.name:find("^bangun kamar") and "Kamar"
                                or "Lainnya"
                            target.run()
                        else
                            status.Text = "nggak ada yang bisa dibeli"
                        end
                    end
                    local paid = math.max(0, before - cash)
                    stats.spent += paid
                    UI.state.spent[kind] = (UI.state.spent[kind] or 0) + paid
                end
            end
            show_income()
            end)
            if not ok_ then
                status.Text = "Error: " .. tostring(err)
                log("ERROR " .. tostring(err))
            end
            task.wait(0.2)
        end
    end)
end

return start_upgrade

end
return import("main")