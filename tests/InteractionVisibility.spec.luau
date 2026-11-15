-- Run in Studio Edit with the production sources; raycasts use real geometry.
return function(serverSource, clientSource)
	local fixture = Instance.new("Model")
	fixture.Name = "DoorVisibilityRegression"
	local function part(name, position, size, parent)
		local p = Instance.new("Part")
		p.Name, p.Anchored, p.Position, p.Size = name, true, position, size
		p.Parent = parent
		return p
	end
	local origin = Vector3.new(100000, 10000, 100000)
	local character = Instance.new("Model", fixture)
	local root = part("HumanoidRootPart", origin, Vector3.one, character)
	local head = part("Head", origin + Vector3.new(0, 1.5, 0), Vector3.one, character)
	local assembly = Instance.new("Model", fixture)
	local rig = Instance.new("Model", assembly)
	local slab = part("Collision", origin + Vector3.new(0, 0, -5), Vector3.new(4, 7, .4), rig)
	local attachment = Instance.new("Attachment", slab)
	attachment.Name = "PromptAttachment"
	local mirror = part("LocalMirror", slab.Position, slab.Size, fixture)
	mirror.CanQuery, mirror.CanCollide = false, false
	local anchor = part("PromptAnchor", slab.Position, Vector3.one * .1, rig)
	anchor.CanQuery, anchor.CanCollide = false, false
	local wall = part("Wall", origin + Vector3.new(0, 0, -2.5), Vector3.new(10, 10, .5), fixture)
	local leaf = {rig = rig, assembly = assembly, collision = slab, angle = 0, broken = false,
		promptAnchor = anchor, localCollision = mirror}
	for _, key in {"doorPrompt", "lockPrompt", "kickPrompt"} do
		leaf[key] = Instance.new("ProximityPrompt", attachment)
	end
	local function setting(_, _, key, fallback)
		if key == "LockPromptEnabled" or key == "AllowPlayerLocking" or key == "KickPromptEnabled" then return true end
		return fallback
	end
	local env = setmetatable({
		player = {Character = character}, rootCharacter = function() return root end,
		getCollisionPose = function() return slab.CFrame end,
		setting = setting, Config = {PromptValidationPadding = 0, PromptStackSpacing = 58,
			PromptEnabled = true, PromptDistance = 7, LockPromptDistance = 6, KickPromptDistance = 5.5},
		findAssembly = function() return assembly end, disableServerPromptsLocally = function() end,
		leafOrAssemblyLooksOpen = function() return false end, canPlayerAccess = function() return true end,
		promptBaseOffsets = {},
	}, {__index = getfenv()})
	local first = assert(serverSource:find("local function playerWithinInteractionRange(", 1, true))
	local last = assert(serverSource:find("local clientInteractRate:", first, true))
	local server = assert(loadstring(serverSource:sub(first, last - 1) .. "\nreturn playerWithinInteractionRange"))
	setfenv(server, env)
	local within = server()
	first = assert(clientSource:find("local function updateLocalPromptState(", 1, true))
	last = assert(clientSource:find("local function discoverAssembly(", first, true))
	local client = assert(loadstring(clientSource:sub(first, last - 1) .. "\nreturn updateLocalPromptState"))
	setfenv(client, env)
	local refresh = client()
	local state = {model = assembly}
	local calls = 0
	env.leafByRig, env.assemblies = {[rig] = leaf}, {[assembly] = state}
	env.assemblyHasActiveExternalCommand = function() return false end
	env.promptSetAssembly = function() calls += 1 end
	env.promptToggleAssembly = function() calls += 1 end
	env.DoorService = {ToggleLock = function() calls += 1 end, Kick = function() calls += 1 end}
	function env.player:GetAttribute() return nil end
	first = assert(serverSource:find("local clientInteractRate:", 1, true))
	last = assert(serverSource:find("interactEvent.OnServerEvent:Connect", first, true))
	local handler = assert(loadstring(serverSource:sub(first, last - 1) .. "\nreturn handleClientInteraction"))
	env.playerWithinInteractionRange = within
	setfenv(handler, env)
	local interact = handler()
	local function interactAll(expected)
		calls = 0
		for _, action in {"Open", "Close", "Toggle", "Lock", "Kick"} do
			task.wait(.08)
			interact(env.player, rig, action)
		end
		assert(calls == expected, "Server action handler bypassed visibility or rejected clear actions")
	end
	fixture.Parent = workspace
	local ok, result = pcall(function()
		assert(not within(env.player, leaf, 7), "Server accepted interaction through another room's wall")
		interactAll(0)
		refresh(leaf)
		assert(not leaf.doorPrompt.Enabled and not leaf.lockPrompt.Enabled and not leaf.kickPrompt.Enabled,
			"Blocked door actions remained visible")
		wall.Parent = nil
		assert(within(env.player, leaf, 7), "Clear door interaction rejected")
		interactAll(5)
		mirror.CanQuery = true
		refresh(leaf)
		assert(leaf.doorPrompt.Enabled and leaf.lockPrompt.Enabled and leaf.kickPrompt.Enabled,
			"Own door slab/mirror blocked its prompts")
		mirror.CanQuery = false
		root.Position += Vector3.new(0, 0, -10)
		head.Position += Vector3.new(0, 0, -10)
		assert(within(env.player, leaf, 7), "Clear interaction from the opposite side rejected")
		refresh(leaf)
		assert(leaf.doorPrompt.Enabled, "Opposite-side door prompt hidden")
		wall.Position = origin + Vector3.new(0, 0, -7.5)
		wall.Parent = fixture
		assert(not within(env.player, leaf, 7), "Opposite-side wall did not block interaction")
		refresh(leaf)
		assert(not leaf.doorPrompt.Enabled, "Opposite-side wall did not hide prompt")
		wall.Parent = nil
		root.Position = origin + Vector3.new(0, 0, 30)
		assert(not within(env.player, leaf, 7), "Out-of-range interaction accepted")
		return "PASS: walls block both sides; clear handles and mirrors work; distance enforced"
	end)
	wall:Destroy()
	fixture:Destroy()
	assert(ok, result)
	return result
end
