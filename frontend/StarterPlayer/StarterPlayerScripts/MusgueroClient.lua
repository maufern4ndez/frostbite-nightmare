local gui=game.Players.LocalPlayer:WaitForChild("PlayerGui")
local tween=game:GetService("TweenService")
local RS=game:GetService("ReplicatedStorage")
-- The jumpscare is drawn by the jumpscare system (ReplicatedStorage > Jumpscare, «Musguero» jumpscare).
-- If that module is missing or disabled, the old simple jumpscare is shown.
local jumpscare=nil -- false = it couldn't be loaded
local function newScare(model,hits)
	if jumpscare==nil then
		local module=RS:FindFirstChild("Jumpscare")
		if not module then return false end
		local ok,result=pcall(require,module)
		if not ok then warn("[MusgueroClient] No se pudo cargar Jumpscare: "..tostring(result)) end
		jumpscare=ok and result or false
	end
	if not jumpscare then return false end
	local options={Model=model}
	if hits==1 then
		-- First encounter: just a warning (shorter). Priority 2: if the creature catches you
		-- while it is showing, its jumpscare (priority 3) cuts it off and is shown
		options.Text="TE HA VISTO  ·  Un susto más y te atrapa"
		options.Duration=1
		options.Priority=2
	end
	return jumpscare.Play("Musguero",options)
end
RS:WaitForChild("SustoDeEscarcha").OnClientEvent:Connect(function(model,hits)
	if newScare(model,hits) then return end
	local layer=Instance.new("ScreenGui")
	layer.Name="Susto"
	layer.DisplayOrder=100
	layer.IgnoreGuiInset=true
	layer.ResetOnSpawn=false
	layer.Parent=gui
	local view=Instance.new("ViewportFrame")
	view.Size=UDim2.fromScale(1,1)
	view.BackgroundColor3=Color3.fromRGB(23,6,9)
	view.Ambient=Color3.fromRGB(155,151,110)
	view.LightColor=Color3.fromRGB(255,198,128)
	view.Parent=layer
	if model and model.PrimaryPart then
		local copy=model:Clone()
		copy.Parent=view
		local p=copy.PrimaryPart.Position
		local cam=Instance.new("Camera")
		cam.CFrame=CFrame.lookAt(p+Vector3.new(0,0,6),p)
		cam.Parent=view
		view.CurrentCamera=cam
		tween:Create(cam,TweenInfo.new(0.18),{CFrame=CFrame.lookAt(p+Vector3.new(0,0,3.25),p)}):Play()
	end
	local label=Instance.new("TextLabel")
	label.BackgroundTransparency=1
	label.Size=UDim2.fromScale(0.9,0.11)
	label.Position=UDim2.fromScale(0.05,0.82)
	label.Font=Enum.Font.GothamBold
	label.TextScaled=true
	label.TextColor3=Color3.fromRGB(255,221,178)
	label.Text=hits==1 and "TE HA VISTO  ·  Un susto más y te atrapa" or "EL MUSGUERO TE ATRAPÓ"
	label.Parent=layer
	local sound=Instance.new("Sound")
	sound.SoundId="rbxasset://sounds/impact_explosion_03.mp3" -- uuhhh.mp3 no longer exists in Roblox
	sound.PlaybackSpeed=0.62
	sound.Volume=0.8
	sound.Parent=layer
	sound:Play()
	game:GetService("Debris"):AddItem(layer,1.5)
end)
