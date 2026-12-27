--[[
	CreatureModel  ·  ModuleScript  ·  ReplicatedStorage  ·  Phase 6
	The body of The Stalker («El Acechador») and the way it moves.
	  · CreatureModel.build(cframe): builds the model (no Humanoid, no sounds). The server uses
	    it for the real creature and the clients for the escape sequence and the apparitions.
	  · CreatureModel.joints(model): the joints of an already built model.
	  · CreatureModel.animate(joints, state, dt, mode, speed): moves it for one frame. Call it
	    from the client in RunService.PreSimulation. state is a table you keep between calls.
	    Modes: "idle", "walk", "stalk", "chase", "reach" (arms stretched out toward you) and
	    "stare" (still, with its head tilting).
	Contract with the jumpscare: the head is called Head and the eyes are its only Neon parts.
]]

local CreatureModel = {}

local M = Enum.Material
local SKIN = Color3.fromRGB(150, 150, 141)
local BONE = Color3.fromRGB(122, 118, 104)
local RAGS = Color3.fromRGB(64, 70, 64)
local BLACK = Color3.fromRGB(8, 7, 8)
local BLOOD = Color3.fromRGB(58, 10, 10)
local TEETH = Color3.fromRGB(205, 198, 170)

CreatureModel.EYES = Color3.fromRGB(120, 220, 255)

local function rad(x)
	return math.rad(x)
end

