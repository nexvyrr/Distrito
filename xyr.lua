local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local lp = Players.LocalPlayer

local Library
local Window
do
	local XYR_URL = "https://raw.githubusercontent.com/nexvyrr/interface/refs/heads/main/xyr.lua"
	local cacheFile = "NexvyrUILib_Cache.txt"

	local function tryLibrary(code)
		if type(code) ~= "string" or code == "" then return nil end
		local fn = loadstring(code)
		if not fn then return nil end
		local success, lib = pcall(fn)
		if success and type(lib) == "table" then return lib end
		return nil
	end

	local ok, result = pcall(function()
		local success, body = pcall(function() return game:HttpGet(XYR_URL) end)
		if success then
			local lib = tryLibrary(body)
			if lib then
				if writefile then pcall(writefile, cacheFile, body) end
				return lib
			end
		end
		if isfile and readfile and isfile("xyr.lua") then
			local l = tryLibrary(readfile("xyr.lua"))
			if l then return l end
		end
		if isfile and readfile and isfile(cacheFile) then
			local c = tryLibrary(readfile(cacheFile))
			if c then return c end
		end
		error("No se pudo cargar la libreria UI")
	end)

	if ok and type(result) == "table" then
		Library = result
	else
		warn("Error al cargar la UI: " .. tostring(result))
		return
	end
end

local function notify(title, content, duration)
	pcall(function()
		Window:Notify({ Title = title, Content = content, Duration = duration or 4 })
	end)
end

local shown = {}
local function once(key, title, text, duration)
	if shown[key] then return end
	shown[key] = true
	notify(title, text, duration or 6)
end

local HEAL_TIME = 25
local SLASH_DELAY = 0.15
local RED = Color3.fromRGB(255, 60, 60)
local GREEN = Color3.fromRGB(90, 255, 130)
local YELLOW = Color3.fromRGB(255, 220, 60)

local S = {
	Repair = false, AutoSkill = false,
	Medic = false,
	Escape = false,
	ESPKiller = false, ESPSurv = false, ESPGen = false,
	NoFog = false, NoDark = false,
	Hunt = false, Spikes = false,
	FPS = false,
}

local placing = false
local ourFire = false

local loopGen, loopErr = {}, {}
local function startLoop(key, interval, fn)
	S[key] = true
	local g = (loopGen[key] or 0) + 1
	loopGen[key] = g
	task.spawn(function()
		while S[key] and loopGen[key] == g do
			local ok, err = pcall(fn)
			if not ok and loopErr[key] ~= tostring(err) then
				loopErr[key] = tostring(err)
				warn("[NX:" .. key .. "] " .. loopErr[key])
			end
			task.wait(interval)
		end
	end)
end

local function live(key, gen)
	return S[key] and loopGen[key] == gen
end

local function stopLoop(key)
	S[key] = false
	loopGen[key] = (loopGen[key] or 0) + 1
end

local function root()
	local c = lp.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end

local function humanoidOf(c)
	return c and c:FindFirstChildOfClass("Humanoid")
end

local function charRole(c)
	if not c then return nil end
	if c:FindFirstChild("Skillcheck-gen") then return "Survivor" end
	if c:FindFirstChild("Highlight-new") or c:FindFirstChild("Animations")
		or c:GetAttribute("MorphedKiller") ~= nil or c:GetAttribute("Slasher") ~= nil then
		return "Killer"
	end
	return nil
end

local GONE_ATTRS = { "Knocked", "IsHooked", "IsCarried", "Dead" }

local function isDown(c)
	local h = humanoidOf(c)
	if not h or h.Health <= 0 then return true end
	for i = 1, #GONE_ATTRS do
		if c:GetAttribute(GONE_ATTRS[i]) == true then return true end
	end
	return false
end

local function canSurv()
	local c = lp.Character
	return c ~= nil and root() ~= nil and charRole(c) == "Survivor" and not isDown(c)
end

local function canKill()
	local c = lp.Character
	local h = humanoidOf(c)
	return c ~= nil and root() ~= nil and charRole(c) == "Killer" and h ~= nil and h.Health > 0
end

local remoteCache = {}
local function remote(folder, name)
	local key = folder .. "/" .. name
	local r = remoteCache[key]
	if r and r.Parent then return r end
	local remotes = RS:FindFirstChild("Remotes")
	local f = remotes and (folder == "" and remotes or remotes:FindFirstChild(folder))
	r = f and f:FindFirstChild(name)
	remoteCache[key] = r
	return r
end

local function fire(rem, ...)
	if not rem then return false end
	local args = table.pack(...)
	ourFire = true
	local ok = pcall(function() rem:FireServer(table.unpack(args, 1, args.n)) end)
	ourFire = false
	return ok
end

local function waitFor(fn, t)
	local t0 = os.clock()
	repeat
		if fn() then return true end
		task.wait(0.1)
	until os.clock() - t0 >= t
	return fn() and true or false
end

local function newId()
	return HttpService:GenerateGUID(false)
end

local function ctl()
	local c = lp.Character
	return c and c:FindFirstChild("CheckInterractable")
end

local function setCtl(attr, val)
	local s = ctl()
	if s then pcall(function() s:SetAttribute(attr, val) end) end
end

local function actionState()
	local c = lp.Character
	return c and c:GetAttribute("ActionState")
end

local function tpTo(pos, look)
	local r = root()
	if not r then return end
	if look then
		r.CFrame = CFrame.lookAt(pos, Vector3.new(look.X, pos.Y, look.Z))
	else
		r.CFrame = CFrame.new(pos)
	end
	r.AssemblyLinearVelocity = Vector3.zero
end

