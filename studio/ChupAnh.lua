-- ChupAnh: chụp ảnh chân dung nhân vật (tool yêu cầu khi nhân vật mới hoặc đổi ngoại hình).
-- Plugin đặt workspace.PhimHuyen_ChupAnh = "Ten1|Ten2" rồi bấm Play; DaoDien thấy cờ này thì chạy module này thay cho phim.
-- Mỗi nhân vật: dựng phông trơn, đứng thẳng, mặt bình thường, máy quay ngang ngực; vẽ 4 dấu tím ở 4 góc khung vuông
-- rồi gửi tên qua RemoteEvent ChupAnhSuKien; plugin (phía máy chủ trong Play) báo tool chụp cửa sổ Studio,
-- tool cắt theo dấu tím, xong plugin gửi lại để chụp nhân vật tiếp theo.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local ContentProvider = game:GetService("ContentProvider")

local M = {}

-- tool chèn nguyên MoHinh3D.lua vào đây: chụp nhân vật có khớp (có khớp) không cần nạp phim trước
local MoHinh3D: any = nil --[[MO_HINH_3D]]

local TIM = Color3.fromRGB(255, 0, 255)
local NEN = Color3.fromRGB(214, 230, 247)

local function dungPhong(): Folder
	local f = Instance.new("Folder")
	f.Name = "_PhongChup"
	local nen = Instance.new("Part")
	nen.Anchored = true
	nen.Size = Vector3.new(80, 50, 1)
	nen.CFrame = CFrame.new(0, 1010, 14)
	nen.Color = NEN
	nen.Material = Enum.Material.SmoothPlastic
	nen.Parent = f
	local san = Instance.new("Part")
	san.Anchored = true
	san.Size = Vector3.new(80, 1, 60)
	san.CFrame = CFrame.new(0, 999.5, 0)
	san.Color = NEN
	san.Material = Enum.Material.SmoothPlastic
	san.Parent = f
	f.Parent = workspace
	return f
end

local function veDau(pg: Instance, cam: Camera): ScreenGui
	local sg = Instance.new("ScreenGui")
	sg.Name = "DauChup"
	sg.IgnoreGuiInset = true
	sg.DisplayOrder = 1000
	sg.ResetOnSpawn = false
	-- khung vuông giữa khung nhìn, tự co giãn khi Studio đổi bố cục (khung nhìn đổi cỡ sau khi bấm Play)
	local khung = Instance.new("Frame")
	khung.BackgroundTransparency = 1
	khung.AnchorPoint = Vector2.new(0.5, 0.5)
	khung.Position = UDim2.fromScale(0.5, 0.5)
	khung.Size = UDim2.fromScale(0.94, 0.94)
	local tl = Instance.new("UIAspectRatioConstraint")
	tl.AspectRatio = 1
	tl.Parent = khung
	khung.Parent = sg
	local co = 10
	for _, p in { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } } do
		local d = Instance.new("Frame")
		d.BorderSizePixel = 0
		d.BackgroundColor3 = TIM
		d.Size = UDim2.fromOffset(co, co)
		d.AnchorPoint = Vector2.new(1 - p[1], 1 - p[2]) -- dấu nằm ngay ngoài góc khung
		d.Position = UDim2.fromScale(p[1], p[2])
		d.Parent = khung
	end
	sg.Parent = pg
	return sg
end

-- bản sao đứng thẳng, mặt bình thường, đặt giữa phông, nhìn về máy quay (-Z)
local function dungMau(goc: Model, phong: Folder, KhuonMat: any): Model
	goc.Archivable = true
	if MoHinh3D then
		pcall(MoHinh3D.apDung, goc.Parent, { goc.Name })
	end
	local m = goc:Clone()
	for _, x in m:GetDescendants() do
		if x:IsA("BillboardGui") then
			x.Enabled = false
		elseif x:IsA("BasePart") then
			x.Anchored = x.Name == "HumanoidRootPart"
		end
	end
	local hum = m:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.PlatformStand = true
		local an = hum:FindFirstChildOfClass("Animator")
		if an then
			an:Destroy()
		end
	end
	for _, j in m:GetDescendants() do
		if j:IsA("Motor6D") or j:IsA("AnimationConstraint") then
			pcall(function()
				(j :: any).Transform = CFrame.identity
			end)
		elseif j.Name == "SeatWeld" then
			j:Destroy()
		end
	end
	local hrp = m:FindFirstChild("HumanoidRootPart") :: BasePart
	local chan = hrp.Size.Y / 2 + (if hum then hum.HipHeight else 2)
	m.Parent = phong
	-- xoay cho HumanoidRootPart nhìn -Z, đặt chân trên sàn tại gốc
	local lech = CFrame.new(hrp.Position) * hrp.CFrame.Rotation
	m:PivotTo(CFrame.new(0, 1000 + chan, 0) * lech:Inverse() * m:GetPivot())
	local head = m:FindFirstChild("Head") :: BasePart?
	if head then
		pcall(KhuonMat.dat, head, "binhthuong")
		local mat = head:FindFirstChild("Mat")
		if mat then
			pcall(function()
				ContentProvider:PreloadAsync({ mat })
			end)
		end
	end
	return m
