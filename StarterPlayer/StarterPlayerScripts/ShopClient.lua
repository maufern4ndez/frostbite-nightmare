--[[
	ShopClient  ·  LocalScript  ·  StarterPlayer > StarterPlayerScripts  ·  Phase 5
	  · The game is first person with the mouse locked and hidden. While the Game Pass
	    purchase window is open, this script releases and shows it so you can click
	    «Comprar» (Buy); when it closes, everything goes back to how it was.
	  · Puts the price that applies to you on the shop sign (it may vary by country).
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
-- Free mouse while purchasing
---------------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "ShopMouse"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

-- An invisible button with Modal = true releases the mouse while it is visible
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
	UserInputService.MouseIconEnabled = free -- FlashlightClient keeps it hidden in first person
	if not free then
		return
	end
	-- Safety net in case the window closes without notice: it locks again if you
	-- walk away from the counter or after 5 minutes (never in the middle of a normal purchase)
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
-- Sign price for this player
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