local function playerMapper(p)
	return function(v)
		if typeof(v) ~= "Instance" then return v end
		if v:IsA("Player") then return p end
		local c = p.Character
		if not c then return v end
		local mine = lp.Character
		if v:IsA("Humanoid") and v.Parent ~= mine then
			return c:FindFirstChildOfClass("Humanoid") or v
		end
		if v:IsA("Model") and v ~= mine and v:FindFirstChildOfClass("Humanoid") then
			return c
		end
		if v:IsA("BasePart") then
			local m = v:FindFirstAncestorOfClass("Model")
			if m and m ~= mine and m:FindFirstChildOfClass("Humanoid") then
				return c:FindFirstChild(v.Name) or c:FindFirstChild("HumanoidRootPart") or v
			end
		end
		return v
	end
end

local ATTACK = { BasicAttack = true, AttackEvent = true }
local SKILL_PARENT = { Generator = true, Healing = true, Progress = true }
local rec = {}
local hookInstalled = false

local function installHook()
	if hookInstalled then return true end
	if not (hookmetamethod and getnamecallmethod) then return false end
	local wrap = newcclosure or function(f) return f end
	local ok = pcall(function()
		local old
		old = hookmetamethod(game, "__namecall", wrap(function(self, ...)
			if not ourFire and getnamecallmethod() == "FireServer" then
				local name = self.Name
				if ATTACK[name] then
					rec[name] = { remote = self, args = table.pack(...) }
				end
				if S.AutoSkill then
					local par = self.Parent
					if par and SKILL_PARENT[par.Name] then
						if name == "SkillCheckFailEvent" then return end
						local a = table.pack(...)
						local isFail = false
						for i = 1, a.n do
							if a[i] == "fail" then isFail = true break end
						end
						if isFail then
							for i = 1, a.n do
								if a[i] == "fail" then
									a[i] = "success"
								elseif a[i] == -10 then
									a[i] = 1
								end
							end
							return old(self, table.unpack(a, 1, a.n))
						end
					end
				end
			end
			return old(self, ...)
		end))
	end)
	hookInstalled = ok
	return ok
end

installHook()

local genList, genT = {}, 0
local doneGens = setmetatable({}, { __mode = "k" })
local failGen = setmetatable({}, { __mode = "k" })