end

-- khung toàn thân: từ đỉnh tóc/mũ xuống tới bàn chân, chừa lề trên dưới
local function gocMay(m: Model): CFrame
	local head = m:FindFirstChild("Head") :: BasePart?
	local hrp = m:FindFirstChild("HumanoidRootPart") :: BasePart
	local y = if head then head.Position.Y else hrp.Position.Y + 1.5
	local dinh = y + (if head then head.Size.Y / 2 else 0.6)
	local day = math.huge
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") and p.Transparency < 1 and p.Name ~= "HumanoidRootPart" then
			local cao = (math.abs(p.CFrame.RightVector.Y) * p.Size.X + math.abs(p.CFrame.UpVector.Y) * p.Size.Y
				+ math.abs(p.CFrame.LookVector.Y) * p.Size.Z) / 2
			day = math.min(day, p.Position.Y - cao)
			if p.Parent and p.Parent:IsA("Accessory") and p.Position.Y + cao < y + 4 then
				dinh = math.max(dinh, p.Position.Y + cao) -- tóc, mũ (bỏ đồ bay cao quá đầu)
			end
		end
	end
	if day == math.huge then
		day = hrp.Position.Y - 3
	end
	local tam = (dinh + day) / 2
	local xa = ((dinh - day) / 2) / math.tan(math.rad(20)) * 1.7 -- chụp rộng, tool tự cắt vừa người
	return CFrame.lookAt(Vector3.new(0, tam + 0.3, -xa), Vector3.new(0, tam, 0))
end

-- máy quay cận mặt: nhìn thẳng vào mặt trước của đầu, chỉnh khoảng cách để cạnh dài của khung mặt trước
-- (hộp bao của đầu, đúng vùng Decal "Mat" phủ lên) chiếm đúng 50% khung vuông có dấu tím.
-- Tool dựa vào tỉ lệ này để dán biểu cảm lên ảnh, đúng chỗ như trong game.
local FOV_MAT = 16
local function gocMat(head: BasePart, cam: Camera): (CFrame, number)
	local s = head.Size
	local vp = cam.ViewportSize
	local canh = 0.94 * math.min(vp.X, vp.Y)
	local lon = math.max(s.X, s.Y)
	local d = lon * vp.Y / (canh * math.tan(math.rad(FOV_MAT / 2)))
	local truoc = head.CFrame * CFrame.new(0, 0, -s.Z / 2)
	local pos = (truoc * CFrame.new(0, 0, -d)).Position
	return CFrame.lookAt(pos, truoc.Position, head.CFrame.UpVector), s.X / s.Y
end

