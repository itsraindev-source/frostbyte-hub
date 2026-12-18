--================================================================--
-- FrostByte Hub // Rivals
-- Standard UNC script. Paste into executor.
--
-- DEFAULT KEYS (rebind in CONFIG at bottom):
--   RightShift = toggle menu
--   E          = aimbot
--   Q          = silent-ish aim (camera write mode off - mouse only)
--   C          = backstab
--   X          = hitbox expander
--   B          = ESP master
--   G          = skeleton ESP
--   V          = spinbot
--   N          = fly
--   M          = fullbright / no fog
--   Z          = walkspeed
--   H          = auto knife (M1 in melee range)
--   J          = knife-user ESP tags
--   K          = knife proximity alert
--   END        = unload
--
-- Everything is OFF by default. Enable what you want, then SAVE.
--================================================================--

local FB = getgenv().FB or {}
getgenv().FB = FB

local Players    = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS        = game:GetService("UserInputService")
local RS         = game:GetService("ReplicatedStorage")
local Lighting   = game:GetService("Lighting")
local Workspace  = game:GetService("Workspace")
local HttpService= game:GetService("HttpService")
local LP         = Players.LocalPlayer
print("[FrostByte] Hub script executing...")

local Camera = Workspace.CurrentCamera

--================================================================--
-- UTILS
--================================================================--
local function safe(fn, ...) local ok, r = pcall(fn, ...); return ok and r or nil end
local function v3(x,y,z) return Vector3.new(x,y,z) end

local function keycode(name, fallback)
    local ok, kc = pcall(function() return Enum.KeyCode[name] end)
    return (ok and kc) or fallback
end

local function getRoot(char)
    return char and char:FindFirstChild("HumanoidRootPart")
end
local function getHum(char)
    return char and char:FindFirstChildOfClass("Humanoid")
end

local function isEnemy(player)
    -- Rivals teams: check Player.Team first, then TeamColor, then attributes
    if player == LP then return false end
    if player.Team and LP.Team and player.Team == LP.Team then return false end
    if player.TeamColor ~= LP.TeamColor and player.TeamColor ~= BrickColor.new("White") then
        -- different non-white team color = enemy; same = teammate
        if player.TeamColor == LP.TeamColor then return false end
    end
    local t1 = player:GetAttribute("Team") or player:GetAttribute("team")
    local t2 = LP:GetAttribute("Team") or LP:GetAttribute("team")
    if t1 and t2 and t1 == t2 then return false end
    return true
end

--================================================================--
-- CONFIG
--================================================================--
FB.Config = FB.Config or {
    Aimbot        = false,
    AimKey        = "E",
    AimSmooth     = 0.15,     -- 0 = instant, 1 = very slow
    AimFOV        = 150,      -- pixels
    AimRange      = 800,      -- studs
    AimPredict    = 0.10,     -- seconds of velocity lead
    AimBone       = "Head",   -- Head / HitboxHead / HitboxHeadSmall / Torso
    AimWallcheck  = true,
    AimSticky     = false,
    AimHumanize   = true,

    Backstab      = false,
    BackstabKey   = "C",
    BackstabReach = 14,       -- studs - how far it reaches to get behind
    BackstabAuto  = true,     -- auto heavy (M2) attack
    BackstabOrbit = false,    -- circle behind instead of snap
    BackstabBlink= false,     -- return to origin after the stab
    BackstabSmooth= false,    -- glide into position instead of snapping

    AutoKnife     = false,    -- auto light attack (M1) in melee range
    KnifeAimAssist= false,    -- aimbot engages automatically with knife out
    KnifeESP      = false,    -- mark players wielding knives
    KnifeAlert    = false,    -- warn when an armed knife is close

    HitboxExpand  = false,
    HitboxScale   = 1.6,

    ESP           = false,
    SkeletonESP   = false,
    ESPMaxDist    = 600,

    Spinbot       = false,
    Fly           = false,
    FlySpeed      = 60,
    WalkSpeed     = false,
    WalkSpeedVal  = 24,
    Fullbright    = false,

    UnloadKey     = "End",
}

local CONFIG_PATH = "FrostByteHub.json"

local function saveConfig()
    pcall(function()
        if not isfolder("FrostByte") then makefolder("FrostByte") end
        writefile("FrostByte/"..CONFIG_PATH, HttpService:JSONEncode(FB.Config))
    end)
end
local function loadConfig()
    pcall(function()
        if isfile and isfile("FrostByte/"..CONFIG_PATH) then
            local data = HttpService:JSONDecode(readfile("FrostByte/"..CONFIG_PATH))
            for k,v in pairs(data) do FB.Config[k] = v end
        end
    end)
end
loadConfig()

local aimKeyCode    = keycode(FB.Config.AimKey, Enum.KeyCode.E)
local stabKeyCode   = keycode(FB.Config.BackstabKey, Enum.KeyCode.C)
local unloadKeyCode = keycode(FB.Config.UnloadKey, Enum.KeyCode.End)

