local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local matches=workspace:WaitForChild("Matches")
local event=Instance.new("RemoteEvent")
event.Name="SustoDeEscarcha"
event.Parent=RS
local V,rgb=Vector3.new,Color3.fromRGB
local function guardian(marker)
	local model=Instance.new("Model")
	model.Name="El Musguero"
	local function shape(name,size,offset,color,angle,neon)
		local part=Instance.new("Part")
		part.Name=name
		part.Shape=Enum.PartType.Ball
		part.Size=size
		part.Anchored=true
		part.CanCollide=false
		part.CanQuery=false
		part.CanTouch=false
		part.CFrame=marker.CFrame*CFrame.new(offset)*CFrame.Angles(0,0,math.rad(angle or 0))
		part.Color=color
		part.Material=neon and Enum.Material.Neon or Enum.Material.Grass
		part.Parent=model
		return part
	end
	local M=Enum.Material
	local soot=rgb(22,20,22)
	local pine=rgb(41,67,43)
	local bone=rgb(177,173,134)
	local velvet=rgb(82,16,27)
	local brass=rgb(129,94,47)
	local function limb(name,a,b,width,depth,color,material)
		local d=b-a
		local part=shape(name,V(width,d.Magnitude+width*0.25,depth),(a+b)/2,color)
		part.CFrame=marker.CFrame*CFrame.lookAt((a+b)/2,b)*CFrame.Angles(math.pi/2,0,0)
		part.Material=material
		return part
	end
	local function spike(name,pos,size,color,tilt)
		local part=Instance.new("WedgePart")
		part.Name=name
		part.Anchored=true
		part.CanCollide=false
		part.CanQuery=false
		part.CanTouch=false
		part.Size=size
		part.Color=color
		part.Material=M.Slate
		part.CFrame=marker.CFrame*CFrame.new(pos)*CFrame.Angles(0,0,math.rad(tilt))
		part.Parent=model
	end
	for _,side in ipairs({-1,1}) do
		local knee=V(side*0.75,2.1,0.3)
		limb("Bota de hollín",V(side*0.8,0.1,0),knee,0.46,0.63,soot,M.Leather)
		limb("Pierna",knee,V(side*0.53,4.3,-0.15),0.52,0.65,pine,M.Grass)
		local elbow=V(side*2.15,4.9,-0.25)
		local wrist=V(side*2.39,2.8,0.62)
		limb("Manga",V(side*1.26,6.75,0),elbow,0.83,0.88,velvet,M.Fabric)
		limb("Antebrazo",elbow,wrist,0.42,0.52,pine,M.Grass)
		for j=1,3 do
			local tip=wrist+V(side*(j-2)*0.21,-0.76-j%2*0.24,0.28)
			limb("Dedo",wrist,tip,0.13,0.16,bone,M.Wood)
			spike("Garra",tip-V(0,0.15,0),V(0.13,0.48,0.2),soot,168+side*8)
		end
	end
	local coat=shape("Casaca de terciopelo",V(2.65,3.85,1.45),V(0,5.45,-0.15),velvet,-7)
	coat.Material=M.Fabric
	for i=-2,2 do spike("Faldón rasgado",V(i*0.45,3.9,-0.05),V(0.64,1.8,0.85),velvet,180+i*5) end
	limb("Cuello",V(0,6.6,-0.3),V(0.22,8,0.3),0.61,0.7,pine,M.Wood)
	local head=shape("Máscara de abedul",V(2.38,3.08,1.48),V(0.16,8.26,0.38),bone,-9)
	head.Material=M.Wood
	model.PrimaryPart=head
	for _,s in ipairs({-1,1}) do
		local x=0.16+s*0.53
		shape("Cuenca hundida",V(0.83,0.64,0.36),V(x,8.57+s*0.11,1.0),soot,s*23)
		shape("Ascua",V(0.13,0.22,0.1),V(x,8.55+s*0.11,1.2),rgb(255,113,32),s*12,true)
		for j=0,3 do spike("Aguja de pino",V(s*(1.05+j*0.09),8.5-j*0.39,0.3),V(0.4,1.1,0.55),pine,160+s*26) end
	end
	shape("Boca cosida",V(1.48,0.82,0.32),V(0.18,7.77,1.03),soot,12)
	for i=-3,3 do
		local y=8.07+i*0.045
		spike("Diente de astilla",V(0.2+i*0.18,y,1.2),V(0.13,0.23+0.07*(i%3),0.12),bone,178+i*2)
	end
	limb("Fisura",V(-0.52,9.43,0.78),V(-0.25,9.1,1.01),0.075,0.08,soot,M.Slate)
	limb("Fisura",V(-0.25,9.1,1.01),V(-0.38,8.83,1.06),0.075,0.08,soot,M.Slate)
	shape("Capucha",V(2.61,1.32,1.66),V(-0.04,9.48,0.12),velvet,-17).Material=M.Fabric
	limb("Punta caída",V(-0.66,9.77,0),V(-1.62,9.07,0.12),0.55,0.63,velvet,M.Fabric)
	shape("Cascabel",V(0.44,0.47,0.44),V(-1.65,8.9,0.12),brass).Material=M.Metal
	model.Parent=marker
