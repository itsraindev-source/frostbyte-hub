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
local function v2(x,y) return Vector2.new(x,y) end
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
    Triggerbot    = false,    -- auto-fire when crosshair is on target
    TriggerFOV    = 20,       -- px from crosshair to fire
    SniperAssist  = true,     -- tighter aim while scoped/ADS

    Backstab      = false,
    BackstabKey   = "C",
    BackstabReach = 14,       -- studs - how far it reaches to get behind
    BackstabAuto  = true,     -- auto heavy (M2) attack
    BackstabOrbit = false,    -- circle behind instead of gliding in
    BackstabBlink= false,     -- return to origin after the stab
    BackstabSpeed= 45,        -- studs/sec glide speed - legit-looking approach

    AutoKnife     = false,    -- auto light attack (M1) in melee range
    KnifeAimAssist= false,    -- aimbot engages automatically with knife out
    KnifeESP      = false,    -- mark players wielding knives
    KnifeAlert    = false,    -- warn when an armed knife is close

    HitboxExpand  = false,
    HitboxScale   = 1.6,

    ESP           = false,
    SkeletonESP   = false,
    ESPMaxDist    = 600,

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
local _cachedWeaponName = ""
local _weaponNameAt = 0

local function getWeaponName()
    if tick() - _weaponNameAt < 0.25 then return _cachedWeaponName end
    _weaponNameAt = tick()

    -- Method A (real scripts): FighterController.LocalFighter.EquippedItem
    local ok, name = pcall(function()
        local ps = LP:FindFirstChild("PlayerScripts")
        local ctrl = ps and ps:FindFirstChild("Controllers")
        local fc = ctrl and ctrl:FindFirstChild("FighterController")
        if fc then
            local ok2, fcMod = pcall(require, fc)
            local it = ok2 and fcMod and fcMod.LocalFighter and fcMod.LocalFighter.EquippedItem
            if it and it.Name and it.Name ~= "" then return it.Name end
        end
        return ""
    end)
    if ok and name and name ~= "" then _cachedWeaponName = name return name end
    -- Method B: viewmodel path fallback
    local ok2, name2 = pcall(function()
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
    _cachedWeaponName = (ok2 and name2) or ""
    return _cachedWeaponName
end

local KNIFE_WORDS = {"knife","blade","dagger","karambit","kunai","cleaver","melee"}
local SNIPER_WORDS = {"sniper","bolt","dmr","marksman","longshot","railgun","hunting","scoped","scope"}
local function weaponIsKnife(w)
    w = (w or ""):lower()
    for _,k in ipairs(KNIFE_WORDS) do if w:find(k,1,true) then return true end end
    return false
end
local function isKnifeWeapon()
    return weaponIsKnife(getWeaponName())
end
local function isSniperWeapon()
    local w = (getWeaponName() or ""):lower()
    for _,k in ipairs(SNIPER_WORDS) do if w:find(k,1,true) then return true end end
    return false
end

local function isAds()
    if UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then return true end
    local fov = Camera.FieldOfView or 70
    return fov < 65
end

local function isSniperMode()
    return isSniperWeapon() or isAds()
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
                    vel   = root.AssemblyLinearVelocity or v3(0,0,0),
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
    elseif FB.Config.SniperAssist and isSniperMode() then
        lead = lead + 0.025 -- extra latency compensation on sniper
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

local aimLock = nil        -- sticky: player table we are currently tracking
local aimScreenSm = nil    -- EMA-smoothed screen position of the aim point
local aimMotionSm = nil    -- smoothed crosshair velocity for critically damped motion
local aimActivation = 0    -- ease aim movement in/out instead of starting at full speed
local triggerBusy = false

local function doAimbot(dt)
    dt = math.clamp(dt or 0.016, 0.001, 0.05)
    if not FB.Config.Aimbot then aimLock = nil aimScreenSm = nil aimMotionSm = nil aimActivation = 0 return end
    local keyDown = UIS:IsKeyDown(aimKeyCode)
    if not keyDown and not (FB.Config.KnifeAimAssist and isKnifeWeapon()) then
        aimLock = nil aimScreenSm = nil aimMotionSm = nil aimActivation = 0 return
    end
    screenCenter = screenCenter or Vector2.new(Camera.ViewportSize.X/2, Camera.ViewportSize.Y/2)

    local myRoot = getRoot(LP.Character)
    local myPos = myRoot and myRoot.Position or v3()

    -- gather all valid candidates (wallcheck applied)
    local cands = {}
    for _, t in ipairs(getPlayers()) do
        if isEnemy(t.player) and (t.pos - myPos).Magnitude <= FB.Config.AimRange then
            local aimPos = getAimPoint(t)
            if aimPos then
                local sp, depth = w2s(aimPos)
                if sp and (not FB.Config.AimWallcheck or wallcheckClear(Camera.CFrame.Position, aimPos)) then
                    local md = (sp - screenCenter).Magnitude
                    cands[#cands+1] = {t = t, sp = sp, pos = aimPos, md = md}
                end
            end
        end
    end

    -- sticky lock: keep current target while it's still on screen within
    -- 1.5x FOV; otherwise acquire the closest-to-center target inside FOV
    local best = nil
    if FB.Config.AimSticky and aimLock then
        for _, c in ipairs(cands) do
            if c.t == aimLock and c.md < FB.Config.AimFOV * 1.5 then best = c break end
        end
    end
    if not best then
        local bd = FB.Config.AimFOV
        for _, c in ipairs(cands) do
            if c.md < bd then bd = c.md best = c end
        end
    end
    if not best then aimLock = nil aimScreenSm = nil aimMotionSm = nil aimActivation = 0 return end

    local aimTargetKey = best.t.player and best.t.player.UserId or best.t.pos
    if aimLock ~= aimTargetKey then
        aimMotionSm = nil
        aimScreenSm = best.sp
        aimActivation = 0
    end
    aimLock = aimTargetKey

    -- EMA-smooth target position (less jitter)
    local sniper = FB.Config.SniperAssist and isSniperMode()
    if sniper then smooth = math.min(smooth, 0.35) end
    local posTau = sniper and 0.015 or (0.02 + smooth * 0.08)
    local posAlpha = 1 - math.exp(-dt / posTau)
    aimScreenSm = aimScreenSm and aimScreenSm:Lerp(best.sp, posAlpha) or best.sp

    local ha, hb = humanOffset()
    local dx = aimScreenSm.X + ha - screenCenter.X
    local dy = aimScreenSm.Y + hb - screenCenter.Y
    local dist = math.sqrt(dx*dx + dy*dy)

    -- deadzone
    if dist < 1.0 then
        aimMotionSm = v2(0, 0)
        return
    end

    local omega = 14 + (1 - smooth) * 30
    if sniper then omega = omega * 2.0 end
    local vx = aimMotionSm and aimMotionSm.X or 0
    local vy = aimMotionSm and aimMotionSm.Y or 0
    local velDecay = math.exp(-dt * omega * 0.5)
    local desiredSpeed = math.min(dist * omega, sniper and 1600 or 600)
    local desiredVx = (dx / dist) * desiredSpeed
    local desiredVy = (dy / dist) * desiredSpeed
    
    vx = vx * velDecay + desiredVx * (1 - velDecay)
    vy = vy * velDecay + desiredVy * (1 - velDecay)
    aimMotionSm = v2(vx, vy)

    aimActivation = math.min(1, aimActivation + dt * 12)
    local actScale = aimActivation * aimActivation * (3 - 2 * aimActivation)

    -- per-frame delta with cap
    local mx = vx * dt * actScale
    local my = vy * dt * actScale
    local stepLen = math.sqrt(mx*mx + my*my)
    local maxStep = math.floor((sniper and 5 or 3) + (1 - smooth) * (sniper and 9 or 4))
    if stepLen > maxStep then
        mx = mx * (maxStep / stepLen)
        my = my * (maxStep / stepLen)
    end

    if math.abs(mx) > 0.2 or math.abs(my) > 0.2 then
        if mousemoverel then mousemoverel(mx, my) end
    end

    -- TRIGGERBOT
    if FB.Config.Triggerbot and mouse1press and dist < FB.Config.TriggerFOV and not triggerBusy then
        triggerBusy = true
        task.spawn(function()
            pcall(function() mouse1press() task.wait(0.09) mouse1release() end)
            task.wait(0.18)
            triggerBusy = false
        end)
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

local function finiteV(v)
    return v.X == v.X and v.Y == v.Y and v.Z == v.Z
end

local function doBackstab(dt)
    dt = math.clamp(dt or 0.016, 0.001, 0.05)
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
        if bestD < 5.5 and tick() - lastLightSwing > 0.62 and mouse1press and not stabBusy then
            lastLightSwing = tick()
            stabBusy = true
            task.spawn(function()
                pcall(function() mouse1press() task.wait(0.1) mouse1release() end)
                stabBusy = false
            end)
        end
        return
    end

    -- backstab requires the key (hold or toggle-style press)
    if not stabKeyDown then return end
    local prePos = myRoot.CFrame.Position -- blink origin BEFORE we move

    -- stand behind them: opposite their LookVector, same facing direction.
    -- lead moving targets (real scripts use ~0.12s * 0.6 velocity prediction)
    local look = best.root.CFrame.LookVector
    if not finiteV(look) or look.Magnitude < 0.1 then return end
    local hv = best.vel or v3(0,0,0)
    local pred = Vector3.new(hv.X, 0, hv.Z) * 0.072
    local targetPos = best.pos + pred
    local behindPos = targetPos - look * 1.5
    behindPos = Vector3.new(behindPos.X, best.pos.Y, behindPos.Z)
    if not finiteV(behindPos) then return end

    -- LEGIT MODE: glide toward the spot at human speed, facing the enemy
    -- like a normal player pushing in. Only settle + attack once arrived.
    if FB.Config.BackstabOrbit then
        local ang = (tick() * 2) % (math.pi * 2)
        local off = Vector3.new(math.cos(ang), 0, math.sin(ang)) * 1.2
        behindPos = best.pos - look * 1.5 + off
    end

    local cur = myRoot.CFrame.Position
    local idealCF = CFrame.new(behindPos, behindPos + look)

    local dist = (behindPos - cur).Magnitude
    if dist > 0.3 then
        local step = math.min(dist, (FB.Config.BackstabSpeed or 45) * dt)
        local np = cur + (behindPos - cur).Unit * step
        if not finiteV(np) then return end
        -- face the enemy horizontally - identical to victim-facing once arrived
        local faceTarget = Vector3.new(best.pos.X, np.Y, best.pos.Z)
        if (faceTarget - np).Magnitude > 0.05 then
            myRoot.CFrame = CFrame.lookAt(np, faceTarget)
        else
            myRoot.CFrame = CFrame.new(np) * (myRoot.CFrame - myRoot.CFrame.Position)
        end
        myRoot.AssemblyLinearVelocity = v3(0,0,0)
        return
    end

    -- arrived: deadband so we don't spam CFrame writes every frame
    if dist > 0.05 then myRoot.CFrame = idealCF end
    myRoot.AssemblyLinearVelocity = v3(0,0,0)

    -- verify the server-side behind check would pass before swinging
    local toUs = myRoot.Position - best.pos
    if toUs.Magnitude < 0.1 or toUs.Unit:Dot(look) > -0.35 then return end

    -- auto attack: heavy (M2) is the backstab, 150 dmg instakill.
    -- spawned so waits never block the heartbeat thread and stabBusy
    -- always resets even if a press function throws
    if FB.Config.BackstabAuto and bestD < 8 and not stabBusy then
        stabBusy = true
        local origin = FB.Config.BackstabBlink and prePos or nil
        task.spawn(function()
            pcall(function()
                if mouse2press then
                    mouse2press(); task.wait(0.12); mouse2release()
                elseif mouse1press then
                    mouse1press(); task.wait(0.12); mouse1release()
                end
            end)
            if origin then stabReturnPos = origin end
            task.wait(1.25) -- heavy cooldown
            stabBusy = false
        end)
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
-- MISC: FLY / WALKSPEED / FULLBRIGHT
--================================================================--
local flyVel = nil

local function doMisc(dt)
    local myRoot = getRoot(LP.Character)
    local myHum  = getHum(LP.Character)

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
-- UI SETUP - Rayfield only. RightShift toggles visibility.
--================================================================--
local uiGui = nil
local uiToggleFn = nil
local uiLibState = false

setUIVisible = function(v)
    uiVisible = v
    if uiGui then pcall(function() uiGui.Enabled = v end) end
    if uiToggleFn and uiLibState ~= v then
        uiLibState = v
        pcall(uiToggleFn)
    end
end


local function setupLinoria()
    local ok, lib = pcall(function()
        return loadstring(game:HttpGet("https://raw.githubusercontent.com/violin-suzutsuki/LinoriaLib/main/Library.lua"))()
    end)
    if not ok or type(lib) ~= "table" or not lib.CreateWindow then return nil end

    local Window = lib:CreateWindow({
        Title = "FrostByte Hub // Rivals",
        Center = true,
        AutoShow = false,
    })

    local combat  = Window:AddTab("Combat")
    local visuals = Window:AddTab("Visuals")
    local misc    = Window:AddTab("Misc")
    local config  = Window:AddTab("Settings")

    -- Linoria: Tab -> Groupbox -> AddToggle/AddSlider
    local function GB(tab, name)
        local ok, g = pcall(function() return tab:AddLeftGroupbox(name) end)
        return ok and g or nil
    end

    local function T(gb, name, field)
        pcall(function()
            gb:AddToggle(tostring(field) .. "T", {
                Text = name,
                Default = FB.Config[field],
                Callback = function(v) FB.Config[field] = v; saveConfig() end,
            })
        end)
    end
    local function S(gb, name, minv, maxv, inc, field)
        pcall(function()
            gb:AddSlider(tostring(field) .. "S", {
                Text = name, Min = minv, Max = maxv,
                Default = FB.Config[field], Rounding = inc,
                Callback = function(v) FB.Config[field] = v; saveConfig() end,
            })
        end)
    end

    local c1 = GB(combat, "Aimbot")
    T(c1, "Aimbot", "Aimbot")
    T(c1, "Sticky Target", "AimSticky")
    T(c1, "Wallcheck", "AimWallcheck")
    T(c1, "Humanize", "AimHumanize")
    T(c1, "Triggerbot", "Triggerbot")
    T(c1, "Sniper Assist", "SniperAssist")
    T(c1, "Knife Aim Assist", "KnifeAimAssist")
    T(c1, "Hitbox Expand", "HitboxExpand")

    local c2 = GB(combat, "Backstab")
    T(c2, "Backstab", "Backstab")
    T(c2, "Auto Knife (M1)", "AutoKnife")
    T(c2, "Auto Heavy (M2)", "BackstabAuto")
    T(c2, "Orbit Mode", "BackstabOrbit")
    T(c2, "Blink Return", "BackstabBlink")

    local v1 = GB(visuals, "ESP")
    T(v1, "ESP", "ESP")
    T(v1, "Skeleton", "SkeletonESP")
    T(v1, "Knife Tags", "KnifeESP")
    T(v1, "Knife Alert", "KnifeAlert")
    T(v1, "Fullbright", "Fullbright")

    local m1 = GB(misc, "Movement")
    T(m1, "Fly", "Fly")
    T(m1, "Walkspeed", "WalkSpeed")

    local s1 = GB(config, "Aim Settings")
    S(s1, "Aim FOV", 50, 500, 0, "AimFOV")
    S(s1, "Aim Smooth", 0, 0.9, 2, "AimSmooth")
    S(s1, "Aim Predict", 0, 0.3, 2, "AimPredict")
    S(s1, "Trigger FOV", 5, 80, 0, "TriggerFOV")

    local s2 = GB(config, "Knife & Misc")
    S(s2, "Backstab Reach", 4, 30, 0, "BackstabReach")
    S(s2, "Backstab Speed", 10, 120, 0, "BackstabSpeed")
    S(s2, "Hitbox Scale", 1, 4, 1, "HitboxScale")
    S(s2, "Fly Speed", 10, 200, 0, "FlySpeed")
    S(s2, "Walk Speed", 16, 100, 0, "WalkSpeedVal")

    return lib
end

local uiLib = nil
print("[FrostByte] UI: loading Linoria...")
local lib = nil
local okL = pcall(function() lib = setupLinoria() end)
if okL and lib then
    uiLib = lib
    uiToggleFn = function() lib:Toggle() end
    print("[FrostByte] UI: Linoria loaded - RightShift toggles")
    setUIVisible(false)
else
    print("[FrostByte] UI: Linoria FAILED - keybinds still work")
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
        if uiLib then pcall(function() uiLib:Unload() end) end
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

    pcall(doAimbot, dt)
    pcall(doBackstab, dt)
    pcall(doHitboxExpand)
    pcall(doMisc, dt)
    pcall(drawESP)
    pcall(doKnifeAlert)
end)

print("[FrostByte] Hub loaded. Keys: E=aim C=backstab X=hitbox B=ESP G=skeleton N=fly M=bright Z=speed END=unload")
