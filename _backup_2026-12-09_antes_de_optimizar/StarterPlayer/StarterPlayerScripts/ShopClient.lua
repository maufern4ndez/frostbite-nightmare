--[[
	ShopClient  ·  LocalScript  ·  StarterPlayer > StarterPlayerScripts  ·  Fase 5
	  · El juego va en primera persona con el ratón bloqueado y oculto. Mientras está
	    abierta la ventana de compra del Game Pass, este script lo suelta y lo enseña para
	    que puedas pulsar «Comprar»; al cerrarla, todo vuelve como estaba.
	  · Pone en el cartel de la tienda el precio que te corresponde a ti (puede variar
	    según el país).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local MarketplaceService = game:GetService("MarketplaceService")

local player = Players.LocalPlayer
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local PASS_ID = tonumber(Config.GamePass.ExtendedBatteryId) or 0
local mouseRemote = ReplicatedStorage:WaitForChild("ShopRemotes"):WaitForChild("PurchaseMouse")

---------------------------------------------------------------------------
-- Ratón libre mientras se compra
---------------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "ShopMouse"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

-- Un botón invisible con Modal = true suelta el ratón mientras está visible
local freeMouse = Instance.new("TextButton")
freeMouse.Name = "FreeMouse"
freeMouse.Size = UDim2.fromOffset(1, 1)
freeMouse.BackgroundTransparency = 1
freeMouse.Text = ""
freeMouse.Modal = true
freeMouse.Visible = false
freeMouse.Parent = gui

local function shopCounter()
	local lobby = workspace:FindFirstChild("Lobby")
	local shop = lobby and lobby:FindFirstChild("Shop")
	local counter = shop and shop:FindFirstChild("Counter")
	if counter and counter:IsA("BasePart") then
		return counter
	end
	return nil
end

local token = 0
local function setFree(free)
	token = token + 1
	freeMouse.Visible = free
	UserInputService.MouseIconEnabled = free -- FlashlightClient lo tiene oculto en primera persona
	if not free then
		return
	end
	-- Red de seguridad por si la ventana se cierra sin avisar: se vuelve a bloquear si te
	-- alejas del mostrador o a los 5 minutos (nunca a mitad de una compra normal)
	local myToken = token
	local started = os.clock()
	task.spawn(function()
		while token == myToken do
			task.wait(0.5)
			if token ~= myToken then
				return
			end
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local counter = shopCounter()
			local farAway = root and counter and (root.Position - counter.Position).Magnitude > 15
			if farAway or os.clock() - started > 300 then
				setFree(false)
				return
			end
		end
	end)
end

mouseRemote.OnClientEvent:Connect(function(free)
	setFree(free == true)
end)

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(finishedPlayer)
	if finishedPlayer == player then
		setFree(false)
	end
end)

---------------------------------------------------------------------------
-- Precio del cartel para este jugador
---------------------------------------------------------------------------
local function productInfo()
	local ok, info = pcall(function()
		return MarketplaceService:GetProductInfoAsync(PASS_ID, Enum.InfoType.GamePass)
	end)
	if not ok then
		ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(PASS_ID, Enum.InfoType.GamePass)
		end)
	end
	if ok and type(info) == "table" then
		return info
	end
	return nil
end

if PASS_ID ~= 0 then
	local lobby = workspace:WaitForChild("Lobby", 60)
	local shop = lobby and lobby:WaitForChild("Shop", 60)
	local priceLabel = shop and shop:FindFirstChild("Price", true)
	local info = priceLabel and productInfo()
	if info and priceLabel:IsA("TextLabel") then
		if info.IsForSale == false then
			priceLabel.Text = "Ahora mismo no está a la venta"
		elseif type(info.PriceInRobux) == "number" then
			priceLabel.Text = "R$ " .. info.PriceInRobux .. "  ·  pulsa «Comprar»"
		end
	end
end