--================================================================--
-- WEAPON DETECTION (Rivals viewmodels)
--   Workspace.ViewModels.FirstPerson children: "Player - Weapon - Skin"
--================================================================--
local function getWeaponName()
    local ok, name = pcall(function()
        local vm = Workspace:FindFirstChild("ViewModels")
        local fp = vm and vm:FindFirstChild("FirstPerson")
        if not fp then return "" end
        local prefix = LP.Name .. " - "
        for _, m in ipairs(fp:GetChildren()) do
            local n = m.Name
            if n:sub(1, #prefix):lower() == prefix:lower() then
                local rest = n:sub(#prefix + 1)
                local dash = rest:find(" - ", 1, true)
                return dash and rest:sub(1, dash-1) or rest
            end
        end
        return ""
    end)
    return ok and name or ""
end

local KNIFE_WORDS = {"knife","blade","dagger","karambit","kunai","cleaver","melee"}
local function weaponIsKnife(w)
    w = (w or ""):lower()
    for _,k in ipairs(KNIFE_WORDS) do if w:find(k,1,true) then return true end end
    return false
end
local function isKnifeWeapon()
    return weaponIsKnife(getWeaponName())
end

--================================================================--
-- ALL-PLAYER WEAPON DETECTION
--   Rivals viewmodels exist per-player ("Name - Weapon - Skin").
--   Scan ViewModels descendants once per second -> weapon per player.
--================================================================--
FB.playerWeapons = FB.playerWeapons or {}
local lastWeaponScanAll = 0

local function scanAllWeapons()
    FB.playerWeapons = {}
    pcall(function()
        local vm = Workspace:FindFirstChild("ViewModels")
        if not vm then return end
        for _, d in ipairs(vm:GetDescendants()) do
            -- "PlayerName - Weapon Name - Skin"
            local pn, wn = d.Name:match("^(.-) %- (.-) %- .-$")
            if not pn then
                pn, wn = d.Name:match("^(.-) %- (.-)$")
            end
            if pn and wn then
                local pl = Players:FindFirstChild(pn)
                if pl then FB.playerWeapons[pl] = wn end
            end
        end
    end)
    -- fallback: local first-person viewmodel
    FB.playerWeapons[LP] = getWeaponName()
end

local PROJECTILE_WORDS = {"rpg","grenade","bow","crossbow","slingshot","paintball","rocket","launcher","cannon"}
local function isProjectileWeapon()
    local w = getWeaponName():lower()
    for _,k in ipairs(PROJECTILE_WORDS) do if w:find(k,1,true) then return true end end
    return false
end

--================================================================--
-- PLAYER CACHE
--================================================================--
local function getPlayers()
    local out = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LP then
            local char = p.Character
            local hum  = getHum(char)
            local root = getRoot(char)
            if char and hum and root and hum.Health > 0 then
                out[#out+1] = {
                    player = p, char = char, hum = hum, root = root,
                    head  = char:FindFirstChild("Head"),
                    hitH  = char:FindFirstChild("HitboxHead") or char:FindFirstChild("HitboxHeadSmall") or char:FindFirstChild("PhysicalHitboxHead"),
                    hitB  = char:FindFirstChild("HitboxBody") or char:FindFirstChild("HitboxBodySmall"),
                    pos   = root.Position,
                }
            end
        end
    end
    return out
end

--================================================================--
-- WALLCHECK (executor advantage: real raycasts)
--================================================================--
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.FilterDescendantsInstances = {LP.Character}
rayParams.IgnoreWater = true

local function wallcheckClear(fromPos, toPos)
    local dir = toPos - fromPos
    local dist = dir.Magnitude
    if dist < 0.1 then return true end
    local res = Workspace:Raycast(fromPos, dir, rayParams)
    return res == nil
end

--================================================================--
-- AIMBOT
--================================================================--
local aimTarget = nil
local screenCenter = nil

local function getAimPoint(t)
    local boneName = FB.Config.AimBone
    local part
    if boneName == "HitboxHead" then part = t.hitH or t.head
    elseif boneName == "HitboxBody" then part = t.hitB or t.char:FindFirstChild("UpperTorso") or t.char:FindFirstChild("Torso")
    elseif boneName == "Torso" then part = t.char:FindFirstChild("UpperTorso") or t.char:FindFirstChild("Torso")
    else part = t.head end
    if not part then part = t.head end
    if not part then return nil end
    local pos = part.Position
    -- velocity prediction
    local vel = t.root.AssemblyLinearVelocity
    local lead = FB.Config.AimPredict
    if isProjectileWeapon() then
        local dist = (pos - Camera.CFrame.Position).Magnitude
        lead = lead + math.min(dist / 3000, 0.35) -- rough TOF for slow projectiles
    end
    pos = pos + vel * lead
    -- slight up-lean for headshot stability
    if boneName ~= "HitboxBody" and boneName ~= "Torso" then pos = pos + v3(0, 0.15, 0) end
    return pos
end

local function w2s(pos)
    local v = Camera:WorldToViewportPoint(pos)
    if v.Z <= 0 then return nil end
    return Vector2.new(v.X, v.Y), v.Z
end

local humanSeed = 0
local function humanOffset()
    if not FB.Config.AimHumanize then return 0,0 end
    humanSeed = (humanSeed * 1103515245 + 12345) % 2147483648
    local a = (humanSeed / 2147483648 - 0.5) * 1.4
    humanSeed = (humanSeed * 1103515245 + 12345) % 2147483648
    local b = (humanSeed / 2147483648 - 0.5) * 1.4
    return a, b
end

local function doAimbot()
    if not FB.Config.Aimbot then aimTarget = nil return end
    local keyDown = UIS:IsKeyDown(aimKeyCode)
    if not keyDown and not (FB.Config.KnifeAimAssist and isKnifeWeapon()) then
        aimTarget = nil return
    end
    screenCenter = screenCenter or Vector2.new(Camera.ViewportSize.X/2, Camera.ViewportSize.Y/2)

    local myPos = getRoot(LP.Character) and getRoot(LP.Character).Position or v3()
    local best, bestD = nil, FB.Config.AimFOV

    for _, t in ipairs(getPlayers()) do
        if isEnemy(t.player) then
            local d = (t.pos - myPos).Magnitude
            if d <= FB.Config.AimRange then
                local aimPos = getAimPoint(t)
                if aimPos then
                    local sp, depth = w2s(aimPos)
                    if sp then
                        if FB.Config.AimWallcheck and not wallcheckClear(Camera.CFrame.Position, aimPos) then
                            -- skip walled targets
                        else
                            local md = (sp - screenCenter).Magnitude
                            if md < bestD then bestD = md best = {t=t, sp=sp, pos=aimPos} end
                        end
                    end
                end
            end
        end
    end

    if not best then aimTarget = nil return end
    aimTarget = best

    local ha, hb = humanOffset()
    local tx = best.sp.X + ha
    local ty = best.sp.Y + hb
    local dx = tx - screenCenter.X
    local dy = ty - screenCenter.Y

    -- exponential smoothing toward target
    local sm = math.clamp(FB.Config.AimSmooth, 0, 0.95)
    local factor = 1 - sm
    if FB.Config.AimSticky and aimTarget and aimTarget.t then
        -- sticky: damp harder when close
        local dist = math.sqrt(dx*dx + dy*dy)
        if dist < 30 then factor = factor * 0.6 end
    end

    local mx = dx * factor
    local my = dy * factor
    if math.abs(mx) > 0.5 or math.abs(my) > 0.5 then
        if mousemoverel then mousemoverel(mx, my) end
    end
end

--================================================================--
-- BACKSTAB
--   Rivals server check: distance < reach AND attacker behind victim
--   (dot(attackDir, victimLookVector) <= -0.5). We satisfy both by
--   standing 1.5 studs behind their LookVector and copying facing.
--================================================================--
local stabReturnPos = nil   -- blink-back: where to return after the stab
local lastLightSwing = 0
local stabBusy = false

local function doBackstab()
    if stabBusy then return end
    local myRoot = getRoot(LP.Character)
    if not myRoot then return end

    -- blink return: restore origin one frame after the stab
    if stabReturnPos then
        myRoot.CFrame = CFrame.new(stabReturnPos)
        stabReturnPos = nil
        return
    end

    if not FB.Config.Backstab and not FB.Config.AutoKnife then return end
    if not isKnifeWeapon() then return end

    local myPos = myRoot.Position
    local reach = FB.Config.Backstab and FB.Config.BackstabReach or 5.5

    -- nearest enemy in reach
    local best, bestD = nil, reach
    for _, t in ipairs(getPlayers()) do
        if isEnemy(t.player) then
            local d = (t.pos - myPos).Magnitude
            if d < bestD then bestD = d best = t end
        end
    end
    if not best then return end

    -- AUTO KNIFE: plain M1 swings whenever an enemy is in melee range
    local stabKeyDown = UIS:IsKeyDown(stabKeyCode)
    if FB.Config.AutoKnife and not (FB.Config.Backstab and stabKeyDown) then
        if bestD < 5.5 and tick() - lastLightSwing > 0.62 and mouse1press then
            stabBusy = true
            lastLightSwing = tick()
            mouse1press(); task.wait(0.1); mouse1release()
            stabBusy = false
        end
        return
    end

    -- backstab requires the key (hold or toggle-style press)
    if not stabKeyDown then return end
    local prePos = myRoot.CFrame.Position -- blink origin BEFORE we move

    -- stand behind them: opposite their LookVector, same facing direction
    local look = best.root.CFrame.LookVector
    local behindPos = best.pos - look * 1.5
    behindPos = Vector3.new(behindPos.X, best.pos.Y, behindPos.Z)

    if FB.Config.BackstabOrbit then
        -- slow orbit keeps it looking less like a teleport
        local ang = (tick() * 2) % (math.pi * 2)
        local off = Vector3.new(math.cos(ang), 0, math.sin(ang)) * 2.0
        behindPos = best.pos - look * 1.5 + off
    end

    local idealCF = CFrame.new(behindPos, behindPos + look)

    if FB.Config.BackstabSmooth then
        -- glide into position; only attack once basically there
        local cur = myRoot.CFrame.Position
        if (cur - behindPos).Magnitude > 0.4 then
            myRoot.CFrame = CFrame.new(cur:Lerp(behindPos, 0.45), behindPos + look)
            myRoot.AssemblyLinearVelocity = v3(0,0,0)
            return
        end
        myRoot.CFrame = idealCF
    else
        myRoot.CFrame = idealCF
    end
    myRoot.AssemblyLinearVelocity = v3(0,0,0)

    -- auto attack: heavy (M2) is the backstab, 150 dmg instakill
    if FB.Config.BackstabAuto and bestD < 7.5 then
        stabBusy = true
        local origin = FB.Config.BackstabBlink and prePos or nil
        if mouse2press then
            mouse2press()
            task.wait(0.12)
            mouse2release()
        elseif mouse1press then
            mouse1press()
            task.wait(0.12)
            mouse1release()
        end
        if origin then stabReturnPos = origin end
        task.wait(1.25) -- heavy cooldown
        stabBusy = false
    end
end

--================================================================--
-- HITBOX EXPANDER
--   Client-side size write. NOTE: Rivals server-validates hits, so
--   this mainly helps YOUR aimbot/targeting + any client-side checks.
--================================================================--
local hitboxOriginals = {}
local function doHitboxExpand()
    if not FB.Config.HitboxExpand then
        -- restore
        for part, orig in pairs(hitboxOriginals) do
            pcall(function() if part and part.Parent then part.Size = orig end end)
        end
        hitboxOriginals = {}
        return
    end
    local scale = FB.Config.HitboxScale
    for _, t in ipairs(getPlayers()) do
        for _, part in ipairs({t.hitH, t.hitB, t.head, t.char:FindFirstChild("UpperTorso"), t.char:FindFirstChild("Torso")}) do
            if part and part:IsA("BasePart") then
                if not hitboxOriginals[part] then hitboxOriginals[part] = part.Size end
                local orig = hitboxOriginals[part]
                part.Size = Vector3.new(orig.X*scale, orig.Y*scale, orig.Z*scale)
            end
        end
    end
end

--================================================================--
-- ESP (Drawing library)
--================================================================--
local hasDrawing = typeof(Drawing) ~= "nil"
local espObjects = {}

local function makeText(text, size, col)
    if not hasDrawing then return nil end
    local d = Drawing.new("Text")
    d.Text = text; d.Size = size; d.Color = col; d.Outline = true; d.Center = true
    d.Visible = false
    return d
end
local function makeBox()
    if not hasDrawing then return nil end
    local d = Drawing.new("Square")
    d.Thickness = 1; d.Filled = false; d.Visible = false
    return d
end
local function makeLine()
    if not hasDrawing then return nil end
    local d = Drawing.new("Line")
    d.Thickness = 1; d.Visible = false
    return d
end

local ESP_COL = Color3.fromRGB(110, 198, 255)
local HP_COL  = Color3.fromRGB(80, 255, 120)

local function drawESP()
    if not FB.Config.ESP or not hasDrawing then return end
    -- ensure pool
    for i = 1, 30 do
        if not espObjects[i] then
            espObjects[i] = {
                box = makeBox(), name = makeText("", 13, ESP_COL),
                dist = makeText("", 12, ESP_COL), hp = makeLine(),
                tag = makeText("", 12, Color3.fromRGB(255, 90, 90)),
                skel = {}
            }
            for j = 1, 14 do espObjects[i].skel[j] = makeLine() end
        end
    end

    local myPos = getRoot(LP.Character) and getRoot(LP.Character).Position or v3()
    local idx = 0

    for _, t in ipairs(getPlayers()) do
        if isEnemy(t.player) and (t.pos - myPos).Magnitude <= FB.Config.ESPMaxDist then
            idx = idx + 1
            if idx > 30 then break end
            local e = espObjects[idx]
            local headPos = (t.head and t.head.Position) or (t.pos + v3(0,3,0))
            local footPos = t.pos - v3(0,3,0)
            local hs, hd = w2s(headPos)
            local fs, fd = w2s(footPos)
            if hs and fs then
                local h = math.abs(fs.Y - hs.Y)
                local w = h * 0.5
                local x = hs.X - w/2
                local y = math.min(hs.Y, fs.Y)

                if e.box then e.box.Position = Vector2.new(x,y); e.box.Size = Vector2.new(w,h); e.box.Color = ESP_COL; e.box.Visible = true end
                if e.name then e.name.Position = Vector2.new(hs.X, y - 16); e.name.Text = t.player.Name; e.name.Visible = true end
                -- knife-user tag
                local wpn = FB.playerWeapons[t.player] or ""
                if FB.Config.KnifeESP and weaponIsKnife(wpn) then
                    if e.tag then e.tag.Position = Vector2.new(hs.X, y - 32); e.tag.Text = "KNIFE"; e.tag.Visible = true end
                elseif e.tag then e.tag.Visible = false end
                local dd = math.floor((t.pos - myPos).Magnitude)
                if e.dist then e.dist.Position = Vector2.new(hs.X, y + h + 4); e.dist.Text = dd.."m"; e.dist.Visible = true end
                -- health bar
                if e.hp then
                    local pct = math.clamp(t.hum.Health / math.max(t.hum.MaxHealth,1), 0, 1)
                    e.hp.From = Vector2.new(x - 5, y + h)
                    e.hp.To = Vector2.new(x - 5, y + h - h*pct)
                    e.hp.Color = HP_COL; e.hp.Visible = true
                end
                -- skeleton
                if FB.Config.SkeletonESP and e.skel then
                    local pairs_skel = {
                        {"Head","UpperTorso"},{"UpperTorso","LowerTorso"},
                        {"UpperTorso","LeftUpperArm"},{"LeftUpperArm","LeftHand"},
                        {"UpperTorso","RightUpperArm"},{"RightUpperArm","RightHand"},
                        {"LowerTorso","LeftUpperLeg"},{"LeftUpperLeg","LeftFoot"},
                        {"LowerTorso","RightUpperLeg"},{"RightUpperLeg","RightFoot"},
                    }
                    for j, pr in ipairs(pairs_skel) do
                        local l = e.skel[j]
                        if l then
                            local a = t.char:FindFirstChild(pr[1])
                            local b = t.char:FindFirstChild(pr[2])
                            if a and b then
                                local sa = w2s(a.Position); local sb = w2s(b.Position)
                                if sa and sb then
                                    l.From = sa; l.To = sb; l.Color = ESP_COL; l.Visible = true
                                else l.Visible = false end
                            else l.Visible = false end
                        end
                    end
                else
                    for _, l in ipairs(e.skel) do if l then l.Visible = false end end
                end
            else
                if e.box then e.box.Visible = false end
                if e.name then e.name.Visible = false end
                if e.dist then e.dist.Visible = false end
                if e.hp then e.hp.Visible = false end
                if e.tag then e.tag.Visible = false end
                for _, l in ipairs(e.skel) do if l then l.Visible = false end end
            end
        end
    end
    -- hide unused
    for i = idx+1, #espObjects do
        local e = espObjects[i]
        if e.box then e.box.Visible = false end
        if e.name then e.name.Visible = false end
        if e.dist then e.dist.Visible = false end
        if e.hp then e.hp.Visible = false end
        if e.tag then e.tag.Visible = false end
        for _, l in ipairs(e.skel) do if l then l.Visible = false end end
    end
end

--================================================================--
-- KNIFE ALERT - warns when an armed knife gets close
--================================================================--
local alertText = nil
local lastAlert = 0

local function doKnifeAlert()
    if not hasDrawing then return end
    if not alertText then
        alertText = Drawing.new("Text")
        alertText.Size = 22; alertText.Center = true; alertText.Outline = true
        alertText.Color = Color3.fromRGB(255, 60, 60); alertText.Visible = false
    end
    if not FB.Config.KnifeAlert then alertText.Visible = false return end

    local myPos = getRoot(LP.Character) and getRoot(LP.Character).Position or v3()
    local threat, td = nil, 15
    for _, t in ipairs(getPlayers()) do
        if isEnemy(t.player) and weaponIsKnife(FB.playerWeapons[t.player]) then
            local d = (t.pos - myPos).Magnitude
            if d < td then td = d threat = t end
        end
    end
    if threat then
        alertText.Text = "KNIFE: " .. threat.player.Name .. " [" .. math.floor(td) .. "m]"
        alertText.Position = Vector2.new(Camera.ViewportSize.X/2, 80)
        alertText.Visible = true
        if tick() - lastAlert > 2 then
            lastAlert = tick()
            print("[FrostByte] Knife alert: " .. threat.player.Name .. " at " .. math.floor(td) .. "m")
        end
    else
        alertText.Visible = false
    end
end

--================================================================--
-- MISC: SPINBOT / FLY / WALKSPEED / FULLBRIGHT
--================================================================--
local spinAngle = 0
local flyVel = nil

local function doMisc(dt)
    local myRoot = getRoot(LP.Character)
    local myHum  = getHum(LP.Character)

    -- spinbot: rotate HRP yaw continuously
    if FB.Config.Spinbot and myRoot then
        spinAngle = spinAngle + dt * 14
        local c, s = math.cos(spinAngle), math.sin(spinAngle)
        local cf = myRoot.CFrame
        -- yaw-only rotation preserving position
        myRoot.CFrame = CFrame.new(cf.Position) * CFrame.Angles(0, spinAngle, 0)
    end

    -- fly: hold jump = up, hold ctrl = down (toggle-based velocity)
    if FB.Config.Fly and myRoot then
        local dir = myRoot.CFrame.LookVector * FB.Config.FlySpeed
        local flat = Vector3.new(dir.X, 0, dir.Z)
        local vel = flat
        if UIS:IsKeyDown(Enum.KeyCode.Space) then vel = vel + Vector3.new(0, FB.Config.FlySpeed, 0) end
        if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then vel = vel - Vector3.new(0, FB.Config.FlySpeed, 0) end
        myRoot.AssemblyLinearVelocity = vel
        if myHum then myHum.PlatformStand = true end
    elseif myHum and myHum.PlatformStand then
        myHum.PlatformStand = false
    end

    -- walkspeed
    if FB.Config.WalkSpeed and myHum then
        if math.abs(myHum.WalkSpeed - FB.Config.WalkSpeedVal) > 0.5 then
            myHum.WalkSpeed = FB.Config.WalkSpeedVal
        end
    end

    -- fullbright / no fog
    if FB.Config.Fullbright then
        Lighting.Brightness = 2
        Lighting.Ambient = Color3.new(1,1,1)
        Lighting.OutdoorAmbient = Color3.new(1,1,1)
        Lighting.FogEnd = 100000
        Lighting.FogStart = 99999
        Lighting.GlobalShadows = false
    end
end

--================================================================--
-- KEYBINDS
--================================================================--
local keyMap = {
    [aimKeyCode] = function() FB.Config.Aimbot = not FB.Config.Aimbot end,
    [stabKeyCode] = function() FB.Config.Backstab = not FB.Config.Backstab end,
    [Enum.KeyCode.X] = function() FB.Config.HitboxExpand = not FB.Config.HitboxExpand end,
    [Enum.KeyCode.B] = function() FB.Config.ESP = not FB.Config.ESP end,
    [Enum.KeyCode.G] = function() FB.Config.SkeletonESP = not FB.Config.SkeletonESP end,
    [Enum.KeyCode.V] = function() FB.Config.Spinbot = not FB.Config.Spinbot end,
    [Enum.KeyCode.N] = function() FB.Config.Fly = not FB.Config.Fly end,
    [Enum.KeyCode.M] = function() FB.Config.Fullbright = not FB.Config.Fullbright end,
    [Enum.KeyCode.Z] = function() FB.Config.WalkSpeed = not FB.Config.WalkSpeed end,
    [Enum.KeyCode.H] = function() FB.Config.AutoKnife = not FB.Config.AutoKnife end,
    [Enum.KeyCode.J] = function() FB.Config.KnifeESP = not FB.Config.KnifeESP end,
    [Enum.KeyCode.K] = function() FB.Config.KnifeAlert = not FB.Config.KnifeAlert end,
}

local uiVisible = false
local setUIVisible = function() end

local function onKey(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.RightShift then
        setUIVisible(not uiVisible)
        return
    end
    if input.KeyCode == unloadKeyCode then
        FB.Unload = true
        return
    end
    local fn = keyMap[input.KeyCode]
    if fn then fn() saveConfig() end
end
UIS.InputBegan:Connect(onKey)

--================================================================--
-- UI (roblox GUI - works on any executor with gethui/CoreGui)
--================================================================--
local ACCENT = Color3.fromRGB(110, 198, 255)
local BG     = Color3.fromRGB(11, 16, 24)
local ROWBG  = Color3.fromRGB(18, 26, 35)
local TXT    = Color3.fromRGB(170, 192, 205)

local uiRows = {}

local function buildUI()
    local parent = nil
    pcall(function() parent = gethui and gethui() or game:GetService("CoreGui") end)
    if not parent then parent = LP:WaitForChild("PlayerGui") end

    local gui = Instance.new("ScreenGui")
    gui.Name = "FrostByteHubUI"
    gui.ResetOnSpawn = false
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    pcall(function() gui.Parent = parent end)
    if not gui.Parent then return end

    local main = Instance.new("Frame")
    main.Size = UDim2.new(0, 300, 0, 480)
    main.Position = UDim2.new(0.5, -150, 0.5, -240)
    main.BackgroundColor3 = BG
    main.BorderSizePixel = 0
    main.Parent = gui
    Instance.new("UICorner", main).CornerRadius = UDim.new(0, 6)

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, 0, 0, 34)
    title.BackgroundColor3 = ROWBG
    title.Text = "  FROSTBYTE HUB  //  RIVALS"
    title.TextColor3 = ACCENT
    title.Font = Enum.Font.GothamBold
    title.TextSize = 13
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = main
    Instance.new("UICorner", title).CornerRadius = UDim.new(0, 6)

    local close = Instance.new("TextButton")
    close.Size = UDim2.new(0, 30, 0, 30)
    close.Position = UDim2.new(1, -32, 0, 2)
    close.BackgroundTransparency = 1
    close.Text = "X"
    close.TextColor3 = TXT
    close.Font = Enum.Font.GothamBold
    close.TextSize = 14
    close.Parent = main
    close.MouseButton1Click:Connect(function() gui:Destroy() end)

    -- drag the window by its title bar
    local dragging, dragStart, startPos = false, nil, nil
    title.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true; dragStart = i.Position; startPos = main.Position
        end
    end)
    title.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
    end)
    UIS.InputChanged:Connect(function(i)
        if dragging and i.UserInputType == Enum.UserInputType.MouseMovement and dragStart and startPos then
            local d = i.Position - dragStart
            main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)

    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.new(1, -12, 1, -44)
    scroll.Position = UDim2.new(0, 6, 0, 40)
    scroll.BackgroundTransparency = 1
    scroll.ScrollBarThickness = 4
    scroll.ScrollBarImageColor3 = ACCENT
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.Parent = main

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 4)
    layout.Parent = scroll

    local function section(name)
        local l = Instance.new("TextLabel")
        l.Size = UDim2.new(1, 0, 0, 20)
        l.BackgroundTransparency = 1
        l.Text = "  " .. name
        l.TextColor3 = ACCENT
        l.Font = Enum.Font.GothamBold
        l.TextSize = 11
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.Parent = scroll
    end

    local function refresh()
        for _, r in ipairs(uiRows) do
            if r.state then r.state.Text = r.get() and "ON" or "OFF"
                r.state.TextColor3 = r.get() and Color3.fromRGB(120,255,140) or TXT end
        end
    end

    local function addToggle(label, getset)
        local row = Instance.new("TextButton")
        row.Size = UDim2.new(1, 0, 0, 26)
        row.BackgroundColor3 = ROWBG
        row.Text = ""
        row.AutoButtonColor = false
        row.Parent = scroll
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)

        local name = Instance.new("TextLabel")
        name.Size = UDim2.new(1, -60, 1, 0)
        name.Position = UDim2.new(0, 10, 0, 0)
        name.BackgroundTransparency = 1
        name.Text = label
        name.TextColor3 = TXT
        name.Font = Enum.Font.Gotham
        name.TextSize = 12
        name.TextXAlignment = Enum.TextXAlignment.Left
        name.Parent = row

        local state = Instance.new("TextLabel")
        state.Size = UDim2.new(0, 46, 1, 0)
        state.Position = UDim2.new(1, -52, 0, 0)
        state.BackgroundTransparency = 1
        state.Font = Enum.Font.GothamBold
        state.TextSize = 11
        state.TextXAlignment = Enum.TextXAlignment.Right
        state.Parent = row

        local r = { get = getset, state = state }
        table.insert(uiRows, r)
        row.MouseButton1Click:Connect(function()
            getset(); saveConfig(); refresh()
        end)
        refresh()
    end

    local function addSlider(label, minv, maxv, getset, fmt)
        local wrap = Instance.new("Frame")
        wrap.Size = UDim2.new(1, 0, 0, 30)
        wrap.BackgroundTransparency = 1
        wrap.Parent = scroll

        local name = Instance.new("TextLabel")
        name.Size = UDim2.new(1, -70, 0, 14)
        name.Position = UDim2.new(0, 10, 0, 2)
        name.BackgroundTransparency = 1
        name.Text = label
        name.TextColor3 = TXT
        name.Font = Enum.Font.Gotham
        name.TextSize = 11
        name.TextXAlignment = Enum.TextXAlignment.Left
        name.Parent = wrap

        local val = Instance.new("TextLabel")
        val.Size = UDim2.new(0, 60, 0, 14)
        val.Position = UDim2.new(1, -66, 0, 2)
        val.BackgroundTransparency = 1
        val.TextColor3 = ACCENT
        val.Font = Enum.Font.GothamBold
        val.TextSize = 11
        val.TextXAlignment = Enum.TextXAlignment.Right
        val.Parent = wrap

        local bar = Instance.new("TextButton")
        bar.Size = UDim2.new(1, -20, 0, 6)
        bar.Position = UDim2.new(0, 10, 0, 20)
        bar.BackgroundColor3 = ROWBG
        bar.Text = ""
        bar.AutoButtonColor = false
        bar.Parent = wrap
        Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 3)

        local fill = Instance.new("Frame")
        fill.Size = UDim2.new(0, 0, 1, 0)
        fill.BackgroundColor3 = ACCENT
        fill.BorderSizePixel = 0
        fill.Parent = bar
        Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 3)

        local function updateFromX(x)
            local rel = math.clamp((x - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
            local v = minv + (maxv - minv) * rel
            getset(v)
            fill.Size = UDim2.new(rel, 0, 1, 0)
            val.Text = fmt and fmt(v) or tostring(math.floor(v))
            saveConfig()
        end
        local dragging = false
        bar.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = true; updateFromX(i.Position.X) end end)
        bar.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end end)
        UIS.InputChanged:Connect(function(i)
            if dragging and i.UserInputType == Enum.UserInputType.MouseMovement then updateFromX(i.Position.X) end
        end)
        -- init display
        local cur = getset()
        fill.Size = UDim2.new(math.clamp((cur - minv) / (maxv - minv), 0, 1), 0, 1, 0)
        val.Text = fmt and fmt(cur) or tostring(math.floor(cur))
    end

    -- toggle getters/setters
    local function tog(field)
        return function() FB.Config[field] = not FB.Config[field] end,
               function() return FB.Config[field] end
    end

    section("COMBAT")
    local T = {
        {"Aimbot", "Aimbot"}, {"Knife Aim Assist", "KnifeAimAssist"},
        {"Backstab", "Backstab"}, {"Auto Knife (M1)", "AutoKnife"},
        {"Auto Heavy (M2)", "BackstabAuto"}, {"Smooth Glide", "BackstabSmooth"},
        {"Orbit Mode", "BackstabOrbit"}, {"Blink Return", "BackstabBlink"},
        {"Hitbox Expand", "HitboxExpand"}, {"Spinbot", "Spinbot"},
    }
    for _, t in ipairs(T) do
        local setter, getter = tog(t[2])
        addToggle(t[1], setter)
        -- store getter for refresh
        uiRows[#uiRows].get = getter
    end

    section("VISUALS")
    T = {
        {"ESP", "ESP"}, {"Skeleton", "SkeletonESP"},
        {"Knife Tags", "KnifeESP"}, {"Knife Alert", "KnifeAlert"},
        {"Fullbright", "Fullbright"},
    }
    for _, t in ipairs(T) do
        local setter, getter = tog(t[2])
        addToggle(t[1], setter)
        uiRows[#uiRows].get = getter
    end

    section("MISC")
    T = {
        {"Fly", "Fly"}, {"Walkspeed", "WalkSpeed"},
    }
    for _, t in ipairs(T) do
        local setter, getter = tog(t[2])
        addToggle(t[1], setter)
        uiRows[#uiRows].get = getter
    end
    refresh() -- repaint all states now that getters are correct

    section("SLIDERS")
    addSlider("Aim FOV", 50, 500, function(v) if v then FB.Config.AimFOV = v; return FB.Config.AimFOV end return FB.Config.AimFOV end)
    addSlider("Aim Smooth", 0, 0.9, function(v) if v then FB.Config.AimSmooth = v; return FB.Config.AimSmooth end return FB.Config.AimSmooth end, function(v) return string.format("%.2f", v) end)
    addSlider("Aim Predict", 0, 0.3, function(v) if v then FB.Config.AimPredict = v; return FB.Config.AimPredict end return FB.Config.AimPredict end, function(v) return string.format("%.2f", v) end)
    addSlider("Backstab Reach", 4, 30, function(v) if v then FB.Config.BackstabReach = v; return FB.Config.BackstabReach end return FB.Config.BackstabReach end)
    addSlider("Hitbox Scale", 1, 4, function(v) if v then FB.Config.HitboxScale = v; return FB.Config.HitboxScale end return FB.Config.HitboxScale end, function(v) return string.format("%.1f", v) end)
    addSlider("Fly Speed", 10, 200, function(v) if v then FB.Config.FlySpeed = v; return FB.Config.FlySpeed end return FB.Config.FlySpeed end)
    addSlider("Walk Speed", 16, 100, function(v) if v then FB.Config.WalkSpeedVal = v; return FB.Config.WalkSpeedVal end return FB.Config.WalkSpeedVal end)

    return gui
end

--================================================================--
-- UI SETUP - Rayfield if available, custom GUI fallback.
-- RightShift toggles visibility.
--================================================================--
local rayfieldGui = nil
local customGui = nil

setUIVisible = function(v)
    uiVisible = v
    if rayfieldGui then pcall(function() rayfieldGui.Enabled = v end) end
    if customGui then pcall(function() customGui.Enabled = v end) end
end

local function setupRayfield()
    local ok, rf = pcall(function()
        return loadstring(game:HttpGet("https://sirius.menu/rayfield"))()
    end)
    if not ok or type(rf) ~= "table" or not rf.CreateWindow then return nil end

    local Window = rf:CreateWindow({
        Name = "FrostByte Hub",
        LoadingTitle = "FrostByte",
        Subtitle = "Rivals",
        TabWidth = 180,
        Center = true,
        DisableBuildWarnings = true,
    })

    local combat  = Window:CreateTab("Combat")
    local visuals = Window:CreateTab("Visuals")
    local misc    = Window:CreateTab("Misc")
    local config  = Window:CreateTab("Settings")

    local function T(tab, name, field)
        tab:AddToggle({
            Name = name,
            CurrentValue = FB.Config[field],
            Callback = function(v) FB.Config[field] = v; saveConfig() end,
        })
    end
    local function S(tab, name, range, inc, suffix, field, fmt)
        tab:AddSlider({
            Name = name, Range = range, Increment = inc, Suffix = suffix,
            CurrentValue = FB.Config[field],
            Callback = function(v) FB.Config[field] = v; saveConfig() end,
        })
    end

    T(combat, "Aimbot", "Aimbot")
    T(combat, "Knife Aim Assist", "KnifeAimAssist")
    T(combat, "Backstab", "Backstab")
    T(combat, "Auto Knife (M1)", "AutoKnife")
    T(combat, "Auto Heavy (M2)", "BackstabAuto")
    T(combat, "Smooth Glide", "BackstabSmooth")
    T(combat, "Orbit Mode", "BackstabOrbit")
    T(combat, "Blink Return", "BackstabBlink")
    T(combat, "Hitbox Expand", "HitboxExpand")
    T(combat, "Spinbot", "Spinbot")

    T(visuals, "ESP", "ESP")
    T(visuals, "Skeleton", "SkeletonESP")
    T(visuals, "Knife Tags", "KnifeESP")
    T(visuals, "Knife Alert", "KnifeAlert")
    T(visuals, "Fullbright", "Fullbright")

    T(misc, "Fly", "Fly")
    T(misc, "Walkspeed", "WalkSpeed")

    S(config, "Aim FOV", {50, 500}, 5, "", "AimFOV")
    S(config, "Aim Smooth", {0, 0.9}, 0.01, "", "AimSmooth")
    S(config, "Aim Predict", {0, 0.3}, 0.01, "s", "AimPredict")
    S(config, "Backstab Reach", {4, 30}, 1, "st", "BackstabReach")
    S(config, "Hitbox Scale", {1, 4}, 0.1, "x", "HitboxScale")
    S(config, "Fly Speed", {10, 200}, 5, "", "FlySpeed")
    S(config, "Walk Speed", {16, 100}, 1, "", "WalkSpeedVal")

    -- find rayfield's ScreenGui so RightShift can hide/show it
    pcall(function()
        local containers = {}
        pcall(function() table.insert(containers, gethui and gethui()) end)
        pcall(function() table.insert(containers, game:GetService("CoreGui")) end)
        pcall(function() table.insert(containers, LP:FindFirstChild("PlayerGui")) end)
        for _, c in ipairs(containers) do
            if c then
                for _, g in ipairs(c:GetChildren()) do
                    if g:IsA("ScreenGui") and g.Name:lower():find("rayfield") then
                        rayfieldGui = g
                    end
                end
            end
        end
    end)

    return Window
end

print("[FrostByte] UI: trying Rayfield...")
local win = nil
local okRF = pcall(function() win = setupRayfield() end)
if okRF and win then
    print("[FrostByte] UI: Rayfield loaded - press RightShift")
    setUIVisible(false)
else
    print("[FrostByte] UI: Rayfield failed (" .. tostring(okRF and "no window" or "error") .. ") - using built-in panel")
    local okB, g = pcall(buildUI)
    customGui = (okB and g) or nil
    if customGui then
        customGui.Enabled = false
        print("[FrostByte] UI: built-in panel ready - press RightShift")
    else
        print("[FrostByte] UI: ALL UI FAILED")
    end
end

--================================================================--
-- MAIN LOOP
--================================================================--
local lastT = tick()
local conn
conn = RunService.Heartbeat:Connect(function()
    if FB.Unload then
        conn:Disconnect()
        -- restore hitboxes
        for part, orig in pairs(hitboxOriginals) do
            pcall(function() if part and part.Parent then part.Size = orig end end)
        end
        if hasDrawing then
            for _, e in ipairs(espObjects) do
                for _, d in ipairs({e.box, e.name, e.dist, e.hp, e.tag}) do if d then d:Remove() end end
                for _, l in ipairs(e.skel) do if l then l:Remove() end end
            end
            if alertText then alertText:Remove() end
        end
        if customGui then pcall(function() customGui:Destroy() end) end
        print("[FrostByte] Unloaded")
        return
    end

    local now = tick()
    local dt = now - lastT
    lastT = now

    -- refresh all-player weapon names ~1x/sec for knife ESP/alert
    if tick() - lastWeaponScanAll > 1 then
        lastWeaponScanAll = tick()
        pcall(scanAllWeapons)
    end

    pcall(doAimbot)
    pcall(doBackstab)
    pcall(doHitboxExpand)
    pcall(doMisc, dt)
    pcall(drawESP)
    pcall(doKnifeAlert)
end)

print("[FrostByte] Hub loaded. Keys: E=aim C=backstab X=hitbox B=ESP G=skeleton V=spin N=fly M=bright Z=speed END=unload")
