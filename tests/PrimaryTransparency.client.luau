-- Run in a Studio Play client with DoorClient active.
local RunService = game:GetService("RunService")
assert(RunService:IsStudio() and RunService:IsClient())
local folder = assert(workspace:WaitForChild("_DoorSystemClientRender", 15))
local rig = Instance.new("Model")
rig.Name = "VisibilityTest_" .. game:GetService("HttpService"):GenerateGUID(false)
local hinge = Instance.new("Part")
hinge.Name, hinge.Anchored, hinge.CanCollide = "Hinge", true, false
hinge.CFrame = workspace.CurrentCamera.CFrame * CFrame.new(0, -30, 0)
hinge.Parent = rig
local leaf = Instance.new("Model")
leaf.Name, leaf.Parent = "Leaf", rig
local root = hinge:Clone()
root.Name, root.Parent = "Root", leaf
local panel = root:Clone()
panel.Name, panel.Parent = "Panel", leaf
leaf.PrimaryPart = root
local visualName = "_Render_" .. rig.Name

local function waitFor(predicate)
	local deadline = os.clock() + 10
	repeat
		RunService.PreRender:Wait()
		if predicate() then return end
	until os.clock() >= deadline
	error("Timed out waiting for the door visual")
end

local ok, failure = pcall(function()
	rig.Parent = workspace
	rig:AddTag("DoorSystemDoor")
	local first = assert(folder:WaitForChild(visualName, 10))
	for _, alpha in {0.25, 1, 0} do
		root.Transparency = alpha
		waitFor(function()
			local visual = folder:FindFirstChild(visualName)
			return visual and visual.PrimaryPart and visual.PrimaryPart.Transparency == alpha
		end)
		assert(folder:FindFirstChild(visualName) == first, "Primary transparency replaced the visual")
		assert(root.LocalTransparencyModifier == 1, "Source became visible")
	end
	panel.Transparency = 0.5
	waitFor(function() return folder:FindFirstChild(visualName) ~= first end)
	local second = assert(folder:WaitForChild(visualName, 10))
	assert(second.Panel.Transparency == panel.Transparency)
	leaf.PrimaryPart = panel
	root.Transparency = 0.125
	waitFor(function()
		local visual = folder:FindFirstChild(visualName)
		return visual and visual.PrimaryPart == visual.Panel
	end)
end)
rig:Destroy()
assert(ok, failure)
return "PASS: primary opacity retains the clone, other parts and primary replacement refresh it"