-- ảnh toàn cảnh map: máy quay chéo phía trước (+Z), trên cao nhìn xuống, bao trọn phần chính của map
-- (bỏ 10% khối xa nhất mỗi phía: cây, nhà cao tầng bao quanh để vài vật lạc xa không làm map nhỏ xíu)
local function gocMayMap(goc: Instance): CFrame?
	local xs, zs, ys, ts = {}, {}, {}, {}
	local ds = goc:GetDescendants()
	if goc:IsA("BasePart") then
		table.insert(ds, goc)
	end
	for _, p in ds do
		if p:IsA("BasePart") and p.Transparency < 0.95 then
			local cf, s = p.CFrame, p.Size
			local ex = (math.abs(cf.RightVector.X) * s.X + math.abs(cf.UpVector.X) * s.Y + math.abs(cf.LookVector.X) * s.Z) / 2
			local ey = (math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z) / 2
			local ez = (math.abs(cf.RightVector.Z) * s.X + math.abs(cf.UpVector.Z) * s.Y + math.abs(cf.LookVector.Z) * s.Z) / 2
			local v = cf.Position
			table.insert(xs, v.X - ex)
			table.insert(xs, v.X + ex)
			table.insert(zs, v.Z - ez)
			table.insert(zs, v.Z + ez)
			table.insert(ys, v.Y - ey)
			table.insert(ts, v.Y + ey)
		end
	end
	if #xs == 0 then
		return nil
	end
	for _, t in { xs, zs, ys, ts } do
		table.sort(t)
	end
	local function pv(t, q)
		return t[math.clamp(math.floor(#t * q + 0.5), 1, #t)]
	end
	local x0, x1 = pv(xs, 0.1), pv(xs, 0.9)
	local z0, z1 = pv(zs, 0.1), pv(zs, 0.9)
	local y0, y1 = pv(ys, 0.03), pv(ts, 0.97)
	local tam = Vector3.new((x0 + x1) / 2, y0 + (y1 - y0) * 0.25, (z0 + z1) / 2)
	local rong = math.max(x1 - x0, (z1 - z0) * 0.75, (y1 - y0) * 1.2, 20)
	local xa = (rong / 2) / math.tan(math.rad(18.5)) * 0.95
	local huong = Vector3.new(0, math.sin(math.rad(32)), math.cos(math.rad(32)))
	-- bay vòng quanh (ảnh xoay 360°): khoảng cách theo cạnh lớn nhất để góc nào cũng thấy trọn map
	local rongVong = math.max(x1 - x0, z1 - z0, (y1 - y0) * 1.2, 20)
	local xaVong = (rongVong / 2) / math.tan(math.rad(18.5)) * 0.95
	return CFrame.lookAt(tam + huong * xa, tam), tam, xaVong
end

local SO_XOAY = 24 -- số góc của ảnh xoay 360° (tool ghép thành một dải ngang)

function M.chay(ds: { string })
	local goc = script.Parent
	local KhuonMat = require(goc:WaitForChild("KhuonMat"))
	local cam = workspace.CurrentCamera
	local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
	task.wait(1)
	for _, g in pg:GetChildren() do
		if g:IsA("ScreenGui") then
			g.Enabled = false
		end
	end
	local phong = dungPhong()
	local camCF: CFrame? = nil
	local fov = 40
	RunService:BindToRenderStep("ChupAnh", Enum.RenderPriority.Last.Value + 50, function()
		cam.CameraType = Enum.CameraType.Scriptable
		cam.FieldOfView = fov
		if camCF then
			cam.CFrame = camCF
		end
	end)
	local dau = veDau(pg, cam)
	local dv = workspace:WaitForChild("DienVien")
	-- plugin (phía máy chủ) tạo sự kiện này: gửi tên lên -> plugin nhờ tool chụp -> gửi lại khi chụp xong
	local sk = goc:WaitForChild("ChupAnhSuKien", 10) :: RemoteEvent?
	if sk then
		sk.OnClientEvent:Connect(function(the)
			goc:SetAttribute("ChupAnh_Xong", the)
		end)
	end
	for i, ten in ds do
		local g = dv:FindFirstChild(ten)
		local tenMap = string.match(ten, "^@[^=]+=(.*)$")
		if tenMap then -- ảnh toàn cảnh map "@id=tên trong workspace"
			local mg = workspace:FindFirstChild(tenMap)
			local cf, tamMap, xaVong
			if mg then
				cf, tamMap, xaVong = gocMayMap(mg)
			end
			if cf then
				camCF = cf
				task.wait(1.5) -- chờ map hiện đủ
				local function guiMap(the: string)
					if sk then
						sk:FireServer(the)
					end
					local t = 0
					while goc:GetAttribute("ChupAnh_Xong") ~= the and t < 25 do
						t += task.wait(0.1)
					end
				end
				guiMap(ten .. "#" .. i)
				-- ảnh xoay 360°: máy quay bay vòng quanh map, góc 0 là phía trước (+Z). Bay ngược chiều
				-- để trông như map tự quay cùng chiều với ảnh xoay của nhân vật (nhân vật quay tại chỗ)
				local idMap = string.match(ten, "^@([^=]+)=")
				for a = 0, SO_XOAY - 1 do
					local q = -math.rad(a * 360 / SO_XOAY)
					local huong = Vector3.new(math.sin(q) * math.cos(math.rad(32)), math.sin(math.rad(32)),
						math.cos(q) * math.cos(math.rad(32)))
					camCF = CFrame.lookAt(tamMap + huong * xaVong, tamMap)
					task.wait(if a == 0 then 0.8 else 0.25)
					guiMap("@" .. idMap .. "~xoay~" .. a .. "=" .. tenMap .. "#" .. i)
				end
			else
				warn("[PHIM] Không thấy map " .. tostring(tenMap) .. " để chụp ảnh")
			end
		elseif g and g:IsA("Model") and g:FindFirstChild("HumanoidRootPart") then
			local ok, m = pcall(dungMau, g, phong, KhuonMat)
			if ok then
				task.wait(0.4)
				camCF = gocMay(m)
				task.wait(0.8)
				local function guiCho(the: string)
					goc:SetAttribute("ChupAnh_Cho", the)
					if sk then
						sk:FireServer(the)
					end
					local t = 0
					while goc:GetAttribute("ChupAnh_Xong") ~= the and t < 25 do
						t += task.wait(0.1)
					end
				end
				guiCho(ten .. "#" .. i)
				-- ảnh xoay 360°: máy quay đứng yên, nhân vật tự quay tại chỗ trước phông (góc 0 = mặt trước)
				local truocXoay = m:GetPivot()
				for a = 0, SO_XOAY - 1 do
					m:PivotTo(CFrame.Angles(0, math.rad(a * 360 / SO_XOAY), 0) * truocXoay)
					task.wait(0.2)
					guiCho(ten .. "~xoay~" .. a .. "#" .. i)
				end
				m:PivotTo(truocXoay)
				task.wait(0.2)
				-- 2 ảnh cận mặt cho tool xem thử biểu cảm trên chính nhân vật:
				-- "~mat": đầu để trống mặt; "~mau": đầu tô xanh lá phát sáng -> tool lấy vùng đầu không bị tóc/mũ che
				local head = m:FindFirstChild("Head") :: BasePart?
				if head then
					pcall(function()
						for _, x in head:GetChildren() do
							if x:IsA("Decal") or x:IsA("SurfaceGui") or x:IsA("FaceControls") then
								x:Destroy()
							end
						end
						if head:IsA("MeshPart") then
							head.TextureID = ""
						end
						local cf, ty = gocMat(head, cam)
						fov = FOV_MAT
						camCF = cf
						task.wait(0.6)
						guiCho(string.format("%s~mat~%.4f#%d", ten, ty, i))
						-- góc nghiêng 40°: ảnh nền (mặt trống) + Decal sọc mã Gray để tool biết mỗi điểm ảnh
						-- ứng với chỗ nào trên ảnh mặt (ảnh sọc tool chép vào content của Studio, chỉ máy này)
						local s = head.Size
						local d = (cf.Position - (head.CFrame * CFrame.new(0, 0, -s.Z / 2)).Position).Magnitude
						local xoay = head.CFrame * CFrame.Angles(0, math.rad(40), 0)
						local pos = (xoay * CFrame.new(0, 0, -(s.Z / 2 + d))).Position
						camCF = CFrame.lookAt(pos, head.Position, head.CFrame.UpVector)
						task.wait(0.5)
						guiCho(ten .. "~ng~nen#" .. i)
						local van = Instance.new("Decal")
						van.Name = "_Van"
						van.Face = Enum.NormalId.Front
						van.Parent = head
						local ds = { "trang", "den" }
						for b = 0, 6 do
							table.insert(ds, "u" .. b)
						end
						for b = 0, 6 do
							table.insert(ds, "v" .. b)
						end
						for _, v in ds do
							van.Texture = "rbxasset://textures/PhimHuyen/" .. v .. ".png"
							task.wait(0.15)
							guiCho(ten .. "~ng~" .. v .. "#" .. i)
						end
						van:Destroy()
						camCF = cf
						for _, x in head:GetChildren() do
							if x:IsA("SurfaceAppearance") then
								x:Destroy()
							end
						end
						head.Material = Enum.Material.Neon
						head.Color = Color3.fromRGB(0, 255, 0)
						task.wait(0.4)
						guiCho(ten .. "~mau#" .. i)
					end)
					fov = 40
				end
				m:Destroy()
			else
				warn("[PHIM] Không dựng được " .. ten .. " để chụp ảnh: " .. tostring(m))
			end
		end
	end
	RunService:UnbindFromRenderStep("ChupAnh")
	dau:Destroy()
	phong:Destroy()
	goc:SetAttribute("ChupAnh_Het", true)
	if sk then
		sk:FireServer("__het")
	end
end

return M