function CreatureModel.build(cframe)
	local model = Instance.new("Model")
	model.Name = "Acechador"

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Transparency = 1
	root.CFrame = cframe
	root.Parent = model
	model.PrimaryPart = root

	-- offset: where the part is at rest, relative to the root (feet at y = -4, looks toward -Z)
	local function piece(name, size, offset, color, material, round)
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.CFrame = cframe * offset
		part.Color = color
		part.Material = material or M.SmoothPlastic
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true
		if round then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = part
		end
		part.Parent = model
		return part
	end

	local joints = {}
	local function joint(name, parent, part, pivot)
		local frame = cframe * CFrame.new(pivot)
		local motor = Instance.new("Motor6D")
		motor.Name = name
		motor.C0 = parent.CFrame:ToObjectSpace(frame)
		motor.C1 = part.CFrame:ToObjectSpace(frame)
		motor.Part0 = parent
		motor.Part1 = part
		motor.Parent = part
		joints[name] = motor
		return part
	end
	local function fix(parent, part)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = parent
		weld.Part1 = part
		weld.Parent = part
		return part
	end
	-- A long part between two points
	local function limb(name, from, to, width, color, material, round)
		local middle, length = (from + to) / 2, (to - from).Magnitude
		local look = CFrame.lookAt(middle, to, Vector3.new(0, 0, 1)) * CFrame.Angles(rad(90), 0, 0)
		return piece(name, Vector3.new(width, length + width * 0.6, width), look, color, material, round)
	end

	-- Trunk
	local pelvis = joint("Hips", root,
		piece("Pelvis", Vector3.new(1.3, 0.85, 0.85), CFrame.new(0, -0.6, 0.15), SKIN, nil, true), Vector3.new(0, -0.6, 0.15))
	local belly = joint("Waist", pelvis,
		piece("Belly", Vector3.new(0.82, 1.9, 0.55), CFrame.new(0, 0.35, 0.05) * CFrame.Angles(rad(-12), 0, 0), SKIN, nil, true),
		Vector3.new(0, -0.35, 0.15))
	local chest = joint("Spine", belly,
		piece("Chest", Vector3.new(1.62, 2, 1), CFrame.new(0, 1.6, -0.3) * CFrame.Angles(rad(-25), 0, 0), SKIN, nil, true),
		Vector3.new(0, 0.85, -0.05))
	for i = 0, 3 do -- ribs
		local width = 1.66 - math.abs(i - 1.2) * 0.16
		fix(chest, piece("Rib", Vector3.new(width, 0.13, 1.08 - i * 0.05),
			CFrame.new(0, 1.6, -0.3) * CFrame.Angles(rad(-25), 0, 0)
				* CFrame.new(0, 0.42 - i * 0.3, -0.03), BONE, nil, true))
	end
	for i = 0, 4 do -- backbone
		fix(chest, piece("Vertebra", Vector3.new(0.22, 0.24, 0.3),
			CFrame.new(0, 1.6, -0.3) * CFrame.Angles(rad(-25), 0, 0) * CFrame.new(0, 0.75 - i * 0.36, 0.52), BONE, nil, true))
	end

	-- Head
	local neck = joint("Neck", chest, limb("NeckPart", Vector3.new(0, 2.1, -0.5), Vector3.new(0, 3.1, -0.95), 0.42, SKIN, nil, true),
		Vector3.new(0, 2.25, -0.55))
	local head = joint("Skull", neck,
		piece("Head", Vector3.new(1.15, 1.65, 1.25), CFrame.new(0, 3.35, -1.1) * CFrame.Angles(rad(-6), 0, 0), SKIN, nil, true),
		Vector3.new(0, 2.95, -0.9))
	local eyes = {}
	for _, side in ipairs({ -1, 1 }) do
		fix(head, piece("Socket", Vector3.new(0.4, 0.36, 0.26), CFrame.new(side * 0.27, 3.48, -1.58) * CFrame.Angles(0, 0, rad(side * -14)),
			BLACK, nil, true))
		local eye = fix(head, piece("Eye", Vector3.new(0.14, 0.12, 0.08), CFrame.new(side * 0.27, 3.47, -1.71),
			CreatureModel.EYES, M.Neon, true))
		table.insert(eyes, eye)
	end
	fix(head, piece("Mouth", Vector3.new(0.62, 0.7, 0.32), CFrame.new(0, 2.93, -1.5), BLACK, nil, true))
	for i = -3, 3 do -- long, thin and crooked
		fix(head, piece("Tooth", Vector3.new(0.075, 0.3 + (i % 2) * 0.12, 0.07),
			CFrame.new(i * 0.078, 3.08 - math.abs(i) * 0.02, -1.63 + math.abs(i) * 0.012) * CFrame.Angles(0, 0, rad(i * 5)), TEETH, nil, true))
	end
	local jaw = joint("Jaw", head,
		piece("JawPart", Vector3.new(0.72, 0.34, 0.86), CFrame.new(0, 2.6, -1.26) * CFrame.Angles(rad(10), 0, 0), SKIN, nil, true),
		Vector3.new(0, 2.85, -0.85))
	for i = -3, 3 do
		fix(jaw, piece("Tooth", Vector3.new(0.07, 0.26 + ((i + 1) % 2) * 0.1, 0.07),
			CFrame.new(i * 0.075, 2.76, -1.6 + math.abs(i) * 0.015) * CFrame.Angles(0, 0, rad(i * -5)), TEETH, nil, true))
	end
	for i = 1, 11 do -- long wet hair, parted in the middle
		local side = i % 2 == 0 and 1 or -1
		local x = side * (0.2 + (i / 11) * 0.42)
		local length = 1.2 + (i * 7 % 5) * 0.2
		fix(head, piece("Hair", Vector3.new(0.24, length, 0.17),
			CFrame.new(x, 4.0 - length / 2, -0.8 - (i * 5 % 4) * 0.14) * CFrame.Angles(rad(4), 0, rad(side * 5)), BLACK, nil, true))
	end
	fix(head, piece("Scalp", Vector3.new(1.18, 0.95, 1.2), CFrame.new(0, 3.72, -0.93), BLACK, nil, true))

	-- Arms: far too long
	for _, side in ipairs({ -1, 1 }) do
		local name = side < 0 and "Left" or "Right"
		local shoulder = Vector3.new(side * 0.88, 2.1, -0.4)
		local elbow = Vector3.new(side * 1.15, 0.3, -0.2)
		local wrist = Vector3.new(side * 1.22, -1.85, -0.5)
		local upper = joint(name .. "Shoulder", chest, limb(name .. "UpperArm", shoulder, elbow, 0.42, SKIN, nil, true), shoulder)
		fix(upper, piece("Knob", Vector3.new(0.5, 0.46, 0.5), CFrame.new(shoulder), SKIN, nil, true))
		local fore = joint(name .. "Elbow", upper, limb(name .. "Forearm", elbow, wrist, 0.35, SKIN, nil, true), elbow)
		fix(fore, piece("Knob", Vector3.new(0.4, 0.42, 0.4), CFrame.new(elbow), SKIN, nil, true))
		local hand = joint(name .. "Wrist", fore,
			piece(name .. "Hand", Vector3.new(0.5, 0.55, 0.24), CFrame.new(side * 1.22, -2.08, -0.52), SKIN, nil, true), wrist)
		for f = -2, 1 do -- claws
			local base = Vector3.new(side * 1.22 + (f + 0.5) * 0.14, -2.28, -0.55)
			local tip = base + Vector3.new((f + 0.5) * 0.09, -0.85 + math.abs(f + 0.5) * 0.12, -0.22)
			fix(hand, limb("Finger", base, tip, 0.13, f == 0 and BLOOD or BONE, nil, true))
		end
	end

	-- Legs
	for _, side in ipairs({ -1, 1 }) do
		local name = side < 0 and "Left" or "Right"
		local hip = Vector3.new(side * 0.4, -0.75, 0.15)
		local knee = Vector3.new(side * 0.45, -2.4, -0.15)
		local ankle = Vector3.new(side * 0.45, -3.78, 0.1)
		local thigh = joint(name .. "Hip", pelvis, limb(name .. "Thigh", hip, knee, 0.56, SKIN, nil, true), hip)
		local shin = joint(name .. "Knee", thigh, limb(name .. "Shin", knee, ankle, 0.42, SKIN, nil, true), knee)
		fix(shin, piece("Knob", Vector3.new(0.44, 0.44, 0.44), CFrame.new(knee), SKIN, nil, true))
		fix(shin, piece(name .. "Foot", Vector3.new(0.4, 0.24, 1.15), CFrame.new(side * 0.45, -3.87, -0.25), SKIN, nil, true))
	end

	-- What is left of the hospital gown
	for i = 0, 7 do
		local angle = i / 8 * math.pi * 2
		local length = 1.5 + (i * 3 % 4) * 0.28
		fix(pelvis, piece("Rag", Vector3.new(0.52, length, 0.05),
			CFrame.new(math.sin(angle) * 0.66, -0.35 - length / 2, 0.12 + math.cos(angle) * 0.46)
				* CFrame.Angles(0, angle, 0) * CFrame.Angles(rad(-5), 0, rad(i % 2 * 4 - 2)), RAGS, M.Fabric))
	end
	-- Dried blood on the jaw and down the chest
	fix(jaw, piece("Blood", Vector3.new(0.6, 0.3, 0.7), CFrame.new(0, 2.55, -1.36) * CFrame.Angles(rad(10), 0, 0), BLOOD, nil, true))
	fix(chest, piece("Blood", Vector3.new(0.6, 1.5, 0.5),
		CFrame.new(0, 1.62, -0.3) * CFrame.Angles(rad(-25), 0, 0) * CFrame.new(0.08, 0.1, -0.29), BLOOD, nil, true))

	local glow = Instance.new("PointLight") -- a cold glow: sometimes you can see it coming
	glow.Color = CreatureModel.EYES
	glow.Brightness = 0.5
	glow.Range = 8
	glow.Shadows = false
	glow.Parent = head

	return { model = model, root = root, head = head, eyes = eyes, glow = glow, joints = joints }