local function refreshGens()
	if os.clock() - genT < 4 and (#genList == 0 or genList[1].model.Parent) then return genList end
	genT = os.clock()
	local list = {}
	local map = workspace:FindFirstChild("Map")
	local folder = map and map:FindFirstChild("Gens")
	if folder then
		for _, m in ipairs(folder:GetChildren()) do
			if m:IsA("Model") then
				local points = {}
				for _, d in ipairs(m:GetChildren()) do
					if d:IsA("BasePart") and d.Name:sub(1, 14) == "GeneratorPoint" then
						points[#points + 1] = d
					end
				end
				local body = m:FindFirstChild("GeneratorBody") or points[1]
				if body then
					list[#list + 1] = { model = m, body = body, points = points }
				end
			end
		end
	end
	genList = list
	return list
end

local function genProgress(m)
	return tonumber(m:GetAttribute("RepairProgress")) or 0
end

local function genCount(m)
	return tonumber(m:GetAttribute("PlayersRepairingCount")) or 0
end

local function genDone(g)
	local m = g.model
	if doneGens[m] then return true end
	if genProgress(m) >= 100 then
		doneGens[m] = true
		return true
	end
	return false
end

local function pointNear(g, from)
	local best, bd
	for _, d in ipairs(g.points) do
		local dist = (d.Position - from).Magnitude
		if not bd or dist < bd then best, bd = d, dist end
	end
	return best
end

local function repairBegin(g, near)
	local c = lp.Character
	local rem = remote("Generator", "RepairEvent")
	local r = root()
	if not (c and rem and r) then return nil end
	if near then
		local p0 = pointNear(g, r.Position)
		tpTo((p0 and p0.Position or g.body.Position + Vector3.new(4, 0, 0)) + Vector3.new(0, 3, 0), g.body.Position)
		task.wait(0.25)
		r = root()
		if not r then return nil end
	end
	local pt = pointNear(g, r.Position)
	if not pt then return nil end
	local m = g.model
	local id = newId()
	setCtl("RepairRequestId", id)
	setCtl("isRepairing", true)
	local c0, p0 = genCount(m), genProgress(m)
	fire(rem, pt, true, nil, id, c)
	local ok = waitFor(function()
		return actionState() == "repair" or genCount(m) > c0 or genProgress(m) > p0 + 1e-3
	end, 1.5)
	if not ok then
		fire(rem, pt, false, nil, id, c)
		setCtl("isRepairing", false)
		return nil
	end
	return { point = pt, id = id }
end

local function repairEnd(h)
	local c = lp.Character
	if c then fire(remote("Generator", "RepairEvent"), h.point, false, nil, h.id, c) end
	setCtl("isRepairing", false)
end

local function repairGen(g)
	local gen = loopGen.Repair
	local m = g.model
	local mode = "far"
	local h = repairBegin(g, false)
	if not h and live("Repair", gen) and canSurv() then
		mode = "near"
		h = repairBegin(g, true)
	end
	if not h then
		failGen[m] = os.clock() + 20
		once("rep_fail", "Reparar", "El servidor rechazó la reparación.")
		return
	end
	if mode == "far" then
		once("rep_far", "Reparar", "Reparando a distancia.")
	else
		once("rep_near", "Reparar", "El servidor exige cercanía: reparando desde el generador.")
	end

	local lastProg, lastChange, lastAction = genProgress(m), os.clock(), os.clock()
	local restarts = 0
	while live("Repair", gen) and canSurv() do
		if genDone(g) then break end
		if actionState() == "repair" then lastAction = os.clock() end
		local p = genProgress(m)
		if p > lastProg + 1e-3 then lastProg, lastChange = p, os.clock() end
		if os.clock() - lastAction > 2 or os.clock() - lastChange > 6 then
			restarts += 1
			repairEnd(h)
			h = nil
			if restarts > 3 then
				failGen[m] = os.clock() + 20
				break
			end
			task.wait(0.3)
			h = repairBegin(g, mode == "near")
			if not h then
				failGen[m] = os.clock() + 20
				break
			end
			lastAction, lastChange = os.clock(), os.clock()
		end
		if mode == "near" then
			local rr = root()
			if rr and (rr.Position - g.body.Position).Magnitude > 14 then
				tpTo(g.body.Position + Vector3.new(4, 3, 0), g.body.Position)
			end
		end
		task.wait(0.3)
	end
	if h then repairEnd(h) end
end

local function repairStep()
	if not canSurv() then return end
	local r = root()
	local best, bd
	local now = os.clock()
	for _, g in ipairs(refreshGens()) do
		local m = g.model
		if m.Parent and (failGen[m] or 0) < now and not genDone(g) then
			local d = (g.body.Position - r.Position).Magnitude
			if not bd or d < bd then best, bd = g, d end
		end
	end
	if best then repairGen(best) end
end

local healSkip = setmetatable({}, { __mode = "k" })
local healShape = 1

local function isInjured(c, h)
	if h.Health < h.MaxHealth then return true end
	local pr = c:FindFirstChild("HumanoidRootPart")
	return pr ~= nil and pr:GetAttribute("CanGetHealed") == true
end

local function nextInjured()
	local r = root()
	local best, bd
	for _, p in ipairs(Players:GetPlayers()) do
		local c = p.Character
		if p ~= lp and c and charRole(c) == "Survivor" then
			local h = humanoidOf(c)
			local pr = c:FindFirstChild("HumanoidRootPart")
			if h and pr and h.Health > 0 and isInjured(c, h)
				and c:GetAttribute("IsHooked") ~= true and c:GetAttribute("IsCarried") ~= true
				and (healSkip[p] or 0) < os.clock() then
				local d = (pr.Position - r.Position).Magnitude
				if not bd or d < bd then best, bd = p, d end
			end
		end
	end
	return best
end

local function healBegin(p, near)
	local c = lp.Character
	local tc = p.Character
	local tr = tc and tc:FindFirstChild("HumanoidRootPart")
	local rem = remote("Healing", "HealEvent")
	if not (c and tc and tr and rem) then return nil end
	if near then
		tpTo((tr.CFrame * CFrame.new(0, 0, 3)).Position, tr.Position)
		task.wait(0.3)
	end
	local shapes = { tc, tr }
	for i = 0, #shapes - 1 do
		local idx = ((healShape - 1 + i) % #shapes) + 1
		local target = shapes[idx]
		local id = newId()
		setCtl("HealRequestId", id)
		setCtl("isHealing", true)
		local base = tonumber(tc:GetAttribute("HealProgress")) or 0
		fire(rem, target, true, id, c)
		local ok = waitFor(function()
			return actionState() == "heal" or tc:GetAttribute("IsBeingHealed") == true
				or (tonumber(tc:GetAttribute("HealProgress")) or 0) > base + 1e-3
		end, 1.2)
		if ok then
			healShape = idx
			return { target = target, id = id }
		end
		fire(rem, target, false, id, c)
		setCtl("isHealing", false)
	end
	return nil
end

local function healEnd(h)
	local c = lp.Character
	if c then fire(remote("Healing", "HealEvent"), h.target, false, h.id, c) end
	setCtl("isHealing", false)
end

local function healStep()
	local gen = loopGen.Medic
	if not canSurv() then return end
	local p = nextInjured()
	if not p then return end

	local mode = "far"
	local h = healBegin(p, false)
	if not h and live("Medic", gen) and canSurv() then
		mode = "near"
		h = healBegin(p, true)
	end
	if not h then
		healSkip[p] = os.clock() + 10
		once("heal_fail", "Curar", "El servidor rechazó la curación.")
		return
	end
	if mode == "far" then
		once("heal_far", "Curar", "Curando a distancia.")
	else
		once("heal_near", "Curar", "El servidor exige cercanía: curando desde el objetivo.")
	end

	local t0, lastAction = os.clock(), os.clock()
	local healed = false
	while live("Medic", gen) and canSurv() do
		local tc = p.Character
		local th = humanoidOf(tc)
		if not tc or not th or th.Health <= 0 or tc:GetAttribute("IsHooked") == true or tc:GetAttribute("IsCarried") == true then break end
		if not isInjured(tc, th) then
			healed = true
			break
		end
		if os.clock() - t0 > HEAL_TIME then break end
		if actionState() == "heal" then lastAction = os.clock() end
		if os.clock() - lastAction > 2 then
			healEnd(h)
			h = healBegin(p, mode == "near")
			if not h then break end
			lastAction = os.clock()
		end
		if mode == "near" then
			local tr = tc:FindFirstChild("HumanoidRootPart")
			local r = root()
			if tr and r and (tr.Position - r.Position).Magnitude > 8 then
				tpTo((tr.CFrame * CFrame.new(0, 0, 3)).Position, tr.Position)
			end
		end
		task.wait(0.3)
	end
	if h then healEnd(h) end
	if not healed then healSkip[p] = os.clock() + 10 end
end

local CRAWL_MAX = 11
local MOVE_GRACE = 0.6
local DOWN_ATTRS = { "Downed", "Knocked", "IsDowned", "Crawling" }
local TAKEN_ATTRS = { "IsHooked", "IsCarried", "HeldByPlayer" }
local moveT = setmetatable({}, { __mode = "k" })
local lastPos = setmetatable({}, { __mode = "k" })

local function trackMovement()
	for _, p in ipairs(Players:GetPlayers()) do
		local c = p.Character
		local r = c and c:FindFirstChild("HumanoidRootPart")
		if r then
			local last = lastPos[p]
			local v = r.AssemblyLinearVelocity
			if (last and (r.Position - last).Magnitude > 0.35) or (v.X * v.X + v.Z * v.Z) > 4 then
				moveT[p] = os.clock()
			end
			lastPos[p] = r.Position
		end
	end
end

local function syncTrack()
	if S.Hunt or S.Spikes then
		if not S.Track then startLoop("Track", 0.1, trackMovement) end
	else
		stopLoop("Track")
	end
end

local function isMoving(p)
	local t = moveT[p]
	return t ~= nil and os.clock() - t < MOVE_GRACE
end

local function anyAttr(p, c, list)
	for i = 1, #list do
		local k = list[i]
		if (c and c:GetAttribute(k) == true) or (p and p:GetAttribute(k) == true) then
			return true
		end
	end
	return false
end

local function survState(p)
	local c = p.Character
	if not c or charRole(c) ~= "Survivor" then return nil end
	local h = humanoidOf(c)
	if not h or h.Health <= 0 or c:GetAttribute("Dead") == true or p:GetAttribute("Dead") == true then
		return "Dead"
	end
	if anyAttr(p, c, TAKEN_ATTRS) then return "Taken" end
	if anyAttr(p, c, DOWN_ATTRS) then return "Down" end
	local hrp = c:FindFirstChild("HumanoidRootPart")
	if h.Health >= h.MaxHealth and not (hrp and hrp:GetAttribute("CanGetHealed") == true) then return "Healthy" end
	if h.WalkSpeed <= CRAWL_MAX then return "Down" end
	if isMoving(p) then return "WoundedMoving" end
	return "Wounded"
end

local function holdingNow()
	local c = lp.Character
	return c ~= nil and c:GetAttribute("IsCarrying") == true
end

local hookUsed = setmetatable({}, { __mode = "k" })
local placeSkip = setmetatable({}, { __mode = "k" })
local carryShape, hookShape = 1, 1

local function pickHook(from)
	local map = workspace:FindFirstChild("Map")
	local folder = map and map:FindFirstChild("Hooks")
	if not folder then return nil end
	local best, bd
	for _, h in ipairs(folder:GetChildren()) do
		if (hookUsed[h] or 0) < os.clock() then
			local pt = h:FindFirstChild("HookPoint") or h:FindFirstChild("HitBox") or h.PrimaryPart
			if pt then
				local d = (pt.Position - from).Magnitude
				if not bd or d < bd then best, bd = h, d end
			end
		end
	end
	return best
end

local function carryBegin(p, near)
	local c = lp.Character
	local tc = p.Character
	local tr = tc and tc:FindFirstChild("HumanoidRootPart")
	local rem = remote("Carry", "CarrySurvivorEvent")
	if not (c and tc and tr and rem) then return false end
	if near then
		tpTo((tr.CFrame * CFrame.new(0, 0, 3)).Position, tr.Position)
		task.wait(0.35)
	end
	local shapes = { tc, tr }
	for i = 0, #shapes - 1 do
		local idx = ((carryShape - 1 + i) % #shapes) + 1
		fire(rem, shapes[idx])
		if waitFor(function() return holdingNow() or tc:GetAttribute("IsCarried") == true end, 1.2) then
			carryShape = idx
			return true
		end
	end
	return false
end

local function hookBegin(p, near)
	local c = lp.Character
	local tc = p.Character
	local r = root()
	local rem = remote("Carry", "HookEvent")
	if not (c and tc and r and rem) then return false end
	local hook = pickHook(r.Position)
	if not hook then
		once("no_hook", "Ganchos", "No hay ganchos libres en el mapa.")
		return false
	end
	local pt = hook:FindFirstChild("HookPoint")
	local hit = hook:FindFirstChild("HitBox")
	if near then
		local base = (pt or hit or hook.PrimaryPart).Position
		tpTo(base + Vector3.new(0, 3, 3), base)
		task.wait(0.4)
	end
	local shapes = {}
	shapes[#shapes + 1] = hook
	if pt then shapes[#shapes + 1] = pt end
	if hit then shapes[#shapes + 1] = hit end
	for i = 0, #shapes - 1 do
		local idx = ((hookShape - 1 + i) % #shapes) + 1
		fire(rem, shapes[idx], newId(), c)
		if waitFor(function() return tc:GetAttribute("IsHooked") == true or not holdingNow() end, 1.2) then
			hookShape = idx
			hookUsed[hook] = os.clock() + 40
			return true
		end
	end
	hookUsed[hook] = os.clock() + 6
	return false
end

local function placeOne(p)
	if not holdingNow() then
		local got = carryBegin(p, false)
		if not got and S.Spikes then got = carryBegin(p, true) end
		if not got then
			once("carry_fail", "Cargar", "El servidor rechazó cargar al sobreviviente.")
			return false
		end
	end
	local ok = hookBegin(p, false)
	if not ok and S.Spikes and holdingNow() then ok = hookBegin(p, true) end
	if not ok then
		once("hook_fail", "Ganchos", "El servidor rechazó colgar al sobreviviente.")
	end
	return ok
end

local function nextToPlace()
	local r = root()
	local best, bd
	local carrying = holdingNow()
	for _, p in ipairs(Players:GetPlayers()) do
		local c = p.Character
		if p ~= lp and c then
			local st = survState(p)
			if st == "Taken" and carrying and c:GetAttribute("IsCarried") == true then
				return p
			end
			if (st == "Down" or st == "Wounded") and (placeSkip[p] or 0) < os.clock() then
				local pr = c:FindFirstChild("HumanoidRootPart")
				if pr then
					local d = (pr.Position - r.Position).Magnitude
					if not bd or d < bd then best, bd = p, d end
				end
			end
		end
	end
	return best
end

local huntTarget, huntConn
local huntSkip = setmetatable({}, { __mode = "k" })

local function targetOk(p)
	local c = p.Character
	if p == lp or not c then return false end
	local st = survState(p)
	if st ~= "Healthy" and st ~= "WoundedMoving" then return false end
	if isDown(c) then return false end
	return c:FindFirstChild("HumanoidRootPart") ~= nil
end

local function nextTarget()
	local r = root()
	local best, bd
	for _, p in ipairs(Players:GetPlayers()) do
		if targetOk(p) and (huntSkip[p] or 0) < os.clock() then
			local d = (p.Character.HumanoidRootPart.Position - r.Position).Magnitude
			if not bd or d < bd then best, bd = p, d end
		end
	end
	return best
end

local function attack(p)
	local r = rec.BasicAttack or rec.AttackEvent
	if r then
		local map = playerMapper(p)
		local args = table.pack(table.unpack(r.args, 1, r.args.n))
		for i = 1, args.n do args[i] = map(args[i]) end
		ourFire = true
		pcall(function() r.remote:FireServer(table.unpack(args, 1, args.n)) end)
		ourFire = false
		return
	end
	once("attack", "Herir a todos", "Ataca a mano una vez para que el script aprenda el ataque.", 7)
	fire(remote("Attacks", "BasicAttack"))
	fire(remote("", "AttackEvent"))
end

local function huntFollow()
	if placing or not huntTarget then return end
	local r = root()
	local tc = huntTarget.Character
	local tr = tc and tc:FindFirstChild("HumanoidRootPart")
	if not (r and tr) then return end
	local pos = (tr.CFrame * CFrame.new(0, 0, 3)).Position
	r.CFrame = CFrame.lookAt(pos, tr.Position)
	r.AssemblyLinearVelocity = Vector3.zero
end

local function huntStep()
	local gen = loopGen.Hunt
	if placing or not canKill() then
		huntTarget = nil
		return
	end
	local t = nextTarget()
	if not t then
		huntTarget = nil
		return
	end
	huntTarget = t
	local t0, last = os.clock(), 0
	while live("Hunt", gen) and not placing and canKill() and targetOk(t) and os.clock() - t0 < 10 do
		if os.clock() - last >= SLASH_DELAY then
			last = os.clock()
			attack(t)
		end
		task.wait(0.03)
	end
	if targetOk(t) and not placing then huntSkip[t] = os.clock() + 8 end
	huntTarget = nil
end

local function spikesStep()
	if not canKill() then return end
	local p = nextToPlace()
	if not p then return end
	placing = true
	huntTarget = nil
	local ok, res = pcall(placeOne, p)
	placing = false
	if not (ok and res) then placeSkip[p] = os.clock() + 8 end
end

local exitCache, exitT, fullScanT = {}, 0, -math.huge
local leverCache, leverT = {}, 0

local function exitFolders()
	local out = {}
	local map = workspace:FindFirstChild("Map")
	if map then
		for _, d in ipairs(map:GetChildren()) do
			if d:IsA("Folder") and d.Name:match("^Exit%d*$") then
				out[#out + 1] = d
			end
		end
	end
	return out, map
end

local function exitParts()
	if os.clock() - exitT < 5 and (#exitCache == 0 or exitCache[1].Parent) then return exitCache end
	exitT = os.clock()
	local list, all = {}, {}
	local folders, map = exitFolders()
	local function scan(top)
		for _, d in ipairs(top:GetDescendants()) do
			if d.Name == "Fininshline" and d:IsA("BasePart") then
				all[#all + 1] = d
				if not d.CanCollide and d.Size.Y < 3 then list[#list + 1] = d end
			end
		end
	end
	for _, f in ipairs(folders) do scan(f) end
	if #all == 0 and map and os.clock() - fullScanT > 30 then
		fullScanT = os.clock()
		scan(map)
	end
	exitCache = #list > 0 and list or all
	return exitCache
end

local function nearestLever()
	local r = root()
	if not r then return nil end
	if os.clock() - leverT > 8 or (#leverCache > 0 and not leverCache[1].Parent) then
		leverT = os.clock()
		leverCache = {}
		for _, f in ipairs((exitFolders())) do
			for _, d in ipairs(f:GetDescendants()) do
				if d.Name == "ExitLever" and d:IsA("Model") then leverCache[#leverCache + 1] = d end
			end
		end
	end
	local best, bd
	for _, m in ipairs(leverCache) do
		local tp = m:FindFirstChild("Tp") or m:FindFirstChild("Main")
		if tp then
			local d = (tp.Position - r.Position).Magnitude
			if not bd or d < bd then best, bd = m, d end
		end
	end
	return best
end

local function escapeNow()
	local r = root()
	if not r then return false end
	local best, bd
	for _, p in ipairs(exitParts()) do
		local d = (p.Position - r.Position).Magnitude
		if not bd or d < bd then best, bd = p, d end
	end
	if not best then return false end
	if bd > 5 then
		r.CFrame = CFrame.new(best.Position + Vector3.new(0, 3, 0))
		task.wait(0.1)
	end
	if firetouchinterest then
		pcall(function()
			firetouchinterest(r, best, 0)
			task.wait()
			firetouchinterest(r, best, 1)
		end)
	end
	return true
end

local leverAt = 0
local function escapeStep()
	if not canSurv() then return end
	if os.clock() - leverAt > 20 then
		leverAt = os.clock()
		local lv = nearestLever()
		local rem = remote("Exit", "LeverEvent")
		local c = lp.Character
		if lv and rem and c then
			local id = newId()
			setCtl("ExitRequestId", id)
			setCtl("isExiting", true)
			fire(rem, lv, true, id, c)
			task.wait(4)
			fire(rem, lv, false, id, c)
			setCtl("isExiting", false)
		end
	end
	escapeNow()
end

local espFolder = Instance.new("Folder")
espFolder.Name = "NX_ESP"
espFolder.Parent = (gethui and gethui()) or game:GetService("CoreGui")
local boxes = {}

local function espClear()
	for inst, h in pairs(boxes) do
		h:Destroy()
		boxes[inst] = nil
	end
end

local function espStep()
	local wanted = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local c = p.Character
		if p ~= lp and c then
			local h = humanoidOf(c)
			if h and h.Health > 0 then
				local role = charRole(c)
				if role == "Killer" and S.ESPKiller then
					wanted[c] = RED
				elseif role == "Survivor" and S.ESPSurv then
					wanted[c] = GREEN
				end
			end
		end
	end
	if S.ESPGen then
		for _, g in ipairs(refreshGens()) do
			if g.model.Parent then wanted[g.model] = genDone(g) and GREEN or YELLOW end
		end
	end
	for inst, h in pairs(boxes) do
		if not wanted[inst] or not inst.Parent then
			h:Destroy()
			boxes[inst] = nil
		end
	end
	for inst, color in pairs(wanted) do
		local h = boxes[inst]
		if not h then
			h = Instance.new("Highlight")
			h.FillTransparency = 0.75
			h.OutlineTransparency = 0.15
			h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			h.Adornee = inst
			h.Parent = espFolder
			boxes[inst] = h
		end
		h.FillColor = color
		h.OutlineColor = color
	end
end

local function espRefresh()
	if S.ESPKiller or S.ESPSurv or S.ESPGen then
		if not S.ESP then startLoop("ESP", 1, espStep) end
	else
		stopLoop("ESP")
		espClear()
	end
end

local want = { fog = {}, dark = {} }
local saved = {}
local gfxConns = { fog = {}, dark = {} }

local function anyWant(kind)
	for _, v in pairs(want[kind]) do
		if v then return true end
	end
	return false
end

local function setp(o, k, v)
	if o[k] ~= v then o[k] = v end
end

local function atmosphere()
	return Lighting:FindFirstChildOfClass("Atmosphere")
end

local function save(key, getter)
	if saved[key] == nil then saved[key] = getter() end
end

local function disconnectAll(list)
	for i = #list, 1, -1 do
		list[i]:Disconnect()
		list[i] = nil
	end
end

local function applyFogValues()
	local atm = atmosphere()
	save("FogEnd", function() return Lighting.FogEnd end)
	save("FogStart", function() return Lighting.FogStart end)
	setp(Lighting, "FogEnd", 1e6)
	setp(Lighting, "FogStart", 1e6)
	if atm then
		save("Density", function() return atm.Density end)
		save("Haze", function() return atm.Haze end)
		setp(atm, "Density", 0)
		setp(atm, "Haze", 0)
	end
end

local function applyDarkValues()
	save("Brightness", function() return Lighting.Brightness end)
	save("Ambient", function() return Lighting.Ambient end)
	save("OutdoorAmbient", function() return Lighting.OutdoorAmbient end)
	save("ClockTime", function() return Lighting.ClockTime end)
	setp(Lighting, "Brightness", 3)
	setp(Lighting, "Ambient", Color3.fromRGB(200, 200, 200))
	setp(Lighting, "OutdoorAmbient", Color3.fromRGB(200, 200, 200))
	setp(Lighting, "ClockTime", 14)
end

local function restore(keys, target)
	for _, k in ipairs(keys) do
		if saved[k] ~= nil then
			pcall(function() target[k] = saved[k] end)
			saved[k] = nil
		end
	end
end

local function refreshFog()
	disconnectAll(gfxConns.fog)
	if anyWant("fog") then
		applyFogValues()
		for _, prop in ipairs({ "FogEnd", "FogStart" }) do
			gfxConns.fog[#gfxConns.fog + 1] = Lighting:GetPropertyChangedSignal(prop):Connect(applyFogValues)
		end
		local atm = atmosphere()
		if atm then
			for _, prop in ipairs({ "Density", "Haze" }) do
				gfxConns.fog[#gfxConns.fog + 1] = atm:GetPropertyChangedSignal(prop):Connect(applyFogValues)
			end
		end
	else
		restore({ "FogEnd", "FogStart" }, Lighting)
		local atm = atmosphere()
		if atm then restore({ "Density", "Haze" }, atm) end
	end
end

local function refreshDark()
	disconnectAll(gfxConns.dark)
	if anyWant("dark") then
		applyDarkValues()
		for _, prop in ipairs({ "Brightness", "Ambient", "OutdoorAmbient", "ClockTime" }) do
			gfxConns.dark[#gfxConns.dark + 1] = Lighting:GetPropertyChangedSignal(prop):Connect(applyDarkValues)
		end
	else
		restore({ "Brightness", "Ambient", "OutdoorAmbient", "ClockTime" }, Lighting)
	end
end

local fpsConns = {}
local fpsOptions = { "noshadows", "lowGraphics", "filmgrain", "enableblood", "clothragdoll", "epilepsymode" }
local fpsOptionValue = { noshadows = true, lowGraphics = true, filmgrain = false, enableblood = false, clothragdoll = false, epilepsymode = true }
local fpsPrev = {}

local OFF_CLASS = {
	ParticleEmitter = true, Beam = true, Trail = true, Fire = true, Smoke = true, Sparkles = true,
	PointLight = true, SpotLight = true, SurfaceLight = true,
	BloomEffect = true, DepthOfFieldEffect = true, SunRaysEffect = true, BlurEffect = true,
	ColorCorrectionEffect = true,
}

local function walkTree(top, fn, alive)
	local stack, n, visited = { top }, 1, 0
	while n > 0 do
		if alive and not alive() then return false end
		local node = stack[n]
		stack[n] = nil
		n -= 1
		for _, child in ipairs(node:GetChildren()) do
			n += 1
			stack[n] = child
		end
		if node ~= top then pcall(fn, node) end
		visited += 1
		if visited % 400 == 0 then task.wait() end
	end
	return true
end

local TUNE_CLASS = {
	MeshPart = true, Part = true, UnionOperation = true, WedgePart = true,
	SurfaceAppearance = true, Decal = true, Texture = true,
}
for cn in pairs(OFF_CLASS) do TUNE_CLASS[cn] = true end

local function fpsTune(d)
	local cn = d.ClassName
	if OFF_CLASS[cn] then
		if d.Enabled then d.Enabled = false end
	elseif cn == "MeshPart" then
		if d.CastShadow then d.CastShadow = false end
		if d.RenderFidelity ~= Enum.RenderFidelity.Performance then d.RenderFidelity = Enum.RenderFidelity.Performance end
		if d.Reflectance ~= 0 then d.Reflectance = 0 end
	elseif cn == "SurfaceAppearance" then
		local m = workspace:FindFirstChild("Map")
		if m and d:IsDescendantOf(m) then d:Destroy() end
	elseif cn == "Decal" or cn == "Texture" then
		local m = workspace:FindFirstChild("Map")
		if m and d:IsDescendantOf(m) and d.Transparency < 1 then d.Transparency = 1 end
	else
		if d.CastShadow then d.CastShadow = false end
		if d.Reflectance ~= 0 then d.Reflectance = 0 end
	end
end

local function fpsLighting()
	save("GlobalShadows", function() return Lighting.GlobalShadows end)
	if Lighting.GlobalShadows then Lighting.GlobalShadows = false end
	pcall(function() Lighting.EnvironmentDiffuseScale = 0 end)
	pcall(function() Lighting.EnvironmentSpecularScale = 0 end)
	pcall(function() Lighting.ShadowSoftness = 0 end)
	pcall(function() sethiddenproperty(Lighting, "Technology", Enum.Technology.Compatibility) end)
	for _, e in ipairs(Lighting:GetChildren()) do
		if OFF_CLASS[e.ClassName] then fpsTune(e) end
	end
	local atm = atmosphere()
	if atm then
		setp(atm, "Density", 0)
		setp(atm, "Haze", 0)
	end
	local terrain = workspace:FindFirstChildOfClass("Terrain")
	if terrain then
		pcall(function() terrain.WaterWaveSize = 0 end)
		pcall(function() terrain.WaterWaveSpeed = 0 end)
		pcall(function() terrain.WaterReflectance = 0 end)
		pcall(function() terrain.Decoration = false end)
		pcall(function() sethiddenproperty(terrain, "Decoration", false) end)
	end
	pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level01 end)
	pcall(function() settings().Rendering.MeshPartDetailLevel = Enum.MeshPartDetailLevel.Level04 end)
end

local function fpsOptionsApply(on)
	local rem = remote("Options", "changeoption")
	if not rem then
		once("fps_opt", "FPS", "No existe el remote de opciones del juego.")
		return
	end
	if on then
		for _, k in ipairs(fpsOptions) do
			if fpsPrev[k] == nil then fpsPrev[k] = lp:GetAttribute(k) end
		end
		task.spawn(function()
			for _, k in ipairs(fpsOptions) do
				if not S.FPS then return end
				fire(rem, k, fpsOptionValue[k])
				task.wait(0.15)
			end
			task.wait(1)
			local okList, badList = {}, {}
			for _, k in ipairs(fpsOptions) do
				if lp:GetAttribute(k) == fpsOptionValue[k] then
					okList[#okList + 1] = k
				else
					badList[#badList + 1] = k
				end
			end
			notify("FPS", "Opciones del juego aplicadas: " .. (#okList > 0 and table.concat(okList, ", ") or "ninguna")
				.. (#badList > 0 and (". No aceptadas: " .. table.concat(badList, ", ")) or ""), 8)
		end)
	else
		for _, k in ipairs(fpsOptions) do
			local prev = fpsPrev[k]
			if prev ~= nil then fire(rem, k, prev) end
			fpsPrev[k] = nil
		end
	end
end

local fpsGen = 0
local function fpsEnable()
	fpsGen += 1
	local gen = fpsGen
	want.dark.fps = true
	want.fog.fps = true
	refreshDark()
	refreshFog()
	fpsLighting()
	fpsOptionsApply(true)
	if setfpscap then pcall(setfpscap, 0) end

	fpsConns[#fpsConns + 1] = workspace.DescendantAdded:Connect(function(d)
		if TUNE_CLASS[d.ClassName] then pcall(fpsTune, d) end
	end)
	fpsConns[#fpsConns + 1] = Lighting.ChildAdded:Connect(function(d)
		if OFF_CLASS[d.ClassName] then pcall(fpsTune, d) end
	end)
	fpsConns[#fpsConns + 1] = Lighting:GetPropertyChangedSignal("GlobalShadows"):Connect(function()
		if S.FPS and Lighting.GlobalShadows then Lighting.GlobalShadows = false end
	end)

	task.spawn(function()
		local done = walkTree(workspace, function(d)
			if TUNE_CLASS[d.ClassName] then fpsTune(d) end
		end, function() return S.FPS and fpsGen == gen end)
		if done then notify("FPS", "Optimización del mapa completada.", 4) end
	end)
end

local function fpsDisable()
	fpsGen += 1
	disconnectAll(fpsConns)
	want.dark.fps = false
	want.fog.fps = false
	refreshDark()
	refreshFog()
	fpsOptionsApply(false)
	pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level03 end)
	restore({ "GlobalShadows" }, Lighting)
	if setfpscap then pcall(setfpscap, 60) end
end

local PERF_FX = { Beam = true, Trail = true, Fire = true, Smoke = true, Sparkles = true }
local PERF_LIGHT = { PointLight = true, SpotLight = true, SurfaceLight = true }

local function perfTune(d)
	local cn = d.ClassName
	if cn == "ParticleEmitter" then
		d.Enabled = false
		d.Rate = 0
		d.Lifetime = NumberRange.new(0)
	elseif PERF_FX[cn] then
		d.Enabled = false
	elseif PERF_LIGHT[cn] then
		if d.Shadows then d.Shadows = false end
	elseif cn == "MeshPart" then
		if d.CastShadow then d.CastShadow = false end
		if d.RenderFidelity ~= Enum.RenderFidelity.Performance then d.RenderFidelity = Enum.RenderFidelity.Performance end
	elseif d:IsA("BasePart") then
		if d.CastShadow then d.CastShadow = false end
	end
end

local function perfLighting()
	for _, e in ipairs(Lighting:GetChildren()) do
		if e:IsA("BloomEffect") or e:IsA("DepthOfFieldEffect") or e:IsA("SunRaysEffect")
			or (e:IsA("BlurEffect") and e.Name == "Blur") then
			if e.Enabled then e.Enabled = false end
		end
	end
	if Lighting.GlobalShadows then Lighting.GlobalShadows = false end
	local terrain = workspace:FindFirstChildOfClass("Terrain")
	if terrain then
		pcall(function() terrain.WaterWaveSize = 0 end)
		pcall(function() terrain.WaterWaveSpeed = 0 end)
		pcall(function() terrain.Decoration = false end)
		pcall(function() sethiddenproperty(terrain, "Decoration", false) end)
	end
end

task.spawn(function()
	pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level03 end)
	local tuned = setmetatable({}, { __mode = "k" })
	local function watchMap(m)
		if m and not tuned[m] then
			tuned[m] = true
			task.spawn(walkTree, m, perfTune)
			m.DescendantAdded:Connect(function(d) pcall(perfTune, d) end)
		end
	end
	workspace.ChildAdded:Connect(function(ch)
		if ch.Name == "Map" then watchMap(ch) end
	end)
	while true do
		pcall(perfLighting)
		pcall(function() watchMap(workspace:FindFirstChild("Map")) end)
		task.wait(10)
	end
end)

Window = Library:CreateWindow({
	Title = "NEXVYRHUB | DISTRITO [v1.4]",
	Author = "By 7.dui",
	Style = "Pegasus",
	Animations = false,
	Transitions = true,
	ToggleKey = Enum.KeyCode.LeftControl,
	Topbar = { Height = 44, ButtonsType = "Default" }
})

local SecSurv = Window:Section({ Title = "Sobreviviente", Opened = true })
local SecVis = Window:Section({ Title = "Visuales", Opened = true })
local SecKiller = Window:Section({ Title = "Asesino", Opened = true })

local TabRepair = SecSurv:Tab({ Title = "Auto Reaparición", Icon = "refresh-cw" })
TabRepair:Toggle({
	Title = "Reparar generadores",
	Value = false,
	Callback = function(v)
		if v then
			table.clear(doneGens)
			table.clear(failGen)
			startLoop("Repair", 0.5, repairStep)
		else
			stopLoop("Repair")
		end
	end,
})
TabRepair:Toggle({
	Title = "Skill check automático",
	Value = false,
	Callback = function(v)
		if v and not hookInstalled then
			once("hook_missing", "Skill check", "El ejecutor no soporta hookmetamethod.")
		end
		S.AutoSkill = v
	end,
})

local TabMed = SecSurv:Tab({ Title = "Médico", Icon = "heart-pulse" })
TabMed:Toggle({
	Title = "Curar a todos",
	Value = false,
	Callback = function(v)
		if v then
			table.clear(healSkip)
			startLoop("Medic", 0.5, healStep)
		else
			stopLoop("Medic")
		end
	end,
})

local TabEsc = SecSurv:Tab({ Title = "Escapar", Icon = "log-out" })
TabEsc:Toggle({
	Title = "Auto escapar",
	Value = false,
	Callback = function(v)
		if v then startLoop("Escape", 1, escapeStep) else stopLoop("Escape") end
	end,
})
TabEsc:Button({
	Title = "Teletransportar a la salida",
	Callback = function()
		task.spawn(function()
			if not escapeNow() then notify("Escapar", "No encontré la salida.", 4) end
		end)
	end,
})

local TabVis = SecVis:Tab({ Title = "Visuales", Icon = "eye" })
TabVis:Toggle({ Title = "ESP Asesino", Value = false, Callback = function(v) S.ESPKiller = v espRefresh() end })
TabVis:Toggle({ Title = "ESP Sobrevivientes", Value = false, Callback = function(v) S.ESPSurv = v espRefresh() end })
TabVis:Toggle({ Title = "ESP Generadores", Value = false, Callback = function(v) S.ESPGen = v espRefresh() end })

local TabGfx = SecVis:Tab({ Title = "Gráficos", Icon = "sun" })
TabGfx:Toggle({
	Title = "Quitar niebla",
	Value = false,
	Callback = function(v)
		S.NoFog = v
		want.fog.toggle = v
		refreshFog()
	end,
})
TabGfx:Toggle({
	Title = "Quitar oscuridad",
	Value = false,
	Callback = function(v)
		S.NoDark = v
		want.dark.toggle = v
		refreshDark()
	end,
})

local TabFps = SecVis:Tab({ Title = "FPS", Icon = "zap" })
TabFps:Toggle({
	Title = "Modo FPS",
	Value = false,
	Callback = function(v)
		S.FPS = v
		if v then fpsEnable() else fpsDisable() end
	end,
})

local TabHunt = SecKiller:Tab({ Title = "Herir a todos", Icon = "swords" })
TabHunt:Toggle({
	Title = "Herir a todos",
	Value = false,
	Callback = function(v)
		if v then
			if not hookInstalled then once("hook_missing2", "Herir a todos", "El ejecutor no soporta hookmetamethod.") end
			if not huntConn then huntConn = RunService.Heartbeat:Connect(huntFollow) end
			startLoop("Hunt", 0.2, huntStep)
		else
			stopLoop("Hunt")
			huntTarget = nil
			if huntConn then
				huntConn:Disconnect()
				huntConn = nil
			end
		end
		syncTrack()
	end,
})
TabHunt:Toggle({
	Title = "Colocar en espinas",
	Value = false,
	Callback = function(v)
		if v then
			table.clear(placeSkip)
			startLoop("Spikes", 0.5, spikesStep)
		else
			stopLoop("Spikes")
			placing = false
		end
		syncTrack()
	end,
})
