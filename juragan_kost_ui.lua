-- Juragan Kost: spy + auto sambut + auto upgrade, UI sendiri
local env = getgenv()
if env.SpyUnload then pcall(env.SpyUnload) end
if env.AutoUpgradeUnload then pcall(env.AutoUpgradeUnload) end

local UI = {}
do
    local rgb = Color3.fromRGB
    -- tokens from the HTML design
    local C = { bg = rgb(14, 14, 16), card = rgb(22, 22, 24), row = rgb(31, 31, 35), field = rgb(39, 39, 43),
        text = rgb(237, 237, 239), dim = rgb(148, 148, 156), on = rgb(255, 255, 255), ink = rgb(9, 9, 10),
        bad = rgb(255, 90, 77) }
    UI.Colors = C
    local tweens, input_service = game:GetService("TweenService"), game:GetService("UserInputService")
    local screen, connections = nil, {}
    local FILE, http = "juragan_kost_setelan.json", game:GetService("HttpService")
    local saved = {}
    pcall(function() saved = http:JSONDecode(readfile(FILE)) end)
    if type(saved) ~= "table" then saved = {} end
    local skip = { AUTO = true, UPGRADE = true, Pause = true }
    local function keep(key, value)
        if skip[key] then return end
        saved[key] = value
        pcall(function() writefile(FILE, http:JSONEncode(saved)) end)
    end

    local LABEL = { Utama = "Beranda", Script = "Setelan" }
    local DESC = { AUTO = "Jalankan kerjaan otomatis", UPGRADE = "Beli upgrade otomatis", TURBO = "Panggil pelamar sambil nagih",
        PESTA = "Gelar pesta di taman", ["Anti AFK"] = "Cegah dikeluarkan karena diam", Tagih = "Tagih sewa penghuni",
        Repair = "Perbaiki kamar rusak", Calon = "Periksa calon penghuni", Maling = "Tangkap maling",
        Nimbrung = "Ikut kumpul penghuni", ["Tur tamu"] = "Ajak tamu keliling", ["Sampah halaman"] = "Bersihkan halaman",
        ["Sampah kamar & paket"] = "Buang sampah, antar paket", Lantai = "Tambah lantai bangunan",
        Kamar = "Bangun kamar baru", Fasilitas = "Upgrade fasilitas kost" }

    -- same curve feel as cubic-bezier(.22,1,.36,1)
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
        new("UIListLayout", o, { Padding = UDim.new(0, gap), SortOrder = Enum.SortOrder.LayoutOrder })
    end
    local function pad(o, x, y)
        new("UIPadding", o, { PaddingLeft = UDim.new(0, x), PaddingRight = UDim.new(0, x),
            PaddingTop = UDim.new(0, y), PaddingBottom = UDim.new(0, y) })
    end
    local function scroller(parent, props)
        props.BackgroundTransparency = props.BackgroundTransparency or 1
        props.ScrollBarThickness, props.CanvasSize = 0, UDim2.new()
        props.AutomaticCanvasSize, props.ScrollingDirection = Enum.AutomaticSize.Y, Enum.ScrollingDirection.Y
        return new("ScrollingFrame", parent, props)
    end
    local function press(b) -- button:active { scale: .96 }
        local s = new("UIScale", b)
        b.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
                tween(s, 0.12, { Scale = 0.96 })
            end
        end)
        b.InputEnded:Connect(function() tween(s, 0.25, { Scale = 1 }) end)
    end
    local function button(parent, props)
        local b = round(new("TextButton", parent, props))
        press(b)
        return b
    end
    local function is_press(i)
        return i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1
    end
    local function draggable(handle, apply_start, apply, tap)
        local active, from, start, moved
        handle.InputBegan:Connect(function(i)
            if is_press(i) then active, from, start, moved = i, i.Position, apply_start(), false end
        end)
        table.insert(connections, input_service.InputChanged:Connect(function(i)
            if not active or (i ~= active and i.UserInputType ~= Enum.UserInputType.MouseMovement) then return end
            local d = i.Position - from
            if d.Magnitude > 6 then moved = true end
            apply(start, d)
        end))
        table.insert(connections, input_service.InputEnded:Connect(function(i)
            if active and (i == active or i.UserInputType == Enum.UserInputType.MouseButton1) then
                active = nil
                if tap and not moved then tap() end
            end
        end))
    end
    local function movable(handle, target, tap)
        draggable(handle, function() return target.Position end, function(s, d)
            target.Position = UDim2.new(s.X.Scale, s.X.Offset + d.X, s.Y.Scale, s.Y.Offset + d.Y)
        end, tap)
    end

    function UI.Destroy()
        for _, c in ipairs(connections) do c:Disconnect() end
        table.clear(connections)
        if screen then screen:Destroy() screen = nil end
    end

    -- segmented control with a sliding white pill
    function UI.segmented(options, index, onChange)
        local root = round(new("Frame", nil, { Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = C.card }), 12)
        outline(root)
        local n, buttons = #options, {}
        local pill = round(new("Frame", root, { Size = UDim2.new(1 / n, -8, 1, -8), BackgroundColor3 = C.on }))
        local function paint(i, t)
            tween(pill, t, { Position = UDim2.new((i - 1) / n, 4, 0, 4) })
            for j, b in ipairs(buttons) do tween(b, t, { TextColor3 = i == j and C.ink or C.dim }) end
        end
        for i, name in ipairs(options) do
            buttons[i] = button(root, { Text = name, BackgroundTransparency = 1, ZIndex = 2,
                Position = UDim2.new((i - 1) / n, 4, 0, 4), Size = UDim2.new(1 / n, -8, 1, -8) })
            buttons[i].Activated:Connect(function() paint(i, 0.46) onChange(i) end)
        end
        paint(index, 0)
        return { instance = root }
    end

    function UI.stepper(o)
        local value = o.value
        if type(saved[o.title]) == "number" then
            value = math.clamp(saved[o.title], o.min, o.max)
            task.spawn(o.onChange, value)
        end
        local root = new("Frame", nil, { Size = UDim2.new(1, 0, 0, 52), BackgroundTransparency = 1 })
        new("TextLabel", root, { BackgroundTransparency = 1, Size = UDim2.new(1, -150, 1, 0), Text = o.title,
            TextXAlignment = Enum.TextXAlignment.Left })
        local shown = new("TextBox", root, { Position = UDim2.new(1, -96, 0, 8), Size = UDim2.fromOffset(56, 36),
            BackgroundColor3 = C.row, Text = tostring(value), ClearTextOnFocus = false })
        round(shown)
        local function set(v)
            value = math.clamp(v, o.min, o.max)
            shown.Text = tostring(value)
            keep(o.title, value)
            o.onChange(value)
        end
        shown.FocusLost:Connect(function() set(math.floor(tonumber(shown.Text) or value)) end)
        for _, side in ipairs({ { "−", -o.step, -136 }, { "+", o.step, -36 } }) do
            local b = button(root, { Position = UDim2.new(1, side[3], 0, 8), Size = UDim2.fromOffset(36, 36),
                BackgroundColor3 = C.row, Text = side[1], TextSize = 18 })
            b.Activated:Connect(function() set(value + side[2]) end)
        end
        return { instance = root }
    end

    function UI.console(height)
        local root = round(scroller(nil, { Size = UDim2.new(1, 0, 0, height), BackgroundColor3 = C.row,
            BackgroundTransparency = 0 }), 10)
        pad(root, 10, 8)
        stack(root, 4)
        local rows, count = {}, 0
        return {
            instance = root,
            log = function(message, color)
                count += 1
                local row = new("TextLabel", root, { BackgroundTransparency = 1, LayoutOrder = count,
                    Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true,
                    TextSize = 12, TextColor3 = color or C.dim, TextTransparency = 1,
                    TextXAlignment = Enum.TextXAlignment.Left, Text = message })
                tween(row, 0.4, { TextTransparency = 0 })
                table.insert(rows, row)
                if #rows > 80 then table.remove(rows, 1):Destroy() end
                root.CanvasPosition = Vector2.new(0, 1e6)
                return row
            end,
            clear = function()
                for _, row in ipairs(rows) do row:Destroy() end
                table.clear(rows)
            end,
        }
    end

    function UI.createWindow(o)
        screen = new("ScreenGui", gethui and gethui() or game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui"),
            { Name = "JuraganKostUI", ResetOnSpawn = false, DisplayOrder = 999999 })
        local TOP = 196 -- title + search/pause + nav
        local win = round(new("Frame", screen, { Position = UDim2.fromOffset(60, 12), Size = UDim2.fromOffset(400, 460),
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

        local title = new("TextLabel", win, { Active = true, BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 4),
            Size = UDim2.new(1, -70, 0, 40), Text = o.title, Font = Enum.Font.BuilderSansBold, TextSize = 18,
            TextXAlignment = Enum.TextXAlignment.Left })
        local mini = button(screen, { Position = UDim2.new(0, 8, 0.3, 0), Size = UDim2.fromOffset(44, 44),
            BackgroundColor3 = C.on, TextColor3 = C.ink, Text = "JK", Font = Enum.Font.BuilderSansBold, Visible = false })
        local hide = button(win, { Position = UDim2.new(1, -48, 0, 8), Size = UDim2.fromOffset(36, 32),
            BackgroundColor3 = C.row, Text = "—" })
        local function show(open)
            if open then
                mini.Visible, win.Visible = false, true
                fit()
                local target = scale.Scale
                scale.Scale = target * 0.9
                tween(scale, 0.44, { Scale = target })
            else
                tween(scale, 0.18, { Scale = scale.Scale * 0.9 }).Completed:Once(function()
                    win.Visible, mini.Visible = false, true
                end)
            end
        end
        hide.Activated:Connect(function() show(false) end)
        movable(title, win)
        movable(mini, mini, function() show(true) end)

        local search = round(new("TextBox", win, { Position = UDim2.fromOffset(12, 48), Size = UDim2.new(1, -148, 0, 44),
            BackgroundColor3 = C.row, PlaceholderText = "Cari fitur", PlaceholderColor3 = C.dim, ClearTextOnFocus = false,
            TextXAlignment = Enum.TextXAlignment.Left }))
        pad(search, 12, 0)
        local pause = button(win, { Position = UDim2.new(1, -128, 0, 48), Size = UDim2.fromOffset(116, 44),
            BackgroundColor3 = C.row, Text = "Pause semua" })

        local bar = round(new("Frame", win, { Position = UDim2.fromOffset(12, 104), Size = UDim2.new(1, -24, 0, 44),
            BackgroundColor3 = C.card }), 12)
        outline(bar)
        local nav = new("ScrollingFrame", bar, { BackgroundTransparency = 1, Position = UDim2.fromOffset(4, 4),
            Size = UDim2.new(1, -8, 1, -8), ScrollBarThickness = 0, CanvasSize = UDim2.new(),
            ScrollingDirection = Enum.ScrollingDirection.X })
        local nav_pill = round(new("Frame", nav, { Size = UDim2.fromOffset(84, 36), BackgroundColor3 = C.on }))

        -- CanvasGroup lets the whole page fade and slide on tab change
        local body = new("CanvasGroup", win, { BackgroundTransparency = 1, Position = UDim2.fromOffset(12, TOP - 36),
            Size = UDim2.new(1, -24, 1, -TOP + 24) })

        local grip = new("TextButton", win, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.fromScale(1, 1),
            Size = UDim2.fromOffset(24, 24), BackgroundTransparency = 1, Text = "◢", TextColor3 = C.dim, ZIndex = 5 })
        draggable(grip, function() return win.Size end, function(s, d)
            d = d / scale.Scale
            win.Size = UDim2.fromOffset(math.clamp(s.X.Offset + d.X, 340, 640), math.clamp(s.Y.Offset + d.Y, 300, 560))
        end)

        local window, tabs, switches, items = {}, {}, {}, {}
        local current, paused, resume = nil, false, {}

        pause.Activated:Connect(function()
            paused = not paused
            for _, name in ipairs({ "AUTO", "UPGRADE" }) do
                local s = switches[name]
                if s then
                    if paused then
                        resume[name] = s.get()
                        if resume[name] then s.set(false) end
                    elseif resume[name] then
                        s.set(true)
                    end
                end
            end
            pause.Text = paused and "Lanjutkan" or "Pause semua"
            tween(pause, 0.35, { BackgroundColor3 = paused and C.on or C.row, TextColor3 = paused and C.ink or C.text })
        end)
        search:GetPropertyChangedSignal("Text"):Connect(function()
            local q = string.lower(search.Text)
            for _, item in ipairs(items) do
                item.row.Visible = q == "" or string.find(item.key, q, 1, true) ~= nil
            end
        end)

        local function select(tab)
            if current == tab then return end
            local t = current and 0.46 or 0
            current = tab
            search.Text = ""
            for _, other in ipairs(tabs) do
                other.page.Visible = other == tab
                tween(other.button, t, { TextColor3 = other == tab and C.ink or C.dim })
            end
            local x = tab.button.Position.X.Offset
            tween(nav_pill, t, { Position = UDim2.fromOffset(x, 0) })
            local max = math.max(0, #tabs * 88 - 4 - nav.AbsoluteSize.X / scale.Scale)
            tween(nav, t, { CanvasPosition = Vector2.new(math.clamp((x - 130) * scale.Scale, 0, max * scale.Scale), 0) })
            body.GroupTransparency, body.Position = 1, UDim2.fromOffset(12, TOP - 20)
            tween(body, 0.44, { GroupTransparency = 0, Position = UDim2.fromOffset(12, TOP - 36) })
        end

        function window:addTab(name)
            local tab = {
                button = new("TextButton", nav, { Position = UDim2.fromOffset(#tabs * 88, 0), Size = UDim2.fromOffset(84, 36),
                    BackgroundTransparency = 1, Text = LABEL[name] or name, TextColor3 = C.dim, ZIndex = 2 }),
                page = scroller(body, { Size = UDim2.fromScale(1, 1), Visible = false }),
            }
            press(tab.button)
            stack(tab.page, 12)
            table.insert(tabs, tab)
            nav.CanvasSize = UDim2.fromOffset(#tabs * 88 - 4, 0)
            tab.button.Activated:Connect(function() select(tab) end)
            if not current then select(tab) end
            local cards = 0
            function tab:addGroup(heading)
                cards += 1
                local card = round(new("Frame", tab.page, { Size = UDim2.new(1, 0, 0, 0), LayoutOrder = cards,
                    AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C.card }), 12)
                outline(card)
                pad(card, 16, 12)
                stack(card, 4)
                new("TextLabel", card, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 28), Text = heading,
                    Font = Enum.Font.BuilderSansBold, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left })
                local group, order = {}, 0
                local function add(instance)
                    order += 1
                    instance.LayoutOrder, instance.Parent = order, card
                end
                -- .sr row: 40px icon tile, title, description, control on the right
                local function row(name_, hint)
                    local r = new("Frame", nil, { Size = UDim2.new(1, 0, 0, 60), BackgroundTransparency = 1 })
                    local tile = round(new("TextLabel", r, { Position = UDim2.fromOffset(0, 10), Size = UDim2.fromOffset(40, 40),
                        BackgroundColor3 = C.row, Text = string.upper(string.sub(name_, 1, 1)),
                        Font = Enum.Font.BuilderSansBold, TextSize = 16 }))
                    tile.ZIndex = 1
                    new("TextLabel", r, { BackgroundTransparency = 1, Position = UDim2.fromOffset(52, hint and 12 or 0),
                        Size = UDim2.new(1, -132, 0, hint and 18 or 60), Text = name_, TextSize = 15,
                        Font = Enum.Font.BuilderSansBold, TextXAlignment = Enum.TextXAlignment.Left,
                        TextTruncate = Enum.TextTruncate.AtEnd })
                    if hint then
                        new("TextLabel", r, { BackgroundTransparency = 1, Position = UDim2.fromOffset(52, 32),
                            Size = UDim2.new(1, -132, 0, 16), Text = hint, TextSize = 13, TextColor3 = C.dim,
                            TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
                    end
                    table.insert(items, { row = r, key = string.lower(name_ .. " " .. (hint or "")) })
                    add(r)
                    return r
                end
                function group:toggle(opt)
                    local short = string.gsub(opt.name, "^Kerja: ", "")
                    local r = row(short, DESC[short] or opt.hint)
                    local value = opt.value == true
                    if not skip[opt.name] and type(saved[opt.name]) == "boolean" then
                        value = saved[opt.name]
                        task.spawn(opt.onChange, value)
                    end
                    local pill = round(new("TextButton", r, { AnchorPoint = Vector2.new(1, 0.5),
                        Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(44, 26) }), 13)
                    local knob = round(new("Frame", pill, { Size = UDim2.fromOffset(20, 20) }), 10)
                    local function set(v, silent, instant)
                        value = v == true
                        local t = instant and 0 or 0.42
                        tween(pill, t, { BackgroundColor3 = value and C.on or C.row })
                        tween(knob, t, { Position = UDim2.fromOffset(value and 21 or 3, 3),
                            BackgroundColor3 = value and C.ink or C.dim })
                        if not silent then
                            keep(opt.name, value)
                            task.spawn(opt.onChange, value)
                        end
                    end
                    pill.Activated:Connect(function() set(not value) end)
                    set(value, true, true)
                    switches[opt.name] = { set = set, get = function() return value end }
                    return { instance = r, set = set }
                end
                function group:action(opt)
                    local r = row(opt.name)
                    local danger = opt.style == "danger"
                    local b = button(r, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0),
                        Size = UDim2.fromOffset(72, 36), Text = opt.label, BackgroundColor3 = danger and C.bad or C.row,
                        TextColor3 = danger and C.ink or C.text })
                    b.Activated:Connect(opt.onClick)
                    return { instance = r }
                end
                function group:custom(_, item)
                    add(item.instance)
                    return item
                end
                function group:block(_, item)
                    add(item.instance)
                    if item.instance:IsA("TextLabel") then
                        round(item.instance, 10)
                        pad(item.instance, 12, 8)
                    end
                    return item
                end
                return group
            end
            return tab
        end
        return window
    end
end

if env.JuraganUIDestroy then pcall(env.JuraganUIDestroy) end
if shared.__HyclonUI then pcall(shared.__HyclonUI) end
env.JuraganUIDestroy = UI.Destroy
local window = UI.createWindow({ title = "Juragan Kost" })

-- wrapping text row inside a group; returns a real TextLabel
local function line(group, search)
    local label = Instance.new("TextLabel")
    label.Size, label.AutomaticSize = UDim2.new(1, 0, 0, 18), Enum.AutomaticSize.Y
    label.BackgroundTransparency, label.BackgroundColor3 = 0.4, UI.Colors.field
    label.BorderSizePixel = 0
    label.TextColor3, label.TextSize, label.Font = Color3.new(1, 1, 1), 13, Enum.Font.BuilderSans
    label.TextWrapped, label.TextXAlignment = true, Enum.TextXAlignment.Left
    group:block(search, { instance = label })
    return label
end

local function add_log(console, message, color)
    return console.log(message, color)
end

-- both halves share one request queue: the server answers bare nil to overlapping calls
local busy = false
local function invoke(remote, ...)
    while busy do task.wait(0.05) end
    busy = true
    local reply = table.pack(pcall(remote.InvokeServer, remote, ...))
    busy = false
    return table.unpack(reply, 1, reply.n)
end

env.JKStats = { income = 0, spent = 0, Tagih = 0, Repair = 0, Calon = 0, since = os.clock() }
local stats = env.JKStats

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
    local job_on = {} -- per-job switches of AUTO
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

    local auto_tab, calon_tab = window:addTab("Utama"), window:addTab("Calon")
    local repair_tab, log_tab = window:addTab("Repair"), window:addTab("Log")
    local main_group = auto_tab:addGroup("Sambut")
    local auto_switch = main_group:toggle({ name = "AUTO", hint = "sambut, tagih, perbaiki", icon = "bolt",
        onChange = function(v) if toggle_auto then toggle_auto(v) end end })
    main_group:toggle({ name = "TURBO", hint = "panggil pelamar sambil nagih", icon = "bolt",
        onChange = function(v) turbo = v end })
    local auto_button = line(main_group, "auto status")
    auto_button.Text = "AUTO: OFF"
    local calon_group = calon_tab:addGroup("Cek KTP")
    verdict = line(calon_group, "verdict ktp")
    verdict.Text = "waiting for applicant"

    status = Instance.new("TextLabel") -- internal errors only, not shown
    local log_group = log_tab:addGroup("Log auto")
    local log_console = log_group:custom("log auto", UI.console(200))
    local panels = {
        Repair = repair_tab:addGroup("Riwayat repair"):custom("repair", UI.console(210)),
    }
    -- applicant board: the one being checked waits on top, then slides into its column
    local board = Instance.new("Frame")
    board.Size, board.BackgroundTransparency = UDim2.new(1, 0, 0, 270), 1
    calon_tab:addGroup("Calon penghuni"):custom("calon", { instance = board })
    local tweens = game:GetService("TweenService")
    local function make(class, parent, props)
        local o = Instance.new(class)
        if o:IsA("GuiObject") then o.BorderSizePixel = 0 end
        for k, v in pairs(props) do o[k] = v end
        o.Parent = parent
        return o
    end
    local function round(o, r) make("UICorner", o, { CornerRadius = UDim.new(0, r) }) return o end
    local function text(parent, message, x, y, right, size, color, font)
        return make("TextLabel", parent, { BackgroundTransparency = 1, Position = UDim2.fromOffset(x, y),
            Size = UDim2.new(1, -x - right, 0, size + 4), Text = message, TextSize = size, TextColor3 = color,
            Font = font or Enum.Font.Gotham, TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd })
    end
    local function person(parent, name, detail, user, color)
        local card = round(make("Frame", parent, { Size = UDim2.new(1, 0, 0, 52), BackgroundColor3 = UI.Colors.row }), 10)
        local face = round(make("ImageLabel", card, { Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(36, 36),
            BackgroundColor3 = UI.Colors.field, Image = user and
                ("rbxthumb://type=AvatarHeadShot&id=" .. tostring(user) .. "&w=48&h=48") or "" }), 18)
        make("UIStroke", face, { Color = color, Thickness = 1.5 })
        text(card, name, 52, 8, 6, 12, UI.Colors.text, Enum.Font.GothamBold)
        text(card, detail, 52, 27, 6, 10, color, Enum.Font.GothamMedium)
        return card
    end

    local slot = round(make("Frame", board, { Size = UDim2.new(1, 0, 0, 60), BackgroundColor3 = UI.Colors.bg }), 12)
    make("UIPadding", slot, { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4),
        PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) })
    local idle = make("TextLabel", slot, { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1),
        Text = "Antrean kosong", TextSize = 12, TextColor3 = UI.Colors.dim, Font = Enum.Font.Gotham })
    local queued
    local function clear_queue()
        if queued then queued:Destroy() queued = nil end
        idle.Visible = true
    end
    local function queue_card(name, user)
        clear_queue()
        idle.Visible = false
        queued = person(slot, name, "ANTREAN • lagi dicek", user, Color3.fromRGB(250, 190, 60))
    end

    local function column(right, heading, color)
        local panel = round(make("Frame", board, { BackgroundColor3 = UI.Colors.bg,
            Position = UDim2.new(right and 0.5 or 0, right and 4 or 0, 0, 68), Size = UDim2.new(0.5, -4, 1, -68) }), 12)
        make("Frame", panel, { Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -20, 0, 2), BackgroundColor3 = color })
        text(panel, heading, 10, 10, 40, 11, color, Enum.Font.GothamBold)
        local count = round(make("TextLabel", panel, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8),
            Size = UDim2.fromOffset(28, 18), BackgroundColor3 = UI.Colors.row, Text = "0", TextSize = 11,
            TextColor3 = color, Font = Enum.Font.GothamBold }), 9)
        local body = make("ScrollingFrame", panel, { BackgroundTransparency = 1, Position = UDim2.fromOffset(6, 34),
            Size = UDim2.new(1, -12, 1, -40), ScrollBarThickness = 0, CanvasSize = UDim2.new(),
            AutomaticCanvasSize = Enum.AutomaticSize.Y })
        make("UIListLayout", body, { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })
        return { body = body, count = count, color = color, total = 0, cards = {} }
    end
    local passed = column(false, "LOLOS", UI.Colors.on)
    local refused = column(true, "DITOLAK", UI.Colors.bad)

    local function add_card(accept, name, detail, user)
        local side = accept and passed or refused
        side.total += 1
        side.count.Text = tostring(side.total)
        local order = -side.total
        local function settle()
            local card = person(side.body, name, detail .. " • " .. os.date("%H:%M"), user, side.color)
            card.LayoutOrder = order
            table.insert(side.cards, card)
            if #side.cards > 30 then table.remove(side.cards, 1):Destroy() end
        end
        local moving = queued
        if not moving or board.AbsoluteSize.Y <= 0 then
            clear_queue()
            settle()
            return
        end
        queued = nil
        idle.Visible = true
        -- AbsolutePosition is in screen pixels, so undo the window's UIScale
        local factor = board.AbsoluteSize.Y / board.Size.Y.Offset
        local function inside(item) return (item.AbsolutePosition - board.AbsolutePosition) / factor end
        local from, to = inside(moving), inside(side.body)
        local width = moving.AbsoluteSize.X / factor
        moving.Parent, moving.ZIndex = board, 5
        moving.Position, moving.Size = UDim2.fromOffset(from.X, from.Y), UDim2.fromOffset(width, 52)
        local slide = tweens:Create(moving, TweenInfo.new(0.45, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
            { Position = UDim2.fromOffset(to.X, to.Y), Size = UDim2.fromOffset(side.body.AbsoluteSize.X / factor, 52) })
        slide.Completed:Once(function()
            moving:Destroy()
            settle()
        end)
        slide:Play()
    end

    local function set_line(name, message)
        local entry = os.date("%H:%M:%S ") .. name .. " " .. message
        add_log(log_console, entry)
        if panels[name] then add_log(panels[name], entry) end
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
    for _, obj in ipairs(game:GetDescendants()) do pcall(watch, obj) end
    table.insert(connections, game.DescendantAdded:Connect(function(obj) pcall(watch, obj) end))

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
    if hookfunction then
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

    -- KostChanged and replies carry only some rooms at times, so merge them
    local function remember(state)
        if type(state) ~= "table" or type(state.Rooms) ~= "table" then return end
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
    if getgc then
        task.spawn(function()
            while active do
                pcall(scan_rooms)
                task.wait(15)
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

    -- live repair queue: unhappiest tenant first, same order broken_room() picks
    local queue_label = line(repair_tab:addGroup("Antrean repair"), "antrean repair")
    local current_repair
    task.spawn(function()
        while active do
            local waiting_rooms = {}
            for number, data in pairs(rooms) do
                if number ~= current_repair and data ~= from_memory[number] and data.Tenant and data.Tenant.Broken then
                    table.insert(waiting_rooms, { number, tonumber(data.Tenant.Happy) or 100 })
                end
            end
            table.sort(waiting_rooms, function(x, y) return x[2] < y[2] end)
            local names = {}
            for _, item in ipairs(waiting_rooms) do table.insert(names, "Kamar " .. item[1]) end
            queue_label.Text = string.format("Dikerjain: %s\nAntre (%d): %s",
                current_repair and ("Kamar " .. current_repair) or "-", #names,
                #names > 0 and table.concat(names, ", ") or "kosong")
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
    local busy = {}
    local function locked(name, id, job)
        while busy[name] and running(id) do task.wait(0.2) end
        if not running(id) then return end
        busy[name] = true
        local ok, err = pcall(job)
        busy[name] = false
        if not ok then error(err, 0) end
    end

    local asked_at = 0
    local JOBS = { "Nimbrung", "Tur tamu", "Maling", "Tagih", "Repair", "Sampah kamar & paket", "Sampah halaman", "Calon" }
    local job_group = auto_tab:addGroup("Kerjaan AUTO")
    for _, name in ipairs(JOBS) do
        job_on[name] = true
        job_group:toggle({ name = "Kerja: " .. name, value = true, onChange = function(v) job_on[name] = v end })
    end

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
        function(id) -- room trash and parcels share the player's hands
            if urgent() then return end
            locked("hands", id, function()
                local dirty = room_trash()
                if dirty then
                    binned[dirty] = os.clock()
                    auto_button.Text = "AUTO: ON - sampah kamar " .. dirty
                    local reply = request(id, "Errand", { Do = "Bin", Id = dirty })
                    if running(id) and type(reply) == "table" then dump(id) end
                elseif #prompts("Buang sampah") > 0 and os.clock() - (binned.dump or -999) > 20 then
                    dump(id)
                end
            end)
            locked("hands", id, function()
                if os.clock() - parcel_at > 3 then
                    local take, deliver = find_prompt("Angkat paket"), find_prompt("Antar paket")
                    if take or deliver then parcel(id, take, deliver) end
                end
            end)
        end,
        function(id) -- loose trash
            if urgent() then return end
            if trash_visible() and os.clock() - cleaned_at > 4 then clean(id) end
        end,
        function(id) -- applicants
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
                for _, key in ipairs(QUESTIONS) do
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
            task.wait(1)
            local result = request(id, "Decide", { Marks = {}, Accept = accept })
            if running(id) and type(result) ~= "table" then
                task.wait(3)
                result = request(id, "Decide", { Marks = {}, Accept = accept })
            end
            if not running(id) then return end
            if type(result) ~= "table" then clear_queue() set_line("Pelamar", "Decide gagal, lewati") waiting = false return end
            if result.Correct ~= true then stop("wrong verdict: send log") return end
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
            task.spawn(function()
                while running(id) do
                    local ok, err = true, nil
                    if job_on[JOBS[index]] then ok, err = pcall(lane, id) end
                    if not ok and running(id) then stop(tostring(err)) end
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
    local party, next_try = false, {}
    main_group:toggle({ name = "PESTA", hint = "butuh Taman Festival", icon = "bolt",
        onChange = function(v) party = v end })
    local function party_round()
        local config = require(game:GetService("ReplicatedStorage").Shared.Config.Rooms)
        local ok, _, state = invoke(remote, "State")
        if not ok or type(state) ~= "table" then return end
        local found = false
        for _, lot in pairs(state.Lots or {}) do
            if not lot.Sport and (lot.Garden or 0) >= #config.Garden then
                found = true
                if party and active and os.clock() >= (next_try[lot.Id] or 0) then
                    next_try[lot.Id] = os.clock() + 60
                    local sent, result, after = invoke(remote, "Party", { Lot = lot.Id })
                    if sent and type(result) == "table" then
                        stats.income += tonumber(result.Money) or 0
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
            if party and remote then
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
    main_group:toggle({ name = "Anti AFK", hint = "biar nggak ditendang", icon = "bolt", value = true,
        onChange = function(v) anti_afk = v end })
    table.insert(connections, game:GetService("Players").LocalPlayer.Idled:Connect(function()
        if not anti_afk then return end
        local virtual = game:GetService("VirtualUser")
        virtual:CaptureController()
        virtual:ClickButton2(Vector2.zero)
    end))
    local summary = line(auto_tab:addGroup("Ringkasan sesi"), "ringkasan")
    task.spawn(function()
        local function rp(n)
            local digits = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1."):reverse():gsub("^%.", "")
            return "Rp" .. digits
        end
        while active do
            local hours = math.max(os.clock() - stats.since, 60) / 3600
            summary.Text = string.format("Masuk %s (%s/jam)\nUpgrade %s\nTagih %d • Repair %d • Calon %d",
                rp(stats.income), rp(stats.income / hours), rp(stats.spent), stats.Tagih, stats.Repair, stats.Calon)
            task.wait(5)
        end
    end)
end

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
    local staff_pct, hired, hired_at = 5, 0, 0 -- hire only when the price is within this % of cash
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

    local tab = window:addTab("Upgrade", "arrows")
    local main_group = tab:addGroup("Upgrade")
    main_group:toggle({ name = "UPGRADE", hint = "beli otomatis", icon = "arrows", onChange = function(v) on = v end })
    local status = line(main_group, "status")
    status.Text = "siap"
    local income = line(main_group, "income")
    income.Text = "income: nunggu data"
    main_group:custom("sisain uang", UI.stepper({ title = "Sisain (jt)", min = 0, max = 1000, step = 1,
        value = reserve / 1000000, onChange = function(v) reserve = v * 1000000 end }))

    local option_group = tab:addGroup("Kamar & lahan")
    option_group:toggle({ name = "Lantai", icon = "Part", value = floor_on, onChange = function(v) floor_on = v end })
    option_group:toggle({ name = "Kamar", icon = "window", value = room_on, onChange = function(v) room_on = v end })
    option_group:toggle({ name = "Taman dulu", hint = "buat buka PESTA", icon = "Part",
        onChange = function(v) garden_first = v end })
    option_group:toggle({ name = "Beli lahan", hint = "lahan baru di sebelah", icon = "Part",
        onChange = function(v) land_on = v end })
    option_group:toggle({ name = "Fasilitas", icon = "Settings", value = facility_on, onChange = function(v) facility_on = v end })
    local staff_label = line(option_group, "staf")
    local item_group = tab:addGroup("Barang kamar")
    for _, item in ipairs({ "Kasur", "Lemari", "Meja", "Pendingin", "Mandi", "Interior", "Eksterior" }) do
        item_group:toggle({ name = item, value = true, onChange = function(v) wanted[item] = v end })
    end
    option_group:block("staf persen", UI.segmented({ "OFF", "3%", "5%" }, 3, function(i)
        staff_pct = ({ 0, 3, 5 })[i]
        staff_label.Text = "STAF " .. (staff_pct > 0 and (staff_pct .. "%") or "OFF") .. " (" .. hired .. ")"
    end))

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
        staff_label.Text = string.format("STAF %s (%d)", staff_pct > 0 and (staff_pct .. "%") or "OFF", hired)
    end
    show_staff()

    local lines, last = {}, nil
    local log_group = tab:addGroup("Log upgrade")
    local upgrade_console
    log_group:action({ name = "Copy log upgrade", icon = "text", label = "Copy", onClick = function()
        if setclipboard then setclipboard(table.concat(lines, "\n")) end
    end })
    upgrade_console = log_group:custom("log upgrade", UI.console(160))
    local function log(text)
        if text == last then return end -- no repeats while nothing changes
        last = text
        table.insert(lines, os.date("%H:%M:%S ") .. text)
        if #lines > 60 then table.remove(lines, 1) end
        add_log(upgrade_console, lines[#lines])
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
        if not getgc or os.clock() - scanned_at < 15 then return end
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
            income.Text = string.format("Rp%.2fjt/bulan, %d/%d kamar isi", total / 1000000, filled, count)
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
            if (job.count or 0) < MAX_STAFF and os.clock() >= job.wait and (not best or job.price < best.price) then best = job end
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
        -- floors first: no new rooms while any lot can still go up (and wasn't just refused)
        local floor_pending
        for _, id in ipairs(order) do
            local lot = lots[id]
            if floor_on and not lot.Sport and config.FloorCost[lot.Floors + 1]
                and os.clock() >= (waits["Floor" .. id] or 0) then
                floor_pending = floor_pending or id
            end
        end
        if floor_pending and not held then
            log(string.format("KAMAR BARU ditahan: lantai lahan %d masih bisa naik", floor_pending))
        end
        held = floor_pending ~= nil
        for _, id in ipairs(order) do
            local lot = lots[id]
            local function ready(key) return os.clock() >= (waits[key .. id] or 0) end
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
                if room_on and not floor_pending and not room_added and ready("Open") then
                    local ok, next_id = pcall(rules.nextRoom, rooms, lots, id)
                    if ok and next_id then
                        room_added = true
                        add(750000 / (room_price + 2700000), room_price, function()
                            if cash - room_price < reserve then
                                status.Text = "nabung kamar lahan " .. id .. ", kurang " .. rp(room_price + reserve - cash)
                            else
                                open_room(id, room_price)
                            end
                        end, "bangun kamar lahan " .. id, 300000)
                    end
                end
                if floor_on and ready("Floor") and config.FloorCost[lot.Floors + 1] then
                    lot_buy("Floor", 0, rules.floorCost(id, lot.Floors + 1))
                end
            end
            if facility_on or garden_first then
                for _, key in ipairs(facility_on and { "Parking", "Laundry", "Garden" } or { "Garden" }) do
                    -- parking sits on the front lot of a group, laundry on its service lot
                    local home = key == "Parking" and layout.frontLot(id) or key == "Laundry" and layout.serviceLot(id) or id
                    local level = tonumber(lot[key])
                    local next_level = home == id and level and config[key][level + 1]
                    if next_level and ready(key) then lot_buy(key, nil, next_level.Cost) end
                end
            end
        end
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

    local function add_land(add)
        if not (land_on and config and rules and layout) then return end
        local owned = 0
        for _ in pairs(lots) do owned += 1 end
        local ok, price = pcall(rules.lotCost, owned)
        if not ok or not price then return end
        for id = 1, layout.LotCount do
            if not lots[id] and os.clock() >= (waits["BuyLot" .. id] or 0) then
                for near, lot in pairs(lots) do
                    if not lot.Sport and layout.adjacent(near, id) then
                        add(nil, price, function()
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
                if price and wanted[item] ~= false and os.clock() >= (blocked[id .. item] or 0) then
                    local gain = gains[item .. level]
                    -- an empty room earns nothing yet, so its upgrades count for half
                    add(gain and gain / price * (room.Tenant and 1 or 0.5), price, function()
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
        add_lot_buys(add) -- rooms, floors and lot upgrades on every lot you own
        add_land(add)
        for _, c in ipairs(list_) do
            if (c.name:find("^Floor") or garden_first and c.name:find("^Garden ") or c.name:find("^LahanBaru")) and cash - c.price >= reserve then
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
        -- stepping stone: if a cheaper buy pays itself back within the wait for the target,
        -- buying it first reaches the target sooner
        local short = best and best.price + reserve - cash or 0
        if short > 0 and total > 0 then
            local wait, step = short / total, nil -- in rent periods
            for _, c in ipairs(list_) do
                if c ~= best and c.real and cash - c.price >= reserve and 1 / c.ratio <= wait
                    and (not step or c.ratio > step.ratio) then step = c end
            end
            if step then
                log(string.format("SAMBIL NUNGGU %s: beli %s %s dulu", best.name, step.name, rp(step.price)))
                return step
            end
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

    task.spawn(function()
        while alive do
            if on then
                scan_rooms()
                local seen = 0
                for _ in pairs(rooms) do seen += 1 end
                local count_lots = 0
                for _ in pairs(lots) do count_lots += 1 end
                if seen .. "/" .. count_lots ~= reported then
                    reported = seen .. "/" .. count_lots
                    log("LAHAN KEBACA: " .. count_lots .. ", KAMAR KEBACA: " .. seen .. (getgc and "" or " (executor nggak punya getgc)"))
                end
                if not cash or not synced or not next(rooms) then
                    status.Text = "nunggu data game..."
                else
                    local before = cash
                    if not try_hire() then
                        local target = decide()
                        if target then target.run() else status.Text = "nggak ada yang bisa dibeli" end
                    end
                    stats.spent += math.max(0, before - cash)
                end
            end
            show_income()
            task.wait(0.8)
        end
    end)
end

task.spawn(start_spy)
task.spawn(start_upgrade)

window:addTab("Script", "Settings"):addGroup("Script"):action({ name = "Matikan semua", icon = "ban",
    label = "Tutup", style = "danger", onClick = function()
        if env.SpyUnload then pcall(env.SpyUnload) end
        if env.AutoUpgradeUnload then pcall(env.AutoUpgradeUnload) end
        UI.Destroy()
    end })
