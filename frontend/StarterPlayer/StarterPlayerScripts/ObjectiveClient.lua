--[[
	ObjectiveClient  ·  LocalScript  ·  StarterPlayer > StarterPlayerScripts  ·  Phase 3
	Shows the match objective at the top («Fusibles colocados 1/3 · llevas 1...»).
	The text is set by the server in the player's Objective attribute; here it is only
	shown while you are inside a match.
]]

local Players = game:GetService("Players")

local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "ObjectiveHUD"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local label = Instance.new("TextLabel")
label.Name = "Objective"
label.AnchorPoint = Vector2.new(0.5, 0)
label.Position = UDim2.new(0.5, 0, 0, 10)
label.Size = UDim2.new(1, -40, 0, 24)
label.BackgroundTransparency = 1
label.Font = Enum.Font.GothamBold
label.TextScaled = true
label.TextColor3 = Color3.fromRGB(255, 226, 170)
label.TextStrokeTransparency = 0.5
label.Text = ""
label.Visible = false
label.Parent = gui

-- Let the text shrink on small screens, but not grow too much on large ones
local sizeLimit = Instance.new("UITextSizeConstraint")
sizeLimit.MaxTextSize = 18
sizeLimit.MinTextSize = 10
sizeLimit.Parent = label

local function update()
	local text = player:GetAttribute("Objective")
	local show = player:GetAttribute("InMatch") == true and type(text) == "string" and text ~= ""
	label.Visible = show
	if show then
		label.Text = text
	end
end

player.AttributeChanged:Connect(function(attribute)
	if attribute == "Objective" or attribute == "InMatch" then
		update()
	end
end)
update()