end

function CreatureModel.joints(model)
	local joints = {}
	for _, object in ipairs(model:GetDescendants()) do
		if object:IsA("Motor6D") then
			joints[object.Name] = object
		end
	end
	return joints
end

---------------------------------------------------------------------------
-- Movement
---------------------------------------------------------------------------
-- Pitch, yaw and roll in degrees. In the model's axes: a positive pitch swings a hanging limb
-- forward and leans the trunk back.
local function pose(joints, state, name, alpha, pitch, yaw, roll, lift)
	local motor = joints[name]
	if not motor then
		return
	end
	local goal = CFrame.new(0, lift or 0, 0) * CFrame.Angles(rad(pitch), rad(yaw or 0), rad(roll or 0))
	local current = state.pose[name] or CFrame.identity
	current = current:Lerp(goal, alpha)
	state.pose[name] = current
	motor.Transform = current
end

function CreatureModel.animate(joints, state, dt, mode, speed)
	if not state.pose then
		state.pose = {}
		state.time = math.random() * 10
		state.phase = 0
		state.nextTwitch = 0
		state.tilt = 0
	end
	dt = math.min(dt, 0.1)
	state.time = state.time + dt
	speed = speed or 0
	local t = state.time
	local moving = speed > 1.5
	state.phase = state.phase + speed * dt * (mode == "chase" and 0.62 or 0.8)
	local swing = math.sin(state.phase)
	local cosine = math.cos(state.phase)
	local alpha = 1 - math.exp(-dt * (mode == "chase" and 22 or 13))

	-- Its head jerks to one side every so often
	if t >= state.nextTwitch then
		state.nextTwitch = t + 0.25 + math.random() * (mode == "chase" and 0.8 or 3.2)
		state.tilt = math.random() < 0.55 and 0 or (math.random() * 2 - 1) * (mode == "stare" and 48 or 30)
	end
	local tremble = math.noise(t * 14, 3.1) * (mode == "chase" and 9 or 3)
	local breath = math.sin(t * (mode == "chase" and 9 or 1.9))

	local stride, knee, lean, bob = 0, 0, 0, 0
	if moving then
		if mode == "chase" then
			stride, knee, lean, bob = 56, 78, -22, 0.22
		elseif mode == "stalk" then
			stride, knee, lean, bob = 26, 46, -16, 0.05
		else
			stride, knee, lean, bob = 32, 44, -4, 0.09
		end
	end

	pose(joints, state, "Hips", alpha, lean * 0.45, swing * 5, cosine * 3, math.abs(cosine) * bob - (mode == "stalk" and 0.5 or bob))
	pose(joints, state, "Waist", alpha, lean * 0.4 + breath * 1.2, -swing * 7, 0)
	pose(joints, state, "Spine", alpha, lean * 0.35 + breath * 1.6, -swing * 6, tremble * 0.3)
	pose(joints, state, "Neck", alpha, -lean * 0.55, 0, state.tilt * 0.35)
	pose(joints, state, "Skull", 1 - math.exp(-dt * 26), -lean * 0.5 + tremble * 0.4, tremble, state.tilt * 0.65)
	pose(joints, state, "LeftHip", alpha, swing * stride + (mode == "stalk" and 24 or 6), 0, -2)
	pose(joints, state, "RightHip", alpha, -swing * stride + (mode == "stalk" and 24 or 6), 0, 2)
	pose(joints, state, "LeftKnee", alpha, -math.max(0, cosine) * knee - (mode == "stalk" and 44 or 8), 0, 0)
	pose(joints, state, "RightKnee", alpha, -math.max(0, -cosine) * knee - (mode == "stalk" and 44 or 8), 0, 0)

	local jaw = 4 + math.max(0, breath) * 5
	if mode == "chase" then
		-- Runs with its arms reaching for you, clawing one after the other
		jaw = 38 + tremble
		pose(joints, state, "LeftShoulder", alpha, 92 - swing * 30, 8, -7 + tremble)
		pose(joints, state, "RightShoulder", alpha, 92 + swing * 30, -8, 7 + tremble)
		pose(joints, state, "LeftElbow", alpha, 26 + swing * 24, 0, 0)
		pose(joints, state, "RightElbow", alpha, 26 - swing * 24, 0, 0)
		pose(joints, state, "LeftWrist", alpha, 34 - swing * 30, 0, 0)
		pose(joints, state, "RightWrist", alpha, 34 + swing * 30, 0, 0)
	elseif mode == "reach" then
		jaw = 46 + tremble
		pose(joints, state, "LeftShoulder", alpha, 104 + tremble, 10, -4)
		pose(joints, state, "RightShoulder", alpha, 112 - tremble, -10, 4)
		pose(joints, state, "LeftElbow", alpha, 6, 0, 0)
		pose(joints, state, "RightElbow", alpha, 8, 0, 0)
		pose(joints, state, "LeftWrist", alpha, 24 + breath * 14, 0, 0)
		pose(joints, state, "RightWrist", alpha, 24 - breath * 14, 0, 0)
	else
		local arms = moving and 18 or 0
		pose(joints, state, "LeftShoulder", alpha, 6 - swing * arms, 0, -3 + breath)
		pose(joints, state, "RightShoulder", alpha, 6 + swing * arms, 0, 3 - breath)
		pose(joints, state, "LeftElbow", alpha, 14 + math.max(0, -swing) * arms, 0, 0)
		pose(joints, state, "RightElbow", alpha, 14 + math.max(0, swing) * arms, 0, 0)
		pose(joints, state, "LeftWrist", alpha, 10 + math.noise(t * 2, 7) * 26, 0, 0)
		pose(joints, state, "RightWrist", alpha, 10 + math.noise(t * 2, 9) * 26, 0, 0)
	end
	pose(joints, state, "Jaw", alpha, -jaw, 0, 0)
end

return CreatureModel
