--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes") :: ModuleScript)

local DASH_SPEED = 65
local DASH_DURATION = 0.2
local DASH_MAX_FORCE = 100000

local localPlayer = Players.LocalPlayer

local activeDashVelocity: LinearVelocity? = nil
local activeDashAttachment: Attachment? = nil
local activeCleanupThread: thread? = nil

local function cleanupDashForce()
	if activeCleanupThread then
		local threadToCancel = activeCleanupThread
		activeCleanupThread = nil
		if coroutine.running() ~= threadToCancel then
			task.cancel(threadToCancel)
		end
	end

	if activeDashVelocity then
		activeDashVelocity:Destroy()
		activeDashVelocity = nil
	end

	if activeDashAttachment then
		activeDashAttachment:Destroy()
		activeDashAttachment = nil
	end
end

local function computeHorizontalDashDirection(): Vector3?
	local character = localPlayer.Character
	if not character then
		return nil
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not rootPart or not rootPart:IsA("BasePart") then
		return nil
	end

	local moveDir = Vector3.new(humanoid.MoveDirection.X, 0, humanoid.MoveDirection.Z)
	if moveDir.Magnitude > 0.05 then
		return moveDir.Unit
	end

	local look = rootPart.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude > 0.05 then
		return flatLook.Unit
	end

	return Vector3.new(0, 0, -1)
end

local function applyDashImpulse(approvedDir: Vector3)
	local character = localPlayer.Character
	if not character then
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not rootPart or not rootPart:IsA("BasePart") then
		return
	end

	local flatDir = Vector3.new(approvedDir.X, 0, approvedDir.Z)
	if flatDir.Magnitude <= 0.01 then
		return
	end
	local dashDir = flatDir.Unit

	cleanupDashForce()

	local attachment = Instance.new("Attachment")
	attachment.Name = "DashVelocityAttachment"
	attachment.Parent = rootPart

	local linearVelocity = Instance.new("LinearVelocity")
	linearVelocity.Name = "DashLinearVelocity"
	linearVelocity.Attachment0 = attachment
	linearVelocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	linearVelocity.PrimaryTangentAxis = Vector3.new(1, 0, 0)
	linearVelocity.SecondaryTangentAxis = Vector3.new(0, 0, 1)
	linearVelocity.PlaneVelocity = Vector2.new(dashDir.X * DASH_SPEED, dashDir.Z * DASH_SPEED)
	linearVelocity.MaxForce = DASH_MAX_FORCE
	linearVelocity.RelativeTo = Enum.ActuatorRelativeTo.World
	linearVelocity.Parent = rootPart

	activeDashAttachment = attachment
	activeDashVelocity = linearVelocity

	activeCleanupThread = task.delay(DASH_DURATION, function()
		activeCleanupThread = nil
		cleanupDashForce()
	end)
end

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end

	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.Q then
		local dir = computeHorizontalDashDirection()
		if dir then
			Remotes.RequestDash:FireServer(dir)
		end
	end
end)

Remotes.RequestDash.OnClientEvent:Connect(function(approvedDir: unknown)
	if typeof(approvedDir) ~= "Vector3" then
		return
	end
	applyDashImpulse(approvedDir :: Vector3)
end)

localPlayer.CharacterRemoving:Connect(function()
	cleanupDashForce()
end)