end
local function populate(map)
	local markers=map:FindFirstChild("Encuentros")
	if markers then for _,marker in ipairs(markers:GetChildren()) do guardian(marker) end end
end
matches.ChildAdded:Connect(populate)
for _,map in ipairs(matches:GetChildren()) do populate(map) end
local state={}
Players.PlayerRemoving:Connect(function(player) state[player]=nil end)
-- A single RaycastParams for all rays (previously one was created on every check)
local params=RaycastParams.new()
params.FilterType=Enum.RaycastFilterType.Exclude
local function inspect(player,map)
	local char=player.Character
	local human=char and char:FindFirstChildOfClass("Humanoid")
	local head=char and char:FindFirstChild("Head")
	local lamp=head and head:FindFirstChild("FlashlightAttachment")
	if not human or human.Health<=0 or not lamp or not player:GetAttribute("FlashlightOn") then return end
	local s=state[player]
	if not s or s.map~=map then s={map=map,seen={},hits=0,nextTime=0}; state[player]=s end
	if s.hits>=2 or time()<s.nextTime then return end
	local markers=map:FindFirstChild("Encuentros")
	if not markers then return end
	params.FilterDescendantsInstances={char}
	for _,marker in ipairs(markers:GetChildren()) do
		local model=marker:FindFirstChildOfClass("Model")
		if model and model.PrimaryPart and not s.seen[marker] then
			local delta=model.PrimaryPart.Position-lamp.WorldPosition
			local light=lamp:FindFirstChildOfClass("SpotLight")
			if light and light.Enabled and delta.Magnitude>0 and delta.Magnitude<math.min(light.Range,30)
				and lamp.WorldCFrame.LookVector:Dot(delta.Unit)>math.cos(math.rad(light.Angle/2))
				and not workspace:Raycast(lamp.WorldPosition,delta,params) then
				s.seen[marker]=true
				s.hits+=1
				s.nextTime=time()+4
				event:FireClient(player,model,s.hits)
				if s.hits==2 then
					task.delay(0.8,function()
						if player.Character==char and player:GetAttribute("InMatch") and player:GetAttribute("MatchId")==map:GetAttribute("MatchId") then human.Health=0 end
					end)
				end
				return
			end
		end
	end
end
-- Protected with pcall: an error in one iteration no longer shuts down the Musguero for the rest of the server
local function tick()
	local active={}
	for _,map in ipairs(matches:GetChildren()) do
		local id=map:GetAttribute("MatchId")
		if id then active[id]=map end
	end
	for _,player in ipairs(Players:GetPlayers()) do
		local map=active[player:GetAttribute("MatchId")]
		if map and player:GetAttribute("InMatch") then inspect(player,map) else state[player]=nil end
	end
end
while task.wait(0.12) do
	local ok,err=pcall(tick)
	if not ok then warn("[MusgueroServer] "..tostring(err)) end
end
